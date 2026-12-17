import AVFoundation
import SwiftUI
import UIKit

enum TimeExceptionSound: String, CaseIterable {
    case tick = "easter_egg_tick"
    case deepTick = "easter_egg_deep_tick"
    case clockwork = "easter_egg_clockwork"
    case clockworkRelease = "easter_egg_clockwork_release"
    case release = "easter_egg_release"
}

enum TimeExceptionHaptic: Equatable {
    case none, light, medium, soft
}

struct TimeExceptionFeedback: Equatable {
    let sound: TimeExceptionSound
    let rotation: Double
    let offset: CGFloat
    let duration: Double
    let haptic: TimeExceptionHaptic

    static func forTap(_ count: Int) -> Self? {
        switch count {
        case 1...5: .init(sound: .tick, rotation: 0, offset: 0, duration: 0, haptic: .none)
        case 6: .init(sound: .deepTick, rotation: 0, offset: 0, duration: 0, haptic: .none)
        case 7: .init(sound: .deepTick, rotation: 1.5, offset: 1, duration: 0.18, haptic: .light)
        case 8: .init(sound: .clockwork, rotation: 3, offset: 2.5, duration: 0.26, haptic: .light)
        case 9: .init(sound: .clockworkRelease, rotation: 5, offset: 4, duration: 0.36, haptic: .medium)
        case 10: .init(sound: .release, rotation: 0, offset: 0, duration: 0, haptic: .soft)
        default: nil
        }
    }
}

// A single prepared player replaces the previous click, so rapid taps never build an audio queue.
actor TimeExceptionSoundPlayer {
    static let shared = TimeExceptionSoundPlayer()
    private var players: [TimeExceptionSound: AVAudioPlayer] = [:]
    private var current: AVAudioPlayer?
    private var latestSequence = 0

    func prepare() {
        guard players.isEmpty else { return }
        for sound in TimeExceptionSound.allCases {
            guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.prepareToPlay()
            players[sound] = player
        }
    }

    func play(_ sound: TimeExceptionSound, sequence: Int) {
        guard sequence > latestSequence else { return }
        latestSequence = sequence
        prepare()
        guard let player = players[sound] else { return }
        // .ambient respects the silent switch and mixes with music. Never take over a camera session.
        let session = AVAudioSession.sharedInstance()
        guard session.category == .ambient || session.category == .soloAmbient else { return }
        if session.category == .soloAmbient {
            try? session.setCategory(.ambient, options: [.mixWithOthers])
        }
        current?.stop()
        player.currentTime = 0
        player.play()
        current = player
    }

    func stop() { current?.stop(); current = nil }
}

@MainActor enum TimeExceptionHaptics {
    static func play(_ haptic: TimeExceptionHaptic) {
        let style: UIImpactFeedbackGenerator.FeedbackStyle
        switch haptic {
        case .none: return
        case .light: style = .light
        case .medium: style = .medium
        case .soft: style = .soft
        }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

struct TimeExceptionShake: ViewModifier {
    let feedback: TimeExceptionFeedback?
    let trigger: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.phaseAnimator([0.0, -1.0, 1.0, -0.6, 0.3, -0.1, 0.0], trigger: trigger) { view, phase in
            view
                .rotationEffect(.degrees(reduceMotion ? 0 : (feedback?.rotation ?? 0) * phase))
                .offset(x: reduceMotion ? 0 : (feedback?.offset ?? 0) * phase)
                .overlay {
                    if reduceMotion, phase != 0 {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(LuminousTheme.filmBrown.opacity(abs(phase) * 0.4), lineWidth: 1)
                    }
                }
        } animation: { _ in
            .linear(duration: max(0.001, (feedback?.duration ?? 0) / 6))
        }
    }
}

struct TimeExceptionPalette {
    let background: Color
    let monologue: Color
    let secondary: Color
    let accent: Color
    let dimOpacity: Double

