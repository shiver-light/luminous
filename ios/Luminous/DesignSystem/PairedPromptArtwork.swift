import SwiftUI

/// 统一双联命题图形组件（半格并置 / 双曝重叠，适配三套外观主题）
struct PairedPromptArtwork: View {
    let prompt: PairedPrompt
    let size: ThemeDisplaySize

    private var format: CaptureFormat { prompt.captureFormat }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                if format == .halfFrame {
                    halfFrameArtwork(width: w, height: h)
                } else {
                    doubleExposureArtwork(width: w, height: h)
                }
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(4.0 / 3.0, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func halfFrameArtwork(width w: CGFloat, height h: CGFloat) -> some View {
        let gap = max(2, w * 0.03)
        let cellW = (w - gap) * 0.5
        let cellH = h * 0.92
        HStack(spacing: gap) {
            halfFrameCell(side: 0, width: cellW, height: cellH)
            halfFrameCell(side: 1, width: cellW, height: cellH)
        }
    }

    @ViewBuilder
    private func halfFrameCell(side: Int, width w: CGFloat, height h: CGFloat) -> some View {
        let parsedColors = (prompt.colors ?? []).compactMap(Color.themeHex)
        let customFill: Color? = (prompt.visualType == "color" || prompt.visualType == "temperature") && parsedColors.indices.contains(side)
            ? parsedColors[side] : nil

        ZStack {
            RoundedRectangle(cornerRadius: size == .full ? 8 : 4)
                .fill(customFill ?? LuminousTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: size == .full ? 8 : 4)
                        .strokeBorder(LuminousTheme.divider, lineWidth: 0.7)
                )

            if customFill == nil {
                halfFrameMotif(side: side, width: w, height: h)
            }
        }
        .frame(width: w, height: h)
    }

