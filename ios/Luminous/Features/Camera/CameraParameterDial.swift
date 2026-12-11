import SwiftUI
import UIKit

struct CameraParameterDial: View {
    let title: String
    let formattedValue: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var isNonLinear: Bool = false
    var tickLabels: [String] = []
    var resetTitle: String? = nil
    var isResetHighlighted: Bool = false
    let onChange: (Double) -> Void
    var onReset: (() -> Void)? = nil
    var onEditingEnded: (() -> Void)? = nil

    @State private var dragStartProgress: Double?
    @State private var lastHapticBucket: Int?
    @State private var feedback = UISelectionFeedbackGenerator()

    private let tickCount = 40
    private let tickSpacing: CGFloat = 8

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(LuminousCameraTheme.secondaryText)

                Spacer()

                if let resetTitle, let onReset {
                    Button(resetTitle) {
                        feedback.selectionChanged()
                        onReset()
                    }
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.0)
                    .foregroundStyle(isResetHighlighted ? LuminousCameraTheme.accent : LuminousCameraTheme.secondaryText)
                    .frame(minWidth: 44, minHeight: 32)
                    .contentShape(Rectangle())
                    .accessibilityLabel(resetTitle == "DONE" ? "完成" : "恢复\(title)自动或默认设置")
                }
            }

            Text(formattedValue)
                .font(.system(size: 26, weight: .regular).monospacedDigit())
                .foregroundStyle(LuminousCameraTheme.accent)
                .contentTransition(.identity)

            ZStack {
                dialTicks
                    .offset(x: -CGFloat(progress - 0.5) * totalTrackWidth)

                Rectangle()
                    .fill(LuminousCameraTheme.accent)
                    .frame(width: 1.5, height: 26)
                    .accessibilityHidden(true)
            }
            .frame(height: 36)
            .frame(maxWidth: .infinity)
            .clipped()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(formattedValue)
            .accessibilityAdjustableAction { direction in
                let delta = step ?? (range.upperBound - range.lowerBound) / 20.0
                let next: Double
                switch direction {
                case .increment:
                    next = min(value + delta, range.upperBound)
                case .decrement:
                    next = max(value - delta, range.lowerBound)
                @unknown default:
                    return
                }
                onChange(next)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if dragStartProgress == nil {
                            dragStartProgress = progress
                            lastHapticBucket = Int((progress * Double(tickCount)).rounded())
                            feedback.prepare()
                        }
                        let base = dragStartProgress ?? progress
                        let delta = -Double(gesture.translation.width) / Double(totalTrackWidth)
                        let nextProgress = min(max(base + delta, 0), 1)
                        let mapped = value(forProgress: nextProgress)
                        let tolerance = max((range.upperBound - range.lowerBound) * 1e-4, 1e-6)
                        if abs(mapped - value) > tolerance {
                            let bucket = Int((nextProgress * Double(tickCount)).rounded())
                            if step != nil || bucket != lastHapticBucket {
                                lastHapticBucket = bucket
                                feedback.selectionChanged()
                            }
                            onChange(mapped)
                        }
                    }
                    .onEnded { _ in
                        dragStartProgress = nil
                        lastHapticBucket = nil
                        onEditingEnded?()
                    }
            )

            if !tickLabels.isEmpty {
                HStack {
                    ForEach(Array(tickLabels.enumerated()), id: \.offset) { index, label in
                        Text(label)
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(LuminousCameraTheme.secondaryText)
                        if index < tickLabels.count - 1 {
                            Spacer(minLength: 4)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, LuminousSpacing.medium)
        .padding(.vertical, 12)
        .background(LuminousCameraTheme.background)
    }

    private var dialTicks: some View {
        HStack(spacing: tickSpacing) {
            ForEach(0...tickCount, id: \.self) { index in
                let isMajor = index % 5 == 0
                Rectangle()
                    .fill(isMajor ? LuminousCameraTheme.primaryText.opacity(0.65) : LuminousCameraTheme.secondaryText.opacity(0.45))
                    .frame(width: 1, height: isMajor ? 16 : 9)
            }
        }
    }

    private var totalTrackWidth: CGFloat {
        CGFloat(tickCount) * (1 + tickSpacing)
    }

    private var progress: Double {
        let lower = range.lowerBound
        let upper = range.upperBound
        guard upper > lower else { return 0 }
        let clamped = min(max(value, lower), upper)
        if isNonLinear, lower > 0 {
            return (log(clamped) - log(lower)) / (log(upper) - log(lower))
        }
        return (clamped - lower) / (upper - lower)
    }

    private func value(forProgress p: Double) -> Double {
        let lower = range.lowerBound
        let upper = range.upperBound
        guard upper > lower else { return lower }
        let raw: Double
        if isNonLinear, lower > 0 {
            raw = exp(log(lower) + p * (log(upper) - log(lower)))
        } else {
            raw = lower + p * (upper - lower)
        }
        if let step, step > 0 {
            let snapped = (raw / step).rounded() * step
            return min(max(snapped, lower), upper)
        }
        return min(max(raw, lower), upper)
    }
}
