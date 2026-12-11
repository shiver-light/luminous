import SwiftUI

struct CameraOverlayView: View {
    let gridEnabled: Bool
    let levelEnabled: Bool
    let levelAngleDegrees: Double
    let isLevel: Bool
    let focusPoint: CGPoint?
    let aeAfLocked: Bool
    let countdownRemaining: Int?
    let onUnlockAEAF: () -> Void
    let onCancelCountdown: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if gridEnabled {
                    RuleOfThirdsGrid()
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if levelEnabled {
                    SpiritLevelOverlay(angleDegrees: levelAngleDegrees, isLevel: isLevel)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if let focusPoint {
                    FocusBracketShape()
                        .stroke(LuminousCameraTheme.accent, style: StrokeStyle(lineWidth: 1.4, lineCap: .square))
                        .frame(width: 56, height: 56)
                        .position(focusPoint)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                if aeAfLocked {
                    VStack {
                        Button(action: onUnlockAEAF) {
                            Text("AE / AF LOCK")
                                .font(.system(size: 10.5, weight: .medium))
                                .tracking(1.2)
                                .foregroundStyle(LuminousCameraTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(LuminousCameraTheme.background.opacity(0.75), in: Capsule())
                                .overlay(Capsule().strokeBorder(LuminousCameraTheme.accent.opacity(0.6), lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 12)
                        .accessibilityLabel("自动曝光与自动对焦已锁定，轻点解除")
                        Spacer()
                    }
                }

                if let countdownRemaining {
                    ZStack {
                        Color.black.opacity(0.32)
                        VStack(spacing: 16) {
                            Text("\(countdownRemaining)")
                                .font(.system(size: 72, weight: .light).monospacedDigit())
                                .foregroundStyle(LuminousCameraTheme.primaryText)
                            Button("取消定时", action: onCancelCountdown)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(LuminousCameraTheme.accent)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(LuminousCameraTheme.background.opacity(0.8), in: Capsule())
                                .overlay(Capsule().strokeBorder(LuminousCameraTheme.accent.opacity(0.5), lineWidth: 0.8))
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
        }
    }
}

private struct RuleOfThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 1...2 {
            let x = rect.width * CGFloat(i) / 3.0
            let y = rect.height * CGFloat(i) / 3.0
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: rect.height))
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: rect.width, y: y))
        }
        return path
    }
}

private struct SpiritLevelOverlay: View {
    let angleDegrees: Double
    let isLevel: Bool

    var body: some View {
        ZStack {
            Rectangle()
                .fill(isLevel ? LuminousCameraTheme.accent : LuminousCameraTheme.primaryText.opacity(0.55))
                .frame(width: isLevel ? 84 : 64, height: isLevel ? 1.5 : 1.0)
                .rotationEffect(.degrees(-angleDegrees))
            Circle()
                .strokeBorder(isLevel ? LuminousCameraTheme.accent : LuminousCameraTheme.primaryText.opacity(0.45), lineWidth: 1)
                .frame(width: 8, height: 8)
        }
    }
}

private struct FocusBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        let len: CGFloat = min(rect.width, rect.height) * 0.24
        var path = Path()
        // Top-left
        path.move(to: CGPoint(x: 0, y: len))
        path.addLine(to: .zero)
        path.addLine(to: CGPoint(x: len, y: 0))
        // Top-right
        path.move(to: CGPoint(x: rect.width - len, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: len))
        // Bottom-right
        path.move(to: CGPoint(x: rect.width, y: rect.height - len))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: rect.width - len, y: rect.height))
        // Bottom-left
        path.move(to: CGPoint(x: len, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height - len))
        return path
    }
}