    @ViewBuilder
    private func halfFrameMotif(side: Int, width w: CGFloat, height h: CGFloat) -> some View {
        let r = min(w, h)
        switch prompt.visualType {
        case "light":
            if side == 0 {
                Circle().stroke(LuminousTheme.forest, lineWidth: 1.4).frame(width: r * 0.42, height: r * 0.42)
            } else {
                Circle().fill(LuminousTheme.forest.opacity(0.82)).frame(width: r * 0.42, height: r * 0.42)
            }
        case "distance":
            let d = side == 0 ? r * 0.22 : r * 0.52
            Circle().fill(LuminousTheme.forest.opacity(side == 0 ? 0.55 : 0.9)).frame(width: d, height: d)
        case "motion":
            if side == 0 {
                Rectangle().fill(LuminousTheme.forest).frame(width: w * 0.55, height: 1.4)
            } else {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.2, y: h * 0.5))
                    p.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.5), control: CGPoint(x: w * 0.35, y: h * 0.36))
                    p.addQuadCurve(to: CGPoint(x: w * 0.8, y: h * 0.5), control: CGPoint(x: w * 0.65, y: h * 0.64))
                }
                .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        case "space":
            if side == 0 {
                Rectangle().stroke(LuminousTheme.forest, lineWidth: 1.2).frame(width: r * 0.44, height: r * 0.54)
            } else {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.22, y: h * 0.56))
                    p.addQuadCurve(to: CGPoint(x: w * 0.78, y: h * 0.44), control: CGPoint(x: w * 0.5, y: h * 0.32))
                }
                .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        case "time":
            Path { p in
                let c = CGPoint(x: w * 0.5, y: h * 0.5)
                p.addArc(center: c, radius: r * 0.24, startAngle: .degrees(side == 0 ? 180 : 0), endAngle: .degrees(side == 0 ? 360 : 180), clockwise: false)
            }
            .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
        case "walk":
            Path { p in
                let y = h * 0.5
                if side == 0 {
                    p.move(to: CGPoint(x: w * 0.22, y: y + 8))
                    p.addLine(to: CGPoint(x: w * 0.76, y: y - 8))
                } else {
                    p.move(to: CGPoint(x: w * 0.76, y: y - 8))
                    p.addLine(to: CGPoint(x: w * 0.22, y: y + 8))
                }
            }
            .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: side == 0 ? [] : [3, 3]))
        case "geometry":
            if side == 0 {
                Circle().stroke(LuminousTheme.forest, lineWidth: 1.4).frame(width: r * 0.44, height: r * 0.44)
            } else {
                Rectangle().stroke(LuminousTheme.forest, lineWidth: 1.4).frame(width: r * 0.42, height: r * 0.42)
            }
        case "nature":
            if side == 0 {
                Rectangle().stroke(LuminousTheme.forest, lineWidth: 1.3).frame(width: r * 0.36, height: r * 0.56)
            } else {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.72))
                    p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.32))
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.52))
                    p.addLine(to: CGPoint(x: w * 0.35, y: h * 0.40))
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.46))
                    p.addLine(to: CGPoint(x: w * 0.65, y: h * 0.36))
                }
                .stroke(LuminousTheme.forest, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            }
        default:
            Circle()
                .stroke(LuminousTheme.forest.opacity(side == 0 ? 0.5 : 0.9), lineWidth: 1.3)
                .frame(width: r * (side == 0 ? 0.32 : 0.44), height: r * (side == 0 ? 0.32 : 0.44))
        }
    }

    @ViewBuilder
    private func doubleExposureArtwork(width w: CGFloat, height h: CGFloat) -> some View {
        let r = min(w, h)
        let parsedColors = (prompt.colors ?? []).compactMap(Color.themeHex)
        let c1 = parsedColors.first ?? LuminousTheme.forest
        let c2 = parsedColors.dropFirst().first ?? LuminousTheme.filmBrown

        ZStack {
            switch prompt.visualType {
            case "overlap":
                Circle()
                    .fill(c1.opacity(0.26))
                    .frame(width: r * 0.54, height: r * 0.54)
                    .offset(x: -r * 0.14)
                Path { p in
                    p.move(to: CGPoint(x: w * 0.56, y: h * 0.78))
                    p.addLine(to: CGPoint(x: w * 0.56, y: h * 0.24))
                    p.move(to: CGPoint(x: w * 0.56, y: h * 0.54))
                    p.addLine(to: CGPoint(x: w * 0.40, y: h * 0.36))
                    p.move(to: CGPoint(x: w * 0.56, y: h * 0.46))
                    p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.32))
                }
                .stroke(c2.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            case "city", "architecture":
                Rectangle()
                    .stroke(c1.opacity(0.72), lineWidth: 1.3)
                    .frame(width: r * 0.42, height: r * 0.64)
                    .offset(x: -r * 0.10, y: r * 0.04)
                Circle()
                    .stroke(c2.opacity(0.62), style: StrokeStyle(lineWidth: 1.3, dash: [4, 3]))
                    .frame(width: r * 0.52, height: r * 0.52)
                    .offset(x: r * 0.14, y: -r * 0.08)
            case "cosmos":
                Circle()
                    .fill(c1.opacity(0.18))
                    .frame(width: r * 0.66, height: r * 0.66)
                ForEach(0..<5, id: \.self) { i in
                    let angle = Double(i) * 1.25 + Double(prompt.visualSeed % 7) * 0.2
                    Circle()
                        .fill(c2.opacity(0.85))
                        .frame(width: 4, height: 4)
                        .offset(x: CGFloat(cos(angle)) * r * 0.24, y: CGFloat(sin(angle)) * r * 0.20)
                }
            case "water":
                Circle()
                    .stroke(c1.opacity(0.7), lineWidth: 1.3)
                    .frame(width: r * 0.46, height: r * 0.46)
                    .offset(y: -r * 0.06)
                Path { p in
                    for row in 0..<3 {
                        let y = h * 0.56 + CGFloat(row) * r * 0.11
                        p.move(to: CGPoint(x: w * 0.24, y: y))
                        p.addQuadCurve(to: CGPoint(x: w * 0.76, y: y), control: CGPoint(x: w * 0.5, y: y - 5))
                    }
                }
                .stroke(c2.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            case "spaceTime":
                Rectangle()
                    .stroke(c1.opacity(0.65), lineWidth: 1.3)
                    .frame(width: r * 0.48, height: r * 0.58)
                    .offset(x: -r * 0.08, y: -r * 0.04)
                Rectangle()
                    .stroke(c2.opacity(0.75), lineWidth: 1.3)
                    .frame(width: r * 0.48, height: r * 0.58)
                    .offset(x: r * 0.08, y: r * 0.04)
            default:
                Circle()
                    .fill(c1.opacity(0.24))
                    .frame(width: r * 0.54, height: r * 0.54)
                    .offset(x: -r * 0.14)
                Circle()
                    .stroke(c2.opacity(0.82), lineWidth: 1.45)
                    .frame(width: r * 0.54, height: r * 0.54)
                    .offset(x: r * 0.14)
            }
        }
    }
}