    init(_ appearance: LuminousAppearance) {
        switch appearance {
        case .editorial:
            background = Color(uiColor: UIColor(hex: 0xF8F7F2))
            monologue = Color(uiColor: UIColor(hex: 0x30372E))
            secondary = Color(uiColor: UIColor(hex: 0x74796C))
            accent = Color(uiColor: UIColor(hex: 0x9C896A))
            dimOpacity = 0.50
        case .botanical:
            background = Color(uiColor: UIColor(hex: 0xE5EBE0))
            monologue = Color(uiColor: UIColor(hex: 0x263B30))
            secondary = Color(uiColor: UIColor(hex: 0x657862))
            accent = Color(uiColor: UIColor(hex: 0x71856B))
            dimOpacity = 0.50
        case .darkroom:
            background = Color(uiColor: UIColor(hex: 0x20231E))
            monologue = Color(uiColor: UIColor(hex: 0xEEEDE5))
            secondary = Color(uiColor: UIColor(hex: 0xA3A596))
            accent = Color(uiColor: UIColor(hex: 0xB4AA8C))
            dimOpacity = 0.60
        }
    }
}

@MainActor struct TimeExceptionLetter: View {
    let reduceMotion: Bool
    let selection: TimeExceptionSelection
    let appearance: LuminousAppearance
    let onReexpose: () -> Void
    let onReselect: () -> Void
    let onDismiss: () -> Void

    @ScaledMetric(relativeTo: .title2) private var shortSize: CGFloat = 22
    @ScaledMetric(relativeTo: .title3) private var mediumSize: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var longSize: CGFloat = 18
    @State private var entered = false
    @State private var hourglassRotation = 0.0
    @State private var rewindRotation = 0.0
    @State private var starRotation = 0.0
    @State private var starScale = 1.0
    @State private var actionPending = false
    @State private var actionTask: Task<Void, Never>?

