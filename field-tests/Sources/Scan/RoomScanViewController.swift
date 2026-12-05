import UIKit
import ARKit
import RoomPlan

/// Hosts Apple's RoomCaptureView and scans one room after another in a single AR session.
///
/// The key to linking rooms: each room is stopped with `pauseARSession: false`, so the phone keeps
/// tracking its position while you walk to the next room. Every room then shares one set of
/// coordinates, which is what lets them be joined into one plan.
final class RoomScanViewController: UIViewController, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
    var onRoomCaptured: (@MainActor (CapturedRoom) -> Void)?
    var onLiveUpdate: (@MainActor (CapturedRoom) -> Void)?
    var onFailure: (@MainActor (String) -> Void)?

    private var roomCaptureView: RoomCaptureView!
    private let configuration = RoomCaptureSession.Configuration()
    private var isScanning = false
    private var hasStartedFirstRoom = false
    private var acceptsResults = true
    private var lastLiveUpdate: CFTimeInterval = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        roomCaptureView = RoomCaptureView(frame: view.bounds)
        roomCaptureView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        roomCaptureView.captureSession.delegate = self
        roomCaptureView.delegate = self
        view.addSubview(roomCaptureView)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !hasStartedFirstRoom {
            hasStartedFirstRoom = true
            startRoom()
        }
    }

    // MARK: Controls

    func startRoom() {
        guard !isScanning else { return }
        isScanning = true
        roomCaptureView.captureSession.run(configuration: configuration)
    }

    /// Ends the current room but keeps tracking, ready for the next room.
    func finishRoom() {
        guard isScanning else { return }
        isScanning = false
        roomCaptureView.captureSession.stop(pauseARSession: false)
    }

    /// Ends the whole scan and stops tracking. Any room still in progress is dropped.
    func endSession() {
        acceptsResults = false
        if isScanning {
            isScanning = false
            roomCaptureView.captureSession.stop()
        } else {
            roomCaptureView.captureSession.arSession.pause()
        }
    }

    // MARK: RoomCaptureViewDelegate

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        if let error {
            report(error)
            return false
        }
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        if let error {
            report(error)
            return
        }
        Task { @MainActor [weak self] in
            guard let self, self.acceptsResults else { return }
            self.onRoomCaptured?(processedResult)
        }
    }

    // MARK: RoomCaptureSessionDelegate

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        Task { @MainActor [weak self] in
            guard let self, self.isScanning else { return }
            let now = CACurrentMediaTime()
            guard now - self.lastLiveUpdate > 0.3 else { return }
            self.lastLiveUpdate = now
            self.onLiveUpdate?(room)
        }
    }

    private func report(_ error: Error) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.acceptsResults else { return }
            self.isScanning = false
            self.onFailure?(message)
        }
    }
}
