#if DEBUG
import SwiftUI

struct TimeExceptionGalleryScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearance = TimeExceptionGalleryLaunch.appearance
    @State private var quoteIndex = TimeExceptionGalleryLaunch.quoteIndex
    @State private var dismissalIndex = TimeExceptionGalleryLaunch.dismissalIndex
    @State private var randomDismissal = false
    @State private var showingLetter = TimeExceptionGalleryLaunch.opensImmediately
    @State private var shakeFeedback: TimeExceptionFeedback?
    @State private var shakeTrigger = 0
    @State private var hourglassTrigger = 0
    @State private var rewindTrigger = 0
    @State private var starTrigger = 0
    @State private var previewNotice: String?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private var selection: TimeExceptionSelection {
        .init(monologue: TimeExceptionMonologue.all[quoteIndex], dismissal: TimeExceptionDismissal.all[dismissalIndex])
    }

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("THE EXCEPTION / GALLERY")
                        .font(.system(size: 12, weight: .medium, design: .serif))
                        .tracking(2)
                    Text("仅 Debug 预览。不会修改照片、快门、灵感或正式随机池。")
                        .font(.subheadline)
                    appearancePicker
                    Text("独白 · 12")
                        .font(.system(.title3, design: .serif))
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Array(TimeExceptionMonologue.all.enumerated()), id: \.element.id) { index, quote in
                            Button {
                                quoteIndex = index
                                openPreview()
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(quote.id).font(.caption.monospacedDigit())
                                    Text(quote.text).font(.system(.subheadline, design: .serif))
                                        .lineLimit(3)
                                    Text(quote.attribution).font(.caption2)
                                        .lineLimit(2)
                                }
                                .foregroundStyle(TimeExceptionPalette(appearance).monologue)
                                .frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading)
                                .padding(12)
                                .background(TimeExceptionPalette(appearance).background,
                                            in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("预览独白 \(quote.id)，\(quote.text)")
                            .accessibilityIdentifier("galleryQuote\(quote.id)")
                        }
                    }
                    Text("取消语 · 6")
                        .font(.system(.title3, design: .serif))
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Array(TimeExceptionDismissal.all.enumerated()), id: \.element.id) { index, phrase in
                            Button {
                                dismissalIndex = index
                                openPreview()
                            } label: {
                                Text(phrase.text)
                                    .font(.system(.subheadline, design: .serif).italic())
                                    .foregroundStyle(TimeExceptionPalette(appearance).monologue)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(TimeExceptionPalette(appearance).background,
                                                in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("galleryDismissal\(phrase.id)")
                        }
                    }
                    Toggle("随机预览取消语", isOn: $randomDismissal)
                    animationControls
                    if let previewNotice {
                        Text(previewNotice).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(24)
            }
            .background(LuminousTheme.paper)
            if showingLetter {
                TimeExceptionLetter(reduceMotion: reduceMotion, selection: selection, appearance: appearance) {
                    previewNotice = "Rewind 动画已预览；未执行任何重置。"
                    closePreview()
                } onReselect: {
                    previewNotice = "Serendipity 动画已预览；未执行任何重选。"
                    closePreview()
                } onDismiss: {
                    closePreview()
                }
                .zIndex(10)
                VStack {
                    Spacer()
                    HStack(spacing: 24) {
                        Button("上一条") { stepQuote(-1) }
                        Text("\(quoteIndex + 1) / 12")
                            .monospacedDigit()
                        Button("下一条") { stepQuote(1) }
                    }
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(.bottom, 8)
                }
                .zIndex(11)
            }
        }
        .preferredColorScheme(appearance.preferredColorScheme)
    }

    private var appearancePicker: some View {
        Picker("外观", selection: $appearance) {
            ForEach(LuminousAppearance.allCases) { item in
                Text(item.chineseName).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("galleryAppearance")
    }

    private var animationControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("动效预览")
                .font(.system(.title3, design: .serif))
            Text("5")
                .font(.system(.title, design: .serif))
                .foregroundStyle(LuminousTheme.ink)
                .frame(width: 64, height: 64)
                .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 8))
                .modifier(TimeExceptionShake(feedback: shakeFeedback, trigger: shakeTrigger, reduceMotion: reduceMotion))
            HStack {
                ForEach(7...10, id: \.self) { count in
                    Button("第\(count)次") {
                        if count == 10 { openPreview() }
                        else {
                            shakeFeedback = TimeExceptionFeedback.forTap(count)
                            shakeTrigger += 1
                        }
                    }
                    .frame(minHeight: 44)
                }
            }
            HStack(spacing: 16) {
                Button("沙漏翻转") { hourglassTrigger += 1 }
                Button("逆转时钟") { rewindTrigger += 1 }
                Button("星芒绽放") { starTrigger += 1 }
                Button("退出动画") { openPreview() }
            }
            .font(.caption)
            .frame(minHeight: 44)
            HStack(spacing: 28) {
                TimeExceptionHourglass()
                    .stroke(LuminousTheme.filmBrown, lineWidth: 1.3)
                    .frame(width: 26, height: 26)
                    .phaseAnimator([0.0, 180.0], trigger: hourglassTrigger) { view, phase in
                        view.rotationEffect(.degrees(reduceMotion ? 0 : phase))
                    } animation: { _ in .easeInOut(duration: 0.32) }
                TimeExceptionRewindClock()
                    .stroke(LuminousTheme.filmBrown, lineWidth: 1.3)
                    .frame(width: 22, height: 22)
                    .phaseAnimator([0.0, -360.0], trigger: rewindTrigger) { view, phase in
                        view.rotationEffect(.degrees(reduceMotion ? 0 : phase))
                    } animation: { _ in .easeInOut(duration: 0.32) }
                TimeExceptionSerendipityStar()
                    .stroke(LuminousTheme.filmBrown, lineWidth: 1.3)
                    .frame(width: 22, height: 22)
                    .phaseAnimator([1.0, 0.7, 1.12, 1.0], trigger: starTrigger) { view, phase in
                        view.scaleEffect(reduceMotion ? 1 : phase)
                    } animation: { _ in .easeInOut(duration: 0.1) }
            }
            .frame(height: 44)
        }
    }

    private func openPreview() {
        if randomDismissal { dismissalIndex = Int.random(in: TimeExceptionDismissal.all.indices) }
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.24)) {
            showingLetter = true
        }
    }

    private func closePreview() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.16) : .easeOut(duration: 0.20)) {
            showingLetter = false
        }
    }

    private func stepQuote(_ offset: Int) {
        quoteIndex = (quoteIndex + offset + TimeExceptionMonologue.all.count) % TimeExceptionMonologue.all.count
    }
}

private enum TimeExceptionGalleryLaunch {
    private static let args = ProcessInfo.processInfo.arguments

    static var opensImmediately: Bool { args.contains("-timeExceptionGalleryOpen") }

    static var quoteIndex: Int { index(after: "-timeExceptionGalleryQuote", count: TimeExceptionMonologue.all.count) }
    static var dismissalIndex: Int { index(after: "-timeExceptionGalleryDismissal", count: TimeExceptionDismissal.all.count) }
    static var appearance: LuminousAppearance {
        guard let index = args.firstIndex(of: "-timeExceptionGalleryAppearance"), args.indices.contains(index + 1) else { return .darkroom }
        return LuminousAppearance(rawValue: args[index + 1]) ?? .darkroom
    }

    private static func index(after key: String, count: Int) -> Int {
        guard let position = args.firstIndex(of: key), args.indices.contains(position + 1),
              let value = Int(args[position + 1]), (0..<count).contains(value) else { return 0 }
        return value
    }
}
#endif
