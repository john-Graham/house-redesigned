import Foundation
import AVFoundation
import Speech

/// Listens while a room is being scanned and keeps a running transcript of what was said.
/// The room's name is picked out of the transcript when the room is finished.
///
/// Recognition runs on the phone where the device supports it. Speech recognition stops by itself
/// after a stretch of silence, so it is restarted for as long as the room is being scanned.
@MainActor
final class VoiceListener: ObservableObject {
    /// Everything heard so far in the current room.
    @Published private(set) var transcript: String = ""
    @Published private(set) var isListening = false
    /// Set when listening can't work (permission denied, no recogniser). Scanning carries on without it.
    @Published private(set) var problem: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false

    private var wantsListening = false
    /// Text from earlier stretches of listening in this room.
    private var finishedText = ""
    /// Text from the stretch in progress.
    private var segmentText = ""
    private var segmentStart = Date()
    /// Marks which stretch a late callback belongs to, so stale ones are ignored.
    private var generation = 0
    private var quickFailures = 0

    // MARK: Controls

    /// Clears the transcript and starts listening for a new room.
    func beginRoom() {
        stopSegment()
        finishedText = ""
        segmentText = ""
        transcript = ""
        quickFailures = 0
        wantsListening = true

        requestPermissions { [weak self] allowed in
            guard let self, self.wantsListening else { return }
            if allowed {
                self.startSegment()
            } else {
                self.problem = "Voice naming is off. Allow Microphone and Speech Recognition in Settings to use it."
            }
        }
    }

    /// Stops listening and returns what was heard in this room.
    func endRoom() -> String {
        wantsListening = false
        stopSegment()
        return transcript
    }

    /// Stops listening and releases the microphone.
    func stop() {
        wantsListening = false
        stopSegment()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Internals

    private func requestPermissions(_ completion: @escaping @MainActor (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                Task { @MainActor in completion(false) }
                return
            }
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                Task { @MainActor in completion(granted) }
            }
        }
    }

    private func startSegment() {
        guard wantsListening, task == nil else { return }
        guard let recognizer, recognizer.isAvailable else {
            problem = "Speech recognition isn't available right now. You can still type room names."
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
            // Keep the scanner's haptic feedback working while the microphone is on.
            try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                problem = "No microphone input is available."
                return
            }
            if tapInstalled {
                input.removeTap(onBus: 0)
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            tapInstalled = true
            audioEngine.prepare()
            try audioEngine.start()

            generation += 1
            let current = generation
            segmentText = ""
            segmentStart = Date()
            self.request = request
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let ended = error != nil || (result?.isFinal ?? false)
                Task { @MainActor [weak self] in
                    self?.handle(text: text, ended: ended, generation: current)
                }
            }
            isListening = true
            problem = nil
        } catch {
            stopSegment()
            problem = "Couldn't start the microphone: \(error.localizedDescription)"
        }
    }

    private func handle(text: String?, ended: Bool, generation: Int) {
        guard generation == self.generation else { return }

        if let text {
            segmentText = text
            transcript = VoiceListener.join(finishedText, segmentText)
        }
        guard ended else { return }

        // This stretch is over (silence, a time limit, or an error). Keep its text and start another.
        let heardSomething = !segmentText.isEmpty
        let lasted = Date().timeIntervalSince(segmentStart)
        finishedText = VoiceListener.join(finishedText, segmentText)
        segmentText = ""
        stopSegment()
        guard wantsListening else { return }

        // Stretches that die straight away mean something is wrong; don't restart forever.
        if lasted < 1 && !heardSomething {
            quickFailures += 1
        } else {
            quickFailures = 0
        }
        if quickFailures >= 5 {
            problem = "Voice naming stopped working. You can still type room names."
            return
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            self?.startSegment()
        }
    }

    private func stopSegment() {
        generation += 1
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isListening = false
    }

    private static func join(_ first: String, _ second: String) -> String {
        if first.isEmpty { return second }
        if second.isEmpty { return first }
        return first + " " + second
    }
}
