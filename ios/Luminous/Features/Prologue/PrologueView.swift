import SwiftUI
import UIKit

struct ProloguePalette {
    let background: Color
    let primaryText: Color
    let secondaryText: Color
    let brand: Color

    init(appearance: LuminousAppearance, colorScheme: ColorScheme) {
        let useDark = appearance.isDark || (appearance == .editorial && colorScheme == .dark)
        if useDark {
            background = Color(uiColor: UIColor(hex: 0x191B19))
            primaryText = Color(uiColor: UIColor(hex: 0xE7E4DC))
            secondaryText = Color(uiColor: UIColor(hex: 0xCECDC5))
            brand = Color(uiColor: UIColor(hex: 0xA1A39A))
        } else if appearance == .botanical {
            background = Color(uiColor: UIColor(hex: 0xE9EDE5))
            primaryText = Color(uiColor: UIColor(hex: 0x344638))
            secondaryText = Color(uiColor: UIColor(hex: 0x495D4D))
            brand = Color(uiColor: UIColor(hex: 0x708174))
        } else {
            background = Color(uiColor: UIColor(hex: 0xF9F8F3))
            primaryText = Color(uiColor: UIColor(hex: 0x292C28))
            secondaryText = Color(uiColor: UIColor(hex: 0x42483F))
            brand = Color(uiColor: UIColor(hex: 0x747A70))
        }
    }
}

struct PrologueView: View {
    let appearance: LuminousAppearance
    let onDismissed: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    @ScaledMetric(relativeTo: .title2) private var headlineSize: CGFloat = 23
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 16.5

    @State private var brandHeadlineOpacity: Double = 0
    @State private var bodyOpacity: Double = 0
    @State private var bodyOffsetY: CGFloat = 4
    @State private var pageOpacity: Double = 1

    @State private var dragOffsetY: CGFloat = 0
    @State private var isPausedByLongPress = false
    @State private var longPressRecognized = false
    @State private var didDismiss = false
    @State private var remainingHoldDuration: TimeInterval = 2.65
    @State private var timerLoopTask: Task<Void, Never>?
    @State private var pressStartDate: Date?

