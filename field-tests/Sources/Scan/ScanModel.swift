import Foundation
import SwiftUI
import RoomPlan

/// Drives one scanning run: room after room, then joining and saving.
@MainActor
final class ScanModel: ObservableObject {
    enum Phase: Equatable {
        /// Camera is live and capturing the current room.
        case scanning
        /// RoomPlan is cleaning up the room just finished.
        case processing
        /// Room is captured; waiting for a name and what to do next.
        case naming
        /// Joining all rooms and writing files.
        case merging
        case failed(String)
    }

    @Published var phase: Phase = .scanning
    /// Rooms kept so far.
    @Published var rooms: [RoomRecord] = []
    /// The room being scanned or waiting to be named. Drawn on the live plan.
    @Published var liveRoom: RoomRecord?
    @Published var pendingName: String = ""
    /// Listens for the room's name while scanning.
    let voice = VoiceListener()

    private var pendingSpoken = ""
    private var captures: [CapturedRoom] = []
    private var pendingCapture: CapturedRoom?
    private weak var controller: RoomScanViewController?

    var roomNumber: Int { rooms.count + 1 }
    var hasSomethingToSave: Bool { !rooms.isEmpty || pendingCapture != nil }

    func attach(_ controller: RoomScanViewController) {
        self.controller = controller
        controller.onRoomCaptured = { [weak self] room in
            self?.roomCaptured(room)
        }
        controller.onLiveUpdate = { [weak self] room in
            self?.liveUpdate(room)
        }
        controller.onFailure = { [weak self] message in
            _ = self?.voice.endRoom()
            self?.phase = .failed(message)
        }
        // The first room starts scanning as soon as the camera view appears.
        Task { @MainActor [weak self] in
            self?.voice.beginRoom()
        }
    }

    // MARK: Actions

    func finishRoom() {
        guard phase == .scanning else { return }
        phase = .processing
        controller?.finishRoom()
    }

    /// Keeps the room just captured and starts the next one.
    func scanNextRoom() {
        keepPendingRoom()
        startScanning()
    }

    /// Throws away the room just captured (or the failed one) and scans it again.
    func rescanRoom() {
        pendingCapture = nil
        pendingSpoken = ""
        startScanning()
    }

    /// Ends the run. Returns nil if there was nothing to save.
    func finishHouse() async -> RunRecord? {
        keepPendingRoom()
        voice.stop()
        controller?.endSession()
        guard !captures.isEmpty else { return nil }
        phase = .merging
        return await Exporter.buildRun(rooms: rooms, captures: captures)
    }

    func cancel() {
        voice.stop()
        controller?.endSession()
    }

    // MARK: Internals

    private func startScanning() {
        liveRoom = nil
        phase = .scanning
        voice.beginRoom()
        controller?.startRoom()
    }

    private func roomCaptured(_ room: CapturedRoom) {
        pendingCapture = room
        liveRoom = RoomRecord(name: "", order: rooms.count, room: room)
        // A name said aloud wins; otherwise guess from what was found in the room.
        pendingSpoken = voice.endRoom()
        let suggestion = SpokenRoomName.name(from: pendingSpoken)
            ?? RoomNamer.suggestName(for: room, number: roomNumber)
        pendingName = uniqueName(suggestion)
        phase = .naming
    }

    private func liveUpdate(_ room: CapturedRoom) {
        guard phase == .scanning else { return }
        liveRoom = RoomRecord(name: "", order: rooms.count, room: room)
    }

    private func keepPendingRoom() {
        guard let capture = pendingCapture else { return }
        let name = uniqueName(pendingName)
        var record = RoomRecord(name: name, order: rooms.count, room: capture)
        record.spokenNotes = pendingSpoken.isEmpty ? nil : pendingSpoken
        captures.append(capture)
        rooms.append(record)
        pendingCapture = nil
        pendingSpoken = ""
        liveRoom = nil
    }

    private func uniqueName(_ proposed: String) -> String {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Room \(roomNumber)" : trimmed
        let taken = Set(rooms.map(\.name))
        guard taken.contains(name) else { return name }
        var suffix = 2
        while taken.contains("\(name) \(suffix)") {
            suffix += 1
        }
        return "\(name) \(suffix)"
    }
}