    private var palette: TimeExceptionPalette { TimeExceptionPalette(appearance) }
    private var monologue: TimeExceptionMonologue { selection.monologue }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(palette.dimOpacity)
                    .ignoresSafeArea()
                    .onTapGesture { if !actionPending { onDismiss() } }
                ScrollView {
                    VStack {
                        Spacer(minLength: 0)
                        interlude
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: max(0, geometry.size.height - LuminousSpacing.large * 2))
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: max(1, geometry.size.height - LuminousSpacing.large * 2))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("时间的例外")
        .accessibilityIdentifier("timeExceptionModal")
        .transition(reduceMotion ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.96)),
            removal: .opacity.combined(with: .scale(scale: 0.98))
        ))
        .onAppear(perform: animateEntrance)
        .onDisappear { actionTask?.cancel() }
    }

    private var interlude: some View {
        VStack(spacing: 0) {
            Text("THE EXCEPTION")
                .font(.system(size: 11, weight: .medium, design: .serif))
                .tracking(2.5)
                .foregroundStyle(palette.secondary)
                .accessibilityHidden(true)

            TimeExceptionHourglass()
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
                .frame(width: 26, height: 26)
                .rotationEffect(.degrees(hourglassRotation))
                .padding(.top, 13)
                .accessibilityHidden(true)

            ScrollView(.vertical, showsIndicators: false) {
                Text(monologue.preferredLineBreaks)
                    .font(.system(size: monologueSize, weight: .regular, design: .serif))
                    .foregroundStyle(palette.monologue)
                    .multilineTextAlignment(.center)
                    .lineSpacing(8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 58)
            }
            .frame(maxHeight: 220)
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, 36)
            .opacity(entered ? 1 : 0)
            .animation(.easeOut(duration: 0.22).delay(0.10), value: entered)
            .accessibilityLabel(monologue.text)

            attribution
                .padding(.top, 20)
                .opacity(entered ? 1 : 0)
                .animation(.easeOut(duration: 0.22).delay(0.18), value: entered)

            HStack(spacing: 24) {
                Button {
                    beginRewind()
                } label: {
                    TimeExceptionRewindClock()
                        .stroke(palette.accent, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22)
                        .rotationEffect(.degrees(rewindRotation))
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("再来一次")
                .accessibilityHint("进入今日照片与快门次数的重置确认流程")
                .accessibilityIdentifier("timeExceptionRewind")

                Button {
                    beginSerendipity()
                } label: {
                    TimeExceptionSerendipityStar()
                        .stroke(palette.accent, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22)
                        .scaleEffect(starScale)
                        .rotationEffect(.degrees(starRotation))
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("换个灵感")
                .accessibilityHint("重新选择今天的灵感主题")
                .accessibilityIdentifier("timeExceptionSerendipity")
            }
            .padding(.top, 28)
            .opacity(entered ? 1 : 0)
            .animation(.easeOut(duration: 0.20).delay(0.22), value: entered)

            Button(action: onDismiss) {
                Text(selection.dismissal.text)
                    .font(.system(.caption, design: .serif, weight: .regular).italic())
                    .foregroundStyle(palette.secondary)
                    .frame(minWidth: 120, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .accessibilityLabel(selection.dismissal.text)
            .accessibilityHint("关闭时间的例外，保留今天原样")
            .accessibilityIdentifier("timeExceptionDismiss")
            .opacity(entered ? 1 : 0)
            .animation(.easeOut(duration: 0.20).delay(0.22), value: entered)
        }
        .padding(.horizontal, LuminousSpacing.large)
        .padding(.top, 26)
        .padding(.bottom, 20)
        .frame(maxWidth: 340)
        .background(palette.background, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, LuminousSpacing.large)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var attribution: some View {
        if monologue.isOriginal {
            TimeExceptionSignature()
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
                .frame(width: 42, height: 30)
                .accessibilityLabel("L 签名")
        } else if let author = monologue.authorAttribution, let work = monologue.workAttribution {
            VStack(spacing: 3) {
                Text(author)
                    .font(.system(.caption2, design: .serif, weight: .regular))
                    .foregroundStyle(palette.secondary)
                Text(work)
                    .font(.system(.caption2, design: .serif, weight: .regular).italic())
                    .foregroundStyle(palette.secondary.opacity(0.82))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(author), \(work)")
        } else {
            Text(monologue.attribution)
                .font(.system(.caption2, design: .serif, weight: .regular))
                .italic(monologue.language == .english || monologue.language == .french)
                .foregroundStyle(palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(monologue.attribution)
        }
    }

    private var monologueSize: CGFloat {
        switch monologue.style {
        case .short: shortSize
        case .medium: mediumSize
        case .long: longSize
        }
    }

    @MainActor private func animateEntrance() {
        guard !entered else { return }
        if reduceMotion {
            entered = true
        } else {
            withAnimation(.easeOut(duration: 0.24)) { entered = true }
            withAnimation(.easeInOut(duration: 0.32).delay(0.04)) { hourglassRotation = 180 }
        }
    }

    @MainActor private func beginRewind() {
        guard !actionPending else { return }
        actionPending = true
        guard !reduceMotion else { onReexpose(); return }
        withAnimation(.easeInOut(duration: 0.32)) { rewindRotation = -360 }
        actionTask = Task {
            try? await Task.sleep(nanoseconds: 320_000_000)
            guard !Task.isCancelled else { return }
            onReexpose()
        }
    }

    @MainActor private func beginSerendipity() {
        guard !actionPending else { return }
        actionPending = true
        guard !reduceMotion else { onReselect(); return }
        withAnimation(.easeInOut(duration: 0.14)) {
            starScale = 0.7
            starRotation = 45
        }
        actionTask = Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.11)) { starScale = 1.12 }
            try? await Task.sleep(nanoseconds: 110_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.07)) { starScale = 1 }
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { return }
            onReselect()
        }
    }
}

struct TimeExceptionHourglass: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.20, y: h * 0.10))
        path.addLine(to: CGPoint(x: w * 0.80, y: h * 0.10))
        path.move(to: CGPoint(x: w * 0.20, y: h * 0.90))
        path.addLine(to: CGPoint(x: w * 0.80, y: h * 0.90))
        path.move(to: CGPoint(x: w * 0.25, y: h * 0.15))
        path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.50))
        path.addLine(to: CGPoint(x: w * 0.75, y: h * 0.85))
        path.move(to: CGPoint(x: w * 0.75, y: h * 0.15))
        path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.50))
        path.addLine(to: CGPoint(x: w * 0.25, y: h * 0.85))
        path.move(to: CGPoint(x: w * 0.48, y: h * 0.62))
        path.addLine(to: CGPoint(x: w * 0.52, y: h * 0.62))
        path.move(to: CGPoint(x: w * 0.39, y: h * 0.80))
        path.addLine(to: CGPoint(x: w * 0.61, y: h * 0.80))
        return path
    }
}

