import AVFoundation
import CoreImage
import SwiftUI
import UIKit

enum CameraError: Error {
    case permissionDenied, unavailable, notReady, emptyPhoto, timeout
}

final class CameraService: NSObject, CameraCapturing, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "luminous.camera.session")
    private let videoQueue = DispatchQueue(label: "luminous.camera.video")
    private let ciContext = CIContext()

    private var device: AVCaptureDevice?
    private var currentInput: AVCaptureDeviceInput?
    private var currentPosition: AVCaptureDevice.Position = .back
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var flashMode: AVCaptureDevice.FlashMode = .auto
    private var configured = false
    private var delegate: PhotoDelegate?
    private var currentCapabilities = CameraCapabilities.fallback()
    private var activeFilmPreset: CameraFilmPreset = .original
    private var videoIsFront = false
    private var previewFrameHandler: (@MainActor @Sendable (CGImage?) -> Void)?

    private let parameterLock = NSLock()
    private var pendingWhiteBalance: Float??
    private var whiteBalanceScheduled = false
    private var pendingDisplayZoom: CGFloat?
    private var zoomScheduled = false

    func preflight() async throws {
        #if DEBUG
        CameraDebugTrace.record("service preflight begin")
        #endif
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
                    #if DEBUG
                    CameraDebugTrace.record("service queue entered configured=\(self.configured) running=\(self.session.isRunning)")
                    #endif
                    if !self.configured {
                        guard let device = self.discoverDevice(for: self.currentPosition),
                              let input = try? AVCaptureDeviceInput(device: device) else { throw CameraError.unavailable }
                        self.session.beginConfiguration()
                        self.session.sessionPreset = .photo
                        guard self.session.canAddInput(input), self.session.canAddOutput(self.output) else {
                            self.session.commitConfiguration()
                            throw CameraError.unavailable
                        }
                        self.session.addInput(input)
                        self.session.addOutput(self.output)
                        self.videoOutput.alwaysDiscardsLateVideoFrames = true
                        self.videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                        self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                        if self.session.canAddOutput(self.videoOutput) {
                            self.session.addOutput(self.videoOutput)
                        }
                        self.device = device
                        self.currentInput = input
                        self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
                        self.session.commitConfiguration()
                        self.currentCapabilities = self.buildCapabilities(device: device, position: self.currentPosition)
                        self.configured = true
                    }
                    if !self.session.isRunning {
                        #if DEBUG
                        CameraDebugTrace.record("service startRunning begin")
                        #endif
                        self.session.startRunning()
                        #if DEBUG
                        CameraDebugTrace.record("service startRunning returned running=\(self.session.isRunning)")
                        #endif
                    }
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
                if let connection = self.output.connection(with: .video) {
                    if let coordinator = self.rotationCoordinator {
                        let angle = coordinator.videoRotationAngleForHorizonLevelCapture
                        if connection.isVideoRotationAngleSupported(angle) {
                            connection.videoRotationAngle = angle
                        }
                    }
                    if connection.isVideoMirroringSupported {
                        connection.isVideoMirrored = (self.currentPosition == .front)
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
        #if DEBUG
        CameraDebugTrace.record("service stop enqueued")
        #endif
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            #if DEBUG
            CameraDebugTrace.record("service stop completed running=\(self.session.isRunning)")
            #endif
        }
    }

    func capabilities() async -> CameraCapabilities {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.currentCapabilities)
            }
        }
    }

    func switchCamera(to position: AVCaptureDevice.Position) async throws -> CameraCapabilities {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.configured, let newDevice = self.discoverDevice(for: position),
                      let newInput = try? AVCaptureDeviceInput(device: newDevice) else {
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                self.session.beginConfiguration()
                if let currentInput = self.currentInput {
                    self.session.removeInput(currentInput)
                }
                guard self.session.canAddInput(newInput) else {
                    if let currentInput = self.currentInput, self.session.canAddInput(currentInput) {
                        self.session.addInput(currentInput)
                    }
                    self.session.commitConfiguration()
                    continuation.resume(throwing: CameraError.unavailable)
                    return
                }
                self.session.addInput(newInput)
                self.device = newDevice
                self.currentInput = newInput
                self.currentPosition = position
                self.rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: newDevice, previewLayer: nil)
                // Drain frames from the old input before the new input can publish frames.
                self.videoQueue.sync {
                    self.videoIsFront = (position == .front)
                }
                self.session.commitConfiguration()
                if let videoConnection = self.videoOutput.connection(with: .video),
                   videoConnection.isVideoMirroringSupported {
                    videoConnection.automaticallyAdjustsVideoMirroring = false
                    videoConnection.isVideoMirrored = false
                }
                self.currentCapabilities = self.buildCapabilities(device: newDevice, position: position)
                continuation.resume(returning: self.currentCapabilities)
            }
        }
    }

    func setFlash(_ mode: AVCaptureDevice.FlashMode) {
        queue.async {
            self.flashMode = self.output.supportedFlashModes.contains(mode) ? mode : .off
        }
    }

    func focus(at point: CGPoint, lock: Bool = false) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = point
                    device.focusMode = lock ? .locked : .autoFocus
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = point
                    device.exposureMode = lock ? .locked : .autoExpose
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func unlockAEAF() {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func zoom(to factor: CGFloat) {
        setZoom(displayFactor: factor)
    }

    func setZoom(displayFactor: CGFloat) {
        parameterLock.lock()
        pendingDisplayZoom = displayFactor
        let shouldSchedule = !zoomScheduled
        zoomScheduled = true
        parameterLock.unlock()
        guard shouldSchedule else { return }

        queue.async {
            self.parameterLock.lock()
            let target = self.pendingDisplayZoom
            self.zoomScheduled = false
                                             self.parameterLock.unlock()

            guard let target, let device = self.device else { return }
            let videoZoom = self.currentCapabilities.videoZoomFactor(forDisplay: target)
            let clamped = min(max(videoZoom, device.minAvailableVideoZoomFactor), device.activeFormat.videoMaxZoomFactor)
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                device.videoZoomFactor = clamped
            } catch { }
        }
    }

    func setExposureBias(_ bias: Float) {
        queue.async {
            guard let device = self.device else { return }
            let clamped = min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias)
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.setExposureTargetBias(clamped)
            } catch { }
        }
    }

    func setWhiteBalance(kelvin: Float?) {
        parameterLock.lock()
        pendingWhiteBalance = .some(kelvin)
        let shouldSchedule = !whiteBalanceScheduled
        whiteBalanceScheduled = true
        parameterLock.unlock()
        guard shouldSchedule else { return }

        queue.async {
            self.parameterLock.lock()
            let target = self.pendingWhiteBalance
            self.pendingWhiteBalance = nil
            self.whiteBalanceScheduled = false
            self.parameterLock.unlock()

            guard let target, let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if let kelvin = target {
                    guard device.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
                          device.isWhiteBalanceModeSupported(.locked) else { return }
                    let clampedKelvin = min(max(kelvin, 2500), 8000)
                    let tempAndTint = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: clampedKelvin, tint: 0)
                    var gains = device.deviceWhiteBalanceGains(for: tempAndTint)
                    let maxGain = max(1.0, device.maxWhiteBalanceGain)
                    guard gains.redGain.isFinite, gains.greenGain.isFinite, gains.blueGain.isFinite else { return }
                    gains.redGain = min(max(gains.redGain, 1.0), maxGain)
                    gains.greenGain = min(max(gains.greenGain, 1.0), maxGain)
                    gains.blueGain = min(max(gains.blueGain, 1.0), maxGain)
                    device.setWhiteBalanceModeLocked(with: gains)
                } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
            } catch { }
        }
    }

    func setManualExposure(iso: Float?, durationSeconds: Double?) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if let iso, let durationSeconds {
                    let clampedISO = min(max(iso, device.activeFormat.minISO), device.activeFormat.maxISO)
                    let minDuration = device.activeFormat.minExposureDuration.seconds
                    let maxDuration = min(device.activeFormat.maxExposureDuration.seconds, 1.0)
                    let clampedDuration = min(max(durationSeconds, minDuration), maxDuration)
                    let time = CMTime(seconds: clampedDuration, preferredTimescale: 1_000_000_000)
                    if device.isExposureModeSupported(.custom) {
                        device.setExposureModeCustom(duration: time, iso: clampedISO)
                    }
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setManualFocus(lensPosition: Float?) {
        queue.async {
            guard let device = self.device else { return }
            do {
                try device.lockForConfiguration()
                if let lensPosition, device.isLockingFocusWithCustomLensPositionSupported {
                    let clamped = min(max(lensPosition, 0.0), 1.0)
                    device.setFocusModeLocked(lensPosition: clamped)
                } else if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setLiveFilmPreset(_ preset: CameraFilmPreset) {
        videoQueue.async {
            self.activeFilmPreset = preset
            if preset == .original {
                let handler = self.previewFrameHandler
                DispatchQueue.main.async { handler?(nil) }
            }
        }
    }

    func setPreviewFrameHandler(_ handler: (@MainActor @Sendable (CGImage?) -> Void)?) {
        videoQueue.async {
            self.previewFrameHandler = handler
        }
    }

    func maximumZoomFactor() async -> CGFloat {
        await capabilities().maxDisplayZoom
    }

    fileprivate func attach(to layer: AVCaptureVideoPreviewLayer) {
        layer.session = session
        layer.videoGravity = .resizeAspect
    }

    private func discoverDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .back {
            let types: [AVCaptureDevice.DeviceType] = [
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInWideAngleCamera
            ]
            let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back)
            return discovery.devices.first ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
    }

    private func buildCapabilities(device: AVCaptureDevice, position: AVCaptureDevice.Position) -> CameraCapabilities {
        var displayScaleDivisor: CGFloat = 1.0
        var presets: [CameraZoomPreset] = []

        if position == .back {
            let switchOvers = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            let hasUltraWide = device.constituentDevices.contains { $0.deviceType == .builtInUltraWideCamera }
            if hasUltraWide, let firstSwitch = switchOvers.first, firstSwitch >= 2.0 {
                displayScaleDivisor = firstSwitch
                presets.append(CameraZoomPreset(displayFactor: 0.5, isOptical: true))
                presets.append(CameraZoomPreset(displayFactor: 1.0, isOptical: true))
                for factor in switchOvers.dropFirst() {
                    let display = factor / displayScaleDivisor
                    if display > 1.05 {
                        presets.append(CameraZoomPreset(displayFactor: display, isOptical: true))
                    }
                }
            } else {
                presets.append(CameraZoomPreset(displayFactor: 1.0, isOptical: true))
                for factor in switchOvers where factor > 1.05 {
                    presets.append(CameraZoomPreset(displayFactor: factor, isOptical: true))
                }
            }
        } else {
            presets.append(CameraZoomPreset(displayFactor: 1.0, isOptical: true))
        }

        let minDisplay = presets.map(\.displayFactor).min() ?? 1.0
        let rawMaxDisplay = device.activeFormat.videoMaxZoomFactor / displayScaleDivisor
        let maxDisplay = min(max(rawMaxDisplay, minDisplay), 8.0)

        if maxDisplay >= 2.0, !presets.contains(where: { abs($0.displayFactor - 2.0) < 0.05 }) {
            presets.append(CameraZoomPreset(displayFactor: 2.0, isOptical: false))
        }
        presets = Array(Set(presets)).sorted { $0.displayFactor < $1.displayFactor }

        let supportedFlash = output.supportedFlashModes.map(CameraFlashMode.init(avMode:))
        let flashModes: [CameraFlashMode] = supportedFlash.isEmpty ? [.off] : CameraFlashMode.allCases.filter { supportedFlash.contains($0) }

        let minEV = device.minExposureTargetBias
        let maxEV = device.maxExposureTargetBias
        let evRangeValid = maxEV > minEV

        let minISO = device.activeFormat.minISO
        let maxISO = max(device.activeFormat.maxISO, minISO)

        let minSec = max(device.activeFormat.minExposureDuration.seconds, 1.0 / 8000.0)
        let maxSec = max(min(device.activeFormat.maxExposureDuration.seconds, 1.0), minSec)

        let hasFront = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil

        return CameraCapabilities(
            position: position,
            minDisplayZoom: minDisplay,
            maxDisplayZoom: maxDisplay,
            displayScaleDivisor: displayScaleDivisor,
            zoomPresets: presets,
            supportedFlashModes: flashModes.isEmpty ? [.off] : flashModes,
            minEV: evRangeValid ? minEV : -2.0,
            maxEV: evRangeValid ? maxEV : 2.0,
            minISO: minISO,
            maxISO: maxISO,
            minExposureSeconds: minSec,
            maxExposureSeconds: maxSec,
            supportsManualFocus: device.isLockingFocusWithCustomLensPositionSupported,
            supportsManualWhiteBalance: device.isLockingWhiteBalanceWithCustomDeviceGainsSupported,
            supportsManualExposure: device.isExposureModeSupported(.custom),
            supportsFrontCamera: hasFront
        )
    }
}

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard activeFilmPreset != .original, let handler = previewFrameHandler else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        var image = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        if videoIsFront {
            image = image.oriented(.upMirrored)
        }
        if let profile = activeFilmPreset.filmProfile {
            if let cgImage = FilmEngine.shared.renderCGImage(
                image,
                profile: profile,
                seed: 1,
                quality: .preview(maxDimension: 640, includePaper: false)
            ) {
                DispatchQueue.main.async {
                    handler(cgImage)
                }
            }
            return
        }
        let adj = activeFilmPreset.adjustments
        if adj.film {
            image = image.applyingFilter("CIPhotoEffectTransfer")
        }
        if adj.exposure != 0 {
            image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: adj.exposure])
        }
        if adj.contrast != 1.0 || adj.saturation != 1.0 {
            image = image.applyingFilter("CIColorControls", parameters: [
                kCIInputContrastKey: adj.contrast,
                kCIInputSaturationKey: adj.saturation
            ])
        }
        if adj.warmth != 0 {
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6500 + adj.warmth * 1000, y: 0)
            ])
        }
        if adj.highlights != 1.0 || adj.shadows != 0.0 {
            image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": adj.highlights,
                "inputShadowAmount": adj.shadows
            ])
        }

        guard let cgImage = ciContext.createCGImage(image, from: image.extent) else { return }
        DispatchQueue.main.async {
            handler(cgImage)
        }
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
    var onTapFocus: ((CGPoint, CGPoint) -> Void)? = nil
    var onLongPressLock: ((CGPoint, CGPoint) -> Void)? = nil

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.camera = camera
        view.onZoomChanged = onZoomChanged
        view.onTapFocus = onTapFocus
        view.onLongPressLock = onLongPressLock
        view.zoomFactor = zoomFactor
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "cameraPreview"
        view.accessibilityLabel = "相机取景"
        camera.attach(to: view.previewLayer)
        camera.setPreviewFrameHandler { @MainActor [weak view] cgImage in
            view?.updateFilteredFrame(cgImage)
        }
        return view
    }

    func updateUIView(_ view: PreviewUIView, context: Context) {
        view.onZoomChanged = onZoomChanged
        view.onTapFocus = onTapFocus
        view.onLongPressLock = onLongPressLock
        view.zoomFactor = zoomFactor
    }
}

