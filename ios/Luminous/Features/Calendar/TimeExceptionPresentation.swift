#if DEBUG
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

struct TimeExceptionQuoteStore {
    static let quotes = [
        "你有一次重新来过的机会。",
        "让我们从头来过。",
        "如果多一张船票的话，你会不会和我一起走？",
        "你偶尔也能改变时间。"
    ]
    private let defaults: UserDefaults
    private let randomIndex: (Int) -> Int
    private let key = "timeExceptionLastQuoteID"

    static func nextForPresentation() -> String {
        // Debug-only visual test override; normal unlocks always use the persisted selector.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-timeExceptionPreviewQuoteID"),
           arguments.indices.contains(index + 1),
           let id = Int(arguments[index + 1]), quotes.indices.contains(id) {
            return quotes[id]
        }
        return Self().next()
    }

    init(defaults: UserDefaults = .standard, randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.defaults = defaults
        self.randomIndex = randomIndex
    }

    func next() -> String {
        let previous = defaults.object(forKey: key) as? Int
        let nextID: Int
        if let previous, Self.quotes.indices.contains(previous) {
            let choices = Self.quotes.indices.filter { $0 != previous }
            nextID = choices[min(max(randomIndex(choices.count), 0), choices.count - 1)]
        } else {
            nextID = 3
        }
        defaults.set(nextID, forKey: key)
        return Self.quotes[nextID]
    }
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

struct TimeExceptionLetter: View {
    let reduceMotion: Bool
    let quote: String
    let onReexpose: () -> Void
    let onReselect: () -> Void
    let onDismiss: () -> Void
    @State private var starEntered = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.opacity(0.42).ignoresSafeArea()
                    .onTapGesture(perform: onDismiss)
                ScrollView {
                    VStack {
                        Spacer(minLength: 0)
                        letterContent
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: geometry.size.height - LuminousSpacing.large * 2)
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: geometry.size.height - LuminousSpacing.large * 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityAddTraits(.isModal)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
        .onAppear {
            if reduceMotion { starEntered = true }
            else { withAnimation(.easeOut(duration: 0.4)) { starEntered = true } }
        }
    }

    private var letterContent: some View {
        VStack(spacing: LuminousSpacing.unit) {
            TimeExceptionStar()
                .stroke(LuminousArchiveTheme.champagneGold, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 26, height: 26)
                .scaleEffect(reduceMotion || starEntered ? 1 : 0.85)
                .rotationEffect(.degrees(reduceMotion || starEntered ? 0 : -8))
                .opacity(reduceMotion || starEntered ? 1 : 0.5)
                .padding(.bottom, LuminousSpacing.small)
                .accessibilityHidden(true)
            Text("时间的例外")
                .font(.system(.title, design: .serif, weight: .regular))
                .foregroundStyle(LuminousTheme.ink)
            Text("An exception to time.")
                .font(.system(.caption, design: .serif, weight: .regular).italic())
                .foregroundStyle(LuminousTheme.muted)
                .padding(.top, 2)
            Text(quote == TimeExceptionQuoteStore.quotes[2]
                 ? "如果多一张船票的话，\n你会不会和我一起走？" : quote)
                .font(.system(.body, design: .serif, weight: .regular))
                .foregroundStyle(LuminousTheme.ink)
                .multilineTextAlignment(.center)
                .lineSpacing(7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .padding(.top, LuminousSpacing.medium)
                .padding(.bottom, 12)
            LuminousTheme.divider.frame(height: 1)
            action("重新曝光", subtitle: "重置今日照片与快门次数", onTap: onReexpose)
            LuminousTheme.divider.frame(height: 1)
            action("重选主题", subtitle: "重新寻找今天的灵感", onTap: onReselect)
            Button("保留原样", action: onDismiss)
                .font(LuminousTypography.supporting)
                .foregroundStyle(LuminousTheme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(LuminousSpacing.large)
        .frame(maxWidth: 340)
        .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, LuminousSpacing.large)
        .frame(maxWidth: .infinity)
    }

    private func action(_ title: String, subtitle: String, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            HStack(spacing: LuminousSpacing.small) {
                VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                    Text(title).font(LuminousTypography.control).foregroundStyle(LuminousTheme.ink)
                    Text(subtitle).font(LuminousTypography.eyebrow).foregroundStyle(LuminousTheme.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(LuminousTheme.forest)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)，\(subtitle)")
    }
}

private struct TimeExceptionStar: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let long = min(rect.width, rect.height) * 0.48
        let short = min(rect.width, rect.height) * 0.28
        var path = Path()
        for (x1, y1, x2, y2) in [(0.0, -long, 0.0, long), (-long, 0.0, long, 0.0),
                                  (-short, -short, short, short), (short, -short, -short, short)] {
            path.move(to: CGPoint(x: center.x + x1, y: center.y + y1))
            path.addLine(to: CGPoint(x: center.x + x2, y: center.y + y2))
        }
        return path
    }
}
#endif
