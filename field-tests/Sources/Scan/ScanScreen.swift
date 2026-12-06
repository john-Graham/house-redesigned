import SwiftUI

/// Wraps the UIKit scanning controller for SwiftUI.
struct RoomScanContainer: UIViewControllerRepresentable {
    let model: ScanModel

    func makeUIViewController(context: Context) -> RoomScanViewController {
        let controller = RoomScanViewController()
        model.attach(controller)
        return controller
    }

    func updateUIViewController(_ uiViewController: RoomScanViewController, context: Context) {}
}

/// Full-screen scanning. No room name and no tab bar while scanning; rooms are named when finished.
struct ScanScreen: View {
    /// Called with the saved run, or nil if the scan was discarded.
    let onClose: (RunRecord?) -> Void

    @StateObject private var model = ScanModel()
    @State private var confirmStop = false

    init(onClose: @escaping (RunRecord?) -> Void) {
        self.onClose = onClose
    }

    var body: some View {
        ZStack {
            RoomScanContainer(model: model)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                topBar
                HStack {
                    Spacer()
                    miniPlan
                }
                Spacer()
                bottomPanel
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .confirmationDialog("Stop scanning?", isPresented: $confirmStop, titleVisibility: .visible) {
            if model.hasSomethingToSave {
                Button("Save what I have") { finishHouse() }
            }
            Button("Discard this run", role: .destructive) {
                model.cancel()
                onClose(nil)
            }
            Button("Keep scanning", role: .cancel) {}
        }
    }

    // MARK: Top

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                confirmStop = true
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Stop scanning")
            .disabled(model.phase == .merging)

            Spacer()

            HStack(spacing: 8) {
                if model.phase == .scanning {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                }
                Text(statusText)
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            // Balances the stop button so the status stays centred.
            Color.clear.frame(width: 44, height: 44)
        }
        .foregroundStyle(.white)
    }

    private var statusText: String {
        switch model.phase {
        case .scanning: return "Scanning · room \(model.roomNumber)"
        case .processing: return "Processing room \(model.roomNumber)"
        case .naming: return "Room \(model.roomNumber) captured"
        case .merging: return "Saving"
        case .failed: return "Scan problem"
        }
    }

    /// Live plan: finished rooms in colour, the current room in white.
    @ViewBuilder
    private var miniPlan: some View {
        if !model.rooms.isEmpty || model.liveRoom != nil {
            VStack(alignment: .leading, spacing: 4) {
                PlanCanvas(rooms: model.rooms, liveRoom: model.liveRoom, compact: true)
                    .frame(width: 132, height: 96)
                Text("Live plan · \(model.rooms.count) done")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(6)
            .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Live floor plan, \(model.rooms.count) rooms done")
        }
    }

    // MARK: Bottom

    @ViewBuilder
    private var bottomPanel: some View {
        switch model.phase {
        case .scanning:
            VStack(spacing: 8) {
                VoiceCaption(voice: model.voice)
                if model.roomNumber > 1 {
                    Text("Start at the doorway you came through, so both rooms see it.")
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.55), in: Capsule())
                }
                Button {
                    model.finishRoom()
                } label: {
                    Text("Finish room")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        case .processing:
            progressPanel("Processing this room…")
        case .naming:
            namingPanel
        case .merging:
            progressPanel("Joining rooms and saving files…")
        case .failed(let message):
            failedPanel(message)
        }
    }

    private func progressPanel(_ text: String) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(text)
                .font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var namingPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Name this room")
                .font(.headline)
            TextField("Room name", text: $model.pendingName)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
            if !model.voice.transcript.isEmpty {
                Label("Heard: “\(model.voice.transcript)”", systemImage: "mic")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if let room = model.liveRoom {
                Text("\(room.count(of: .wall)) walls · \(room.count(of: .door) + room.count(of: .opening)) doorways · \(room.count(of: .window)) windows · \(room.objects.count) objects")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("For the next room, keep the app open and carry the phone through the doorway, then tap Scan next room.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    finishHouse()
                } label: {
                    Text("Finish house")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    model.scanNextRoom()
                } label: {
                    Text("Scan next room")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)

            Button("Scan this room again") {
                model.rescanRoom()
            }
            .font(.footnote)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func failedPanel(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This room didn't scan")
                .font(.headline)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                if !model.rooms.isEmpty {
                    Button {
                        finishHouse()
                    } label: {
                        Text("Finish with \(model.rooms.count)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    model.rescanRoom()
                } label: {
                    Text("Try this room again")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func finishHouse() {
        Task { @MainActor in
            let run = await model.finishHouse()
            onClose(run)
        }
    }
}

/// Shows what the microphone is picking up while a room is scanned.
struct VoiceCaption: View {
    @ObservedObject var voice: VoiceListener

    var body: some View {
        if let text = captionText {
            Label(text, systemImage: voice.isListening ? "mic.fill" : "mic.slash")
                .font(.footnote)
                .foregroundStyle(.white)
                .lineLimit(2)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.55), in: Capsule())
        }
    }

    private var captionText: String? {
        if let problem = voice.problem {
            return problem
        }
        guard voice.isListening || !voice.transcript.isEmpty else { return nil }
        if let name = SpokenRoomName.name(from: voice.transcript) {
            return "Room name heard: \(name)"
        }
        return "Say the room's name, like “this is the kitchen”"
    }
}