/// 极简线性 Format 图标（Single / Half Frame / Double Exposure）
struct CaptureFormatIcon: View {
    let format: CaptureFormat
    var size: CGFloat = 20
    var color: Color = LuminousTheme.ink

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let stroke = StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)

            switch format {
            case .single:
                let rect = CGRect(x: w * 0.18, y: h * 0.14, width: w * 0.64, height: h * 0.72)
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 2), with: .color(color), style: stroke)
            case .halfFrame:
                let rect = CGRect(x: w * 0.12, y: h * 0.22, width: w * 0.76, height: h * 0.56)
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 2), with: .color(color), style: stroke)
                var div = Path()
                div.move(to: CGPoint(x: w * 0.5, y: h * 0.22))
                div.addLine(to: CGPoint(x: w * 0.5, y: h * 0.78))
                ctx.stroke(div, with: .color(color), style: stroke)
            case .doubleExposure:
                let r = min(w, h) * 0.28
                let c1 = CGRect(x: w * 0.36 - r, y: h * 0.5 - r, width: r * 2, height: r * 2)
                let c2 = CGRect(x: w * 0.64 - r, y: h * 0.5 - r, width: r * 2, height: r * 2)
                ctx.stroke(Path(ellipseIn: c1), with: .color(color), style: stroke)
                ctx.stroke(Path(ellipseIn: c2), with: .color(color), style: stroke)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 轻量 Format 选择 Sheet（不修改已有未完成作品锁定的格式）
