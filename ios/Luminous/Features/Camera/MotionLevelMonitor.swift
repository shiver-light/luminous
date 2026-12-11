import CoreMotion
import Foundation
import Observation

@MainActor @Observable
final class MotionLevelMonitor {
    private let manager = CMMotionManager()
    var angleDegrees: Double = 0
    var isActive = false

    var isLevel: Bool {
        abs(angleDegrees) <= 1.5
    }

    func start() {
        guard !isActive, manager.isDeviceMotionAvailable else { return }
        isActive = true
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let rawRadians = atan2(gravity.x, -gravity.y)
            let degrees = rawRadians * 180.0 / .pi
            // Normalize to [-45, 45] around nearest 90-degree orientation
            let snapped = (degrees / 90.0).rounded() * 90.0
            self.angleDegrees = degrees - snapped
        }
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        manager.stopDeviceMotionUpdates()
    }
}
