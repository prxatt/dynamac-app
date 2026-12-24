@preconcurrency import AVFoundation
import Foundation

/// Owns the camera capture session used by the notch mirror.
final class WebcamManager: NSObject, ObservableObject {
    static let shared = WebcamManager()

    @Published private(set) var previewLayer: AVCaptureVideoPreviewLayer?
    @Published private(set) var isSessionRunning = false
    @Published private(set) var authorizationStatus: AVAuthorizationStatus
    @Published private(set) var cameraAvailable = false

    enum WebcamError: LocalizedError {
        case deviceUnavailable
        case accessDenied
        case configurationFailed(String)

        var errorDescription: String? {
            switch self {
            case .deviceUnavailable: "No camera is available."
            case .accessDenied: "Camera access was denied."
            case .configurationFailed(let reason): "Camera setup failed: \(reason)"
            }
        }
    }

    private let sessionQueue = DispatchQueue(label: "com.dynamac.webcam.session")
    private var session: AVCaptureSession?
    private var tokens: [NSObjectProtocol] = []

    private override init() {
        authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
        super.init()
        observeDevices()
        checkCameraAvailability()
    }

    deinit {
        tokens.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: Availability and authorization

    private static func discoveredDevices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external, .builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    func checkCameraAvailability() {
        let available = !Self.discoveredDevices().isEmpty
        DispatchQueue.main.async { self.cameraAvailable = available }
    }

    func checkAndRequestVideoAuthorization() {
        let current = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async { self.authorizationStatus = current }
        switch current {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.authorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
                    if granted { self.checkCameraAvailability() }
                }
            }
        default:
            break
        }
    }

    private func observeDevices() {
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: AVCaptureDevice.wasConnectedNotification, object: nil, queue: .main) { [weak self] _ in
            self?.checkCameraAvailability()
        })
        tokens.append(center.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.stopSession()
            self.cameraAvailable = false
            self.checkCameraAvailability()
        })
    }

    // MARK: Session

    /// Main thread only. False once a stop has been asked for.
    private var wantsSession = false

    func startSession() {
        wantsSession = true
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.teardownLocked()
            do {
                let (session, layer) = try Self.makeSession()
                self.session = session
                session.startRunning()
                DispatchQueue.main.async {
                    // Stopped while still starting: leave the preview off.
                    guard self.wantsSession else { return }
                    self.previewLayer = layer
                    self.isSessionRunning = true
                    self.cameraAvailable = true
                }
            } catch {
                DispatchQueue.main.async {
                    self.previewLayer = nil
                    self.isSessionRunning = false
                    self.cameraAvailable = false
                }
            }
        }
    }

    func stopSession() {
        wantsSession = false
        isSessionRunning = false
        previewLayer = nil
        sessionQueue.async { [weak self] in self?.teardownLocked() }
    }

    /// Must run on `sessionQueue`.
    private func teardownLocked() {
        guard let session else { return }
        session.stopRunning()
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        session.commitConfiguration()
        self.session = nil
    }

    private static func makeSession() throws -> (AVCaptureSession, AVCaptureVideoPreviewLayer) {
        guard let device = discoveredDevices().first else { throw WebcamError.deviceUnavailable }
        let session = AVCaptureSession()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { throw WebcamError.configurationFailed("input rejected") }
            session.addInput(input)
        } catch let error as WebcamError {
            throw error
        } catch {
            throw WebcamError.configurationFailed(error.localizedDescription)
        }
        let output = AVCaptureVideoDataOutput()
        if session.canAddOutput(output) { session.addOutput(output) }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        return (session, layer)
    }
}
