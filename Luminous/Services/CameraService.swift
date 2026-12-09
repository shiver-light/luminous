import AVFoundation
import SwiftUI

enum CameraError: Error {
    case permissionDenied, unavailable, notReady, emptyPhoto, timeout
}

final class CameraService: NSObject, CameraCapturing, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "luminous.camera.session")
    private var device: AVCaptureDevice?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var flashMode: AVCaptureDevice.FlashMode = .off
    private var configured = false
    private var delegate: PhotoDelegate?

    func preflight() async throws {
        guard await MainActor.run(body: { UIApplication.shared.applicationState == .active }) else {
            throw CameraError.notReady
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { throw CameraError.permissionDenied }
        default: throw CameraError.permissionDenied
        }
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    if !self.configured {
                        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                              let input = try? AVCaptureDeviceInput(device: device) else { throw CameraError.unavailable }
                        self.session.beginConfiguration()
                        self.session.sessionPreset = .photo
                        guard self.session.canAddInput(input), self.session.canAddOutput(self.output) else {
                            self.session.commitConfiguration()
                            throw CameraError.unavailable
                        }
                        self.session.addInput(input)
                        self.session.addOutput(self.output)
                        self.device = device
                        self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
                        self.session.commitConfiguration()
                        self.configured = true
                    }
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraError.notReady }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        guard await MainActor.run(body: { UIApplication.shared.applicationState == .active }) else {
            throw CameraError.notReady
        }
    }

    func capture() async throws -> Data {
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.delegate == nil else {
                    continuation.resume(throwing: CameraError.notReady)
                    return
                }
                let settings = AVCapturePhotoSettings()
                settings.flashMode = self.output.supportedFlashModes.contains(self.flashMode) ? self.flashMode : .off
                if let connection = self.output.connection(with: .video), let coordinator = self.rotationCoordinator {
                    let angle = coordinator.videoRotationAngleForHorizonLevelCapture
                    if connection.isVideoRotationAngleSupported(angle) {
                        connection.videoRotationAngle = angle
                    }
                }
                let id = UUID()
                let delegate = PhotoDelegate { result in
                    self.queue.async {
                        guard self.delegate?.id == id else { return }
                        self.delegate = nil
                        continuation.resume(with: result)
                    }
                }
                delegate.id = id
                self.delegate = delegate
                self.output.capturePhoto(with: settings, delegate: delegate)
                self.queue.asyncAfter(deadline: .now() + 15) {
                    guard self.delegate?.id == id else { return }
                    self.delegate = nil
                    continuation.resume(throwing: CameraError.timeout)
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func setFlash(_ mode: AVCaptureDevice.FlashMode) {
        queue.async { self.flashMode = mode }
    }

    func focus(at point: CGPoint) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = point
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = point
                    device.exposureMode = .autoExpose
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func zoom(to factor: CGFloat) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = min(max(factor, 1), min(device.activeFormat.videoMaxZoomFactor, 8))
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func maximumZoomFactor() async -> CGFloat {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: min(self.device?.activeFormat.videoMaxZoomFactor ?? 1, 8))
            }
        }
    }

    fileprivate func attach(to layer: AVCaptureVideoPreviewLayer) {
        layer.session = session
        layer.videoGravity = .resizeAspectFill
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    var id = UUID()
    let completion: (Result<Data, Error>) -> Void
    init(completion: @escaping (Result<Data, Error>) -> Void) { self.completion = completion }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error { completion(.failure(error)) }
        else if let data = photo.fileDataRepresentation(), !data.isEmpty { completion(.success(data)) }
        else { completion(.failure(CameraError.emptyPhoto)) }
    }
}

struct CameraPreview: UIViewRepresentable {
    let camera: CameraService
    let zoomFactor: CGFloat
    let onZoomChanged: (CGFloat) -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.camera = camera
        view.onZoomChanged = onZoomChanged
        view.zoomFactor = zoomFactor
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "cameraPreview"
        view.accessibilityLabel = "相机取景"
        camera.attach(to: view.previewLayer)
        return view
    }

    func updateUIView(_ view: PreviewUIView, context: Context) {
        view.onZoomChanged = onZoomChanged
        view.zoomFactor = zoomFactor
    }
}

final class PreviewUIView: UIView {
    var camera: CameraService?
    var zoomFactor: CGFloat = 1
    var onZoomChanged: ((CGFloat) -> Void)?
    private var pinchStartZoom: CGFloat = 1
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus(_:))))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoom(_:))))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func focus(_ gesture: UITapGestureRecognizer) {
        camera?.focus(at: previewLayer.captureDevicePointConverted(fromLayerPoint: gesture.location(in: self)))
    }

    @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .began {
            pinchStartZoom = zoomFactor
        } else if gesture.state == .changed || gesture.state == .ended {
            onZoomChanged?(pinchStartZoom * gesture.scale)
        }
    }
}