struct CaptureFormatSheet: View {
    let selectedFormat: CaptureFormat
    let isFormatLocked: Bool
    let hasUnfinishedWork: Bool
    let onSelect: (CaptureFormat) -> Void
    var onFinalizeUnfinished: (() -> Void)? = nil
    var isPaired: Bool = false
    var isTogetherScope: Bool = false
    var selectedTogetherMode: TogetherCaptureMode = .twoHalves
    var selectedTogetherSchedule: CaptureSchedule = .sameDay
    var onSelectTogetherScope: ((Bool) -> Void)? = nil
    var onSelectTogetherMode: ((TogetherCaptureMode) -> Void)? = nil
    var onSelectTogetherSchedule: ((CaptureSchedule) -> Void)? = nil
    var onInvitePartner: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var activeTogetherTab: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("FORMAT")
                    .font(LuminousTypography.eyebrow)
                    .tracking(1.6)
                    .foregroundStyle(LuminousTheme.muted)
                Spacer()
                if isPaired {
                    HStack(spacing: 16) {
                        Button("个人") { activeTogetherTab = false; onSelectTogetherScope?(false) }
                            .font(.system(size: 13, weight: !activeTogetherTab ? .medium : .regular))
                            .foregroundStyle(!activeTogetherTab ? LuminousTheme.ink : LuminousTheme.muted)
                        Button("彼此") { activeTogetherTab = true; onSelectTogetherScope?(true) }
                            .font(.system(size: 13, weight: activeTogetherTab ? .medium : .regular))
                            .foregroundStyle(activeTogetherTab ? LuminousTheme.ink : LuminousTheme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }

            if isPaired && activeTogetherTab {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 0) {
                        ForEach(TogetherCaptureMode.allCases, id: \.self) { mode in
                            let isSelected = mode == selectedTogetherMode
                            Button {
                                guard !isFormatLocked else { return }
                                onSelectTogetherMode?(mode)
                                if mode == .samePrompt {
                                    dismiss()
                                }
                            } label: {
                                VStack(spacing: 8) {
                                    TogetherFormatIcon(
                                        mode: mode,
                                        color: isSelected ? LuminousTheme.forest : LuminousTheme.muted
                                    )
                                    Text(mode.title)
                                        .font(.system(size: 15, weight: isSelected ? .medium : .regular))
                                        .foregroundStyle(isSelected ? LuminousTheme.ink : LuminousTheme.muted)
                                    Text(mode.englishTitle)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .tracking(0.8)
                                        .foregroundStyle(LuminousTheme.tertiary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                    Rectangle()
                                        .fill(isSelected ? LuminousTheme.forest : Color.clear)
                                        .frame(width: 24, height: 1.5)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(isFormatLocked && !isSelected)
                        }
                    }

                    if selectedTogetherMode != .samePrompt {
                        HStack(spacing: 18) {
                            Text("拍摄时间")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.muted)
                            Spacer()
                            ForEach(CaptureSchedule.allCases, id: \.self) { sched in
                                let active = sched == selectedTogetherSchedule
                                Button {
                                    guard !isFormatLocked else { return }
                                    onSelectTogetherSchedule?(sched)
                                    dismiss()
                                } label: {
                                    VStack(spacing: 3) {
                                        Text(sched.title)
                                            .font(.system(size: 14, weight: active ? .medium : .regular))
                                            .foregroundStyle(active ? LuminousTheme.ink : LuminousTheme.muted)
                                        Rectangle()
                                            .fill(active ? LuminousTheme.ink : Color.clear)
                                            .frame(width: 20, height: 1)
                                    }
                                    .frame(minHeight: 36)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else {
            HStack(spacing: 0) {
                ForEach(CaptureFormat.allCases) { format in
                    let isSelected = format == selectedFormat
                    Button {
                        guard !isFormatLocked else { return }
                        onSelect(format)
                        dismiss()
                    } label: {
                        VStack(spacing: 8) {
                            CaptureFormatIcon(
                                format: format,
                                size: 22,
                                color: isSelected ? LuminousTheme.forest : LuminousTheme.muted
                            )
                            Text(format.chineseName)
                                .font(.system(size: 15, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? LuminousTheme.ink : LuminousTheme.muted)
                            Text(format.englishName)
                                .font(.system(size: 9.5, weight: .medium))
                                .tracking(0.8)
                                .foregroundStyle(LuminousTheme.tertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)

                            Rectangle()
                                .fill(isSelected ? LuminousTheme.forest : Color.clear)
                                .frame(width: 24, height: 1.5)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isFormatLocked && !isSelected)
                    .opacity(isFormatLocked && !isSelected ? 0.35 : 1.0)
                    .accessibilityLabel("\(format.chineseName)，\(format.shortDescriptionZh)")
                }
            }
            }

            Divider().overlay(LuminousTheme.divider)

            Text(selectedFormat.shortDescriptionZh)
                .font(LuminousTypography.supporting)
                .foregroundStyle(LuminousTheme.muted)

            if isFormatLocked {
                Text("今日快门或当前未完成作品已锁定拍摄方式。")
                    .font(.caption)
                    .foregroundStyle(LuminousTheme.tertiary)
            }

            if hasUnfinishedWork, let onFinalizeUnfinished {
                Button {
                    dismiss()
                    onFinalizeUnfinished()
                } label: {
                    Text("结束这组作品")
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.danger)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }

            if !isPaired, let onInvitePartner {
                Button {
                    dismiss()
                    onInvitePartner()
                } label: {
                    Text("＋ 邀请一个人")
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.muted)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .onAppear { activeTogetherTab = isTogetherScope }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LuminousTheme.paper.ignoresSafeArea())
        .presentationDetents([.height(hasUnfinishedWork ? 320 : 280)])
        .presentationDragIndicator(.visible)
    }
}

private struct TogetherFormatIcon: View {
    let mode: TogetherCaptureMode
    let color: Color

    var body: some View {
        Canvas { context, size in
            let stroke = StrokeStyle(lineWidth: 1.3)
            switch mode {
            case .samePrompt:
                let rect = CGRect(x: 5, y: 4, width: 16, height: 14)
                context.stroke(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(color), style: stroke)
            case .twoHalves:
                let outer = CGRect(x: 2, y: 4, width: 22, height: 14)
                context.stroke(Path(roundedRect: outer, cornerRadius: 1.5), with: .color(color), style: stroke)
                var mid = Path()
                mid.move(to: CGPoint(x: outer.midX, y: outer.minY))
                mid.addLine(to: CGPoint(x: outer.midX, y: outer.maxY))
                context.stroke(mid, with: .color(color), style: stroke)
            case .doubleExposure:
                let c1 = CGRect(x: 3, y: 4, width: 14, height: 14)
                let c2 = CGRect(x: 9, y: 4, width: 14, height: 14)
                context.stroke(Path(ellipseIn: c1), with: .color(color), style: stroke)
                context.stroke(Path(ellipseIn: c2), with: .color(color), style: stroke)
            }
        }
        .frame(width: 26, height: 22)
    }
}