final class PreviewUIView: UIView {
    var camera: CameraService?
    var zoomFactor: CGFloat = 1
    var onZoomChanged: ((CGFloat) -> Void)?
    var onTapFocus: ((CGPoint, CGPoint) -> Void)?
    var onLongPressLock: ((CGPoint, CGPoint) -> Void)?
    private var pinchStartZoom: CGFloat = 1
    private let filterImageView = UIImageView()

    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        filterImageView.contentMode = .scaleAspectFit
        filterImageView.isHidden = true
        filterImageView.isUserInteractionEnabled = false
        addSubview(filterImageView)

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus(_:))))
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(lockFocus(_:))))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoom(_:))))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        filterImageView.frame = bounds
    }

    func updateFilteredFrame(_ cgImage: CGImage?) {
        if let cgImage {
            filterImageView.image = UIImage(cgImage: cgImage)
            filterImageView.isHidden = false
        } else {
            filterImageView.image = nil
            filterImageView.isHidden = true
        }
    }

    @objc private func focus(_ gesture: UITapGestureRecognizer) {
        let location = gesture.location(in: self)
        let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: location)
        if let onTapFocus {
            onTapFocus(location, devicePoint)
        } else {
            camera?.focus(at: devicePoint, lock: false)
        }
    }

    @objc private func lockFocus(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let location = gesture.location(in: self)
        let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: location)
        onLongPressLock?(location, devicePoint)
    }

    @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
        if gesture.state == .began { pinchStartZoom = zoomFactor }
        let target = pinchStartZoom * gesture.scale
        onZoomChanged?(target)
    }
}
