import AVFoundation
import CoreMotion
import Foundation

@MainActor
final class CameraOrientationService {
    private let motionManager = CMMotionManager()
    private var latestMotion: CMDeviceMotion?
    private var latestReference: DirectionReferenceFrame = .unavailable
    private var isRunning = false

    func start() {
        guard !isRunning, motionManager.isDeviceMotionAvailable else { return }
        let availableFrames = CMMotionManager.availableAttitudeReferenceFrames()
        let frame: CMAttitudeReferenceFrame
        if availableFrames.contains(.xTrueNorthZVertical) {
            frame = .xTrueNorthZVertical
            latestReference = .trueNorth
        } else if availableFrames.contains(.xMagneticNorthZVertical) {
            frame = .xMagneticNorthZVertical
            latestReference = .magneticNorth
        } else {
            frame = .xArbitraryZVertical
            latestReference = .unavailable
        }

        isRunning = true
        motionManager.deviceMotionUpdateInterval = 1.0 / 20.0
        motionManager.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.latestMotion = motion
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        motionManager.stopDeviceMotionUpdates()
        latestMotion = nil
    }

    func snapshot(cameraPosition: AVCaptureDevice.Position, now: Date = Date()) -> CameraOrientationMetadata? {
        guard let motion = latestMotion else { return nil }
        return Self.computeOrientation(
            rotationMatrix: motion.attitude.rotationMatrix,
            magneticAccuracy: motion.magneticField.accuracy,
            referenceFrame: latestReference,
            cameraPosition: cameraPosition,
            sampledAt: now
        )
    }

    static func computeOrientation(
        rotationMatrix r: CMRotationMatrix,
        magneticAccuracy: CMMagneticFieldCalibrationAccuracy,
        referenceFrame: DirectionReferenceFrame,
        cameraPosition: AVCaptureDevice.Position,
        sampledAt: Date
    ) -> CameraOrientationMetadata {
        // Back camera looks along -Z in device coordinates; front camera looks along +Z.
        let dz: Double = (cameraPosition == .front) ? 1.0 : -1.0

        // Transform device vector (0, 0, dz) to world reference frame using R^T * v
        let wx = r.m31 * dz
        let wy = r.m32 * dz
        let wz = r.m33 * dz

        let elevationRad = asin(min(max(wz, -1.0), 1.0))
        let elevationDeg = elevationRad * 180.0 / .pi

        // Device roll around optical axis (using device +X right axis projected on world Z)
        let rollDeg = atan2(r.m13, r.m23) * 180.0 / .pi

        let horizontalMag = hypot(wx, wy)
        let isNearVertical = abs(elevationDeg) > 78.0 || horizontalMag < 0.2
        let hasValidMagnetic = magneticAccuracy != .uncalibrated

        let azimuth: Double?
        let effectiveReference: DirectionReferenceFrame
        if isNearVertical || referenceFrame == .unavailable || !hasValidMagnetic {
            azimuth = nil
            effectiveReference = referenceFrame == .unavailable ? .unavailable : referenceFrame
        } else {
            // In CoreMotion X=North, Y=West, Z=Up -> clockwise azimuth from North is atan2(-wy, wx)
            var deg = atan2(-wy, wx) * 180.0 / .pi
            if deg < 0 { deg += 360.0 }
            azimuth = deg
            effectiveReference = referenceFrame
        }

        return CameraOrientationMetadata(
            azimuthDegrees: azimuth,
            elevationDegrees: elevationDeg,
            rollDegrees: rollDeg,
            headingAccuracy: hasValidMagnetic ? 15.0 : nil,
            referenceFrame: effectiveReference,
            sampledAt: sampledAt,
            isValid: true
        )
    }
}