    private var palette: ProloguePalette {
        ProloguePalette(appearance: appearance, colorScheme: colorScheme)
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 700
            let horizontalLeading: CGFloat = geo.size.width < 360 ? 28 : 38
            let horizontalTrailing: CGFloat = geo.size.width < 360 ? 28 : 36
            let brandTop = max(24, geo.size.height * (compact ? 0.10 : 0.14))
            let headlineGap = max(28, geo.size.height * (compact ? 0.08 : 0.12))

            ZStack(alignment: .topLeading) {
                palette.background
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer().frame(height: brandTop)

                        Text(PrologueCopy.brand)
                            .font(.system(size: 11.5, weight: .regular, design: .serif))
                            .tracking(4.0)
                            .foregroundStyle(palette.brand)
                            .opacity(brandHeadlineOpacity)
                            .accessibilityAddTraits(.isHeader)

                        Spacer().frame(height: headlineGap)

                        Text(PrologueCopy.headline)
                            .font(.system(size: headlineSize, weight: .regular, design: .serif))
                            .lineSpacing(10)
                            .foregroundStyle(palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(brandHeadlineOpacity)

                        Spacer().frame(height: compact ? 24 : 30)

                        VStack(alignment: .leading, spacing: compact ? 22 : 26) {
                            Text(PrologueCopy.paragraph1)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(PrologueCopy.paragraph2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.system(size: bodySize, weight: .regular, design: .serif))
                        .tracking(0.2)
                        .lineSpacing(12)
                        .foregroundStyle(palette.secondaryText)
                        .opacity(bodyOpacity)
                        .offset(y: bodyOffsetY)

                        Spacer(minLength: 48)
                    }
                    .padding(.leading, horizontalLeading)
                    .padding(.trailing, horizontalTrailing)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .topLeading)
                }
                .scrollDisabled(geo.size.height >= 660 && bodySize <= 20)
            }
            .contentShape(Rectangle())
            .offset(y: dragOffsetY)
            .opacity(pageOpacity * dragOpacity(for: dragOffsetY, height: geo.size.height))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !didDismiss else { return }
                        if pressStartDate == nil {
                            pressStartDate = Date()
                            isPausedByLongPress = true
                        }
                        let elapsed = Date().timeIntervalSince(pressStartDate ?? Date())
                        if elapsed >= 0.30 && abs(value.translation.height) < 12 {
                            longPressRecognized = true
                        }
                        if value.translation.height < -6 {
                            dragOffsetY = value.translation.height
                        } else if dragOffsetY < 0 {
                            dragOffsetY = min(0, value.translation.height)
                        }
                    }
                    .onEnded { value in
                        guard !didDismiss else { return }
                        let wasLongPress = longPressRecognized
                        pressStartDate = nil
                        isPausedByLongPress = false
                        longPressRecognized = false

                        let translationY = value.translation.height
                        let predictedY = value.predictedEndTranslation.height
                        if translationY < -70 || predictedY < -140 {
                            dismissBySwipe(height: geo.size.height)
                        } else if abs(translationY) < 10 && abs(value.translation.width) < 10 {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                                dragOffsetY = 0
                            }
                            if !wasLongPress {
                                dismissByFade(duration: 0.18)
                            }
                        } else {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.20)) {
                                dragOffsetY = 0
                            }
                        }
                    }
            )
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(named: "关闭序言") {
            dismissByFade(duration: 0.18)
        }
        .onAppear {
            startTimeline()
        }
        .onDisappear {
            timerLoopTask?.cancel()
        }
        .onChange(of: scenePhase) { _, phase in
            isPausedByLongPress = (phase != .active)
        }
    }

    private func dragOpacity(for offsetY: CGFloat, height: CGFloat) -> Double {
        guard offsetY < 0, height > 0 else { return 1 }
        let ratio = min(1, abs(offsetY) / (height * 0.65))
        return max(0.35, 1.0 - ratio * 0.65)
    }

    @MainActor private func startTimeline() {
        timerLoopTask?.cancel()
        if reduceMotion {
            brandHeadlineOpacity = 1
            bodyOpacity = 1
            bodyOffsetY = 0
        } else {
            withAnimation(.easeOut(duration: 0.30)) {
                brandHeadlineOpacity = 1
            }
            withAnimation(.easeOut(duration: 0.35).delay(0.10)) {
                bodyOpacity = 1
                bodyOffsetY = 0
            }
        }

        timerLoopTask = Task {
            let step: TimeInterval = 0.05
            while !Task.isCancelled && remainingHoldDuration > 0 {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
                if !isPausedByLongPress && !voiceOverEnabled && scenePhase == .active {
                    remainingHoldDuration -= step
                }
            }
            guard !Task.isCancelled, !didDismiss else { return }
            dismissByFade(duration: 0.35)
        }
    }

    @MainActor private func dismissByFade(duration: Double) {
        guard !didDismiss else { return }
        didDismiss = true
        timerLoopTask?.cancel()
        if reduceMotion {
            pageOpacity = 0
            onDismissed()
        } else {
            withAnimation(.easeInOut(duration: duration)) {
                pageOpacity = 0
            }
            Task {
                try? await Task.sleep(for: .milliseconds(Int(duration * 1000) + 20))
                onDismissed()
            }
        }
    }

    @MainActor private func dismissBySwipe(height: CGFloat) {
        guard !didDismiss else { return }
        didDismiss = true
        timerLoopTask?.cancel()
        if reduceMotion {
            pageOpacity = 0
            onDismissed()
        } else {
            withAnimation(.easeOut(duration: 0.24)) {
                dragOffsetY = -max(360, height)
                pageOpacity = 0
            }
            Task {
                try? await Task.sleep(for: .milliseconds(260))
                onDismissed()
            }
        }
    }
}

#Preview("序言 · 默认浅色") {
    PrologueView(appearance: .editorial, onDismissed: {})
}

#Preview("序言 · 苔绿") {
    PrologueView(appearance: .botanical, onDismissed: {})
}

#Preview("序言 · 暗房") {
    PrologueView(appearance: .darkroom, onDismissed: {})
}