struct TimeExceptionSignature: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.56, y: h * 0.13))
        path.addCurve(to: CGPoint(x: w * 0.26, y: h * 0.18),
                      control1: CGPoint(x: w * 0.49, y: h * 0.01), control2: CGPoint(x: w * 0.29, y: h * 0.00))
        path.addCurve(to: CGPoint(x: w * 0.38, y: h * 0.26),
                      control1: CGPoint(x: w * 0.23, y: h * 0.29), control2: CGPoint(x: w * 0.35, y: h * 0.31))
        path.addCurve(to: CGPoint(x: w * 0.30, y: h * 0.78),
                      control1: CGPoint(x: w * 0.43, y: h * 0.42), control2: CGPoint(x: w * 0.35, y: h * 0.69))
        path.addCurve(to: CGPoint(x: w * 0.24, y: h * 0.82),
                      control1: CGPoint(x: w * 0.27, y: h * 0.85), control2: CGPoint(x: w * 0.19, y: h * 0.83))
        path.addCurve(to: CGPoint(x: w * 0.88, y: h * 0.77),
                      control1: CGPoint(x: w * 0.35, y: h * 1.00), control2: CGPoint(x: w * 0.70, y: h * 0.69))
        return path
    }
}

struct TimeExceptionRewindClock: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let c = CGPoint(x: w * 0.51, y: h * 0.52)
        var path = Path()
        path.addArc(center: c, radius: w * 0.34, startAngle: .degrees(-65), endAngle: .degrees(205), clockwise: false)
        path.move(to: CGPoint(x: w * 0.18, y: h * 0.21))
        path.addLine(to: CGPoint(x: w * 0.17, y: h * 0.42))
        path.addLine(to: CGPoint(x: w * 0.38, y: h * 0.39))
        path.move(to: c)
        path.addLine(to: CGPoint(x: w * 0.51, y: h * 0.31))
        path.move(to: c)
        path.addLine(to: CGPoint(x: w * 0.64, y: h * 0.59))
        return path
    }
}

struct TimeExceptionSerendipityStar: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.43
        let s = r * 0.18
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addLine(to: CGPoint(x: c.x + s, y: c.y - s))
        path.addLine(to: CGPoint(x: c.x + r, y: c.y))
        path.addLine(to: CGPoint(x: c.x + s, y: c.y + s))
        path.addLine(to: CGPoint(x: c.x, y: c.y + r))
        path.addLine(to: CGPoint(x: c.x - s, y: c.y + s))
        path.addLine(to: CGPoint(x: c.x - r, y: c.y))
        path.addLine(to: CGPoint(x: c.x - s, y: c.y - s))
        path.closeSubpath()
        return path
    }
}

#Preview("Birthday Quotes (1-12)") {
    let quotes = TimeExceptionTextResolver.loadSharedCatalog()?.quotes ?? []
    let dismissals = TimeExceptionDismissal.all
    ScrollView {
        VStack(spacing: 24) {
            ForEach(Array(quotes.enumerated()), id: \.element.id) { index, item in
                let sel = TimeExceptionSelection(
                    monologue: TimeExceptionTextResolver.monologue(from: item),
                    dismissal: dismissals[index % dismissals.count]
                )
                TimeExceptionLetter(
                    reduceMotion: true,
                    selection: sel,
                    appearance: .editorial,
                    onReexpose: {},
                    onReselect: {},
                    onDismiss: {}
                )
            }
        }
        .padding(.vertical, 24)
    }
}
