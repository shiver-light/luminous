import SwiftUI
import UIKit

@MainActor
struct PhotoDetailView<EditorDestination: View>: View {
    let dayKey: String
    var viewModel: LibraryViewModel?
    var initialTarget: ArtworkPresentationTarget = .mine
    @ViewBuilder let editorDestination: () -> EditorDestination

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingDelete = false
    @State private var showingFullScreen = false
    @State private var showingShareTemplates = false
    @State private var showingDocumentPicker = false
    @State private var exporting = false
    @State private var exportURL: URL?
    @State private var selectedArchiveSection: ArchiveSectionKind?
    @State private var navigateToArchive = false
    @State private var selectedFramePage = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                topBar

                titleHeader

                photoStage

                photoCaptionLine

                if let moment = viewModel?.selectedMoment {
                    let summaryItems = MomentSummarySelector.select(from: moment)
                    VStack(spacing: 0) {
                        if summaryItems.count >= 2 {
                            MomentSummaryView(items: summaryItems) { section in
                                selectedArchiveSection = section
                                navigateToArchive = true
                            }
                        }

                        if moment.hasAnyArchiveContent {
                            VStack(spacing: 0) {
                                SettingsDivider(subtle: false)
                                Button {
                                    selectedArchiveSection = nil
                                    navigateToArchive = true
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "doc.text.magnifyingglass")
                                            .font(.system(size: 16, weight: .light))
                                            .foregroundStyle(LuminousTheme.forest)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("瞬间档案")
                                                .font(.body)
                                                .foregroundStyle(LuminousTheme.ink)
                                                .lineLimit(1)
                                            Text("MOMENT ARCHIVE")
                                                .font(.system(size: 10, weight: .medium))
                                                .tracking(1.1)
                                                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                                                .lineLimit(1)
                                        }
                                        .layoutPriority(1)

                                        Spacer(minLength: 8)

                                        if summaryItems.count == 1, let only = summaryItems.first {
                                            HStack(spacing: 5) {
                                                MomentSummaryIconView(kind: only.icon, size: 16)
                                                Text(only.valueText)
                                                    .font(.subheadline.monospacedDigit())
                                                    .foregroundStyle(LuminousTheme.ink)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.8)
                                            }
                                            .padding(.trailing, 2)
                                        }

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                                    }
                                    .frame(minHeight: 54)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(
                                    summaryItems.count == 1 && summaryItems.first != nil
                                        ? "瞬间档案，\(summaryItems[0].accessibilityText)"
                                        : "瞬间档案，查看拍摄方向、光照、天气与摄影参数"
                                )
                            }
                        }
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: summaryItems.map(\.id))
                }

                if viewModel?.selectedArtwork != nil {
                    bottomActionRow
                }

                if let error = viewModel?.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(LuminousTheme.danger)
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.extraLarge)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .navigationDestination(isPresented: $navigateToArchive) {
            if let moment = viewModel?.selectedMoment {
                MomentArchiveView(
                    moment: moment,
                    thumbnail: viewModel?.selectedImage.flatMap(UIImage.init(data:)),
                    promptTitle: viewModel?.selectedPrompt ?? "无题",
                    mode: viewModel?.selectedMode ?? .serendipity,
                    archiveNumberText: viewModel?.archiveNumberText,
                    currentFilmTitle: viewModel?.currentFilmTitle,
                    promptTheme: viewModel?.selectedTheme,
                    developmentSnapshot: viewModel?.adjustments.developmentSnapshot,
                    acrossTimeWork: viewModel?.selectedAcrossTimeWork,
                    togetherArchive: viewModel?.selectedTogetherArchive,
                    chromaSignature: viewModel?.selectedChroma,
                    initialSection: selectedArchiveSection,
                    onShare: { showingShareTemplates = true }
                )
            }
        }
        .fullScreenCover(isPresented: $showingFullScreen) {
            let frames = viewModel?.selectedComposedFrames ?? []
            let activeData: Data? = {
                if frames.count >= 2 {
                    let idx = min(max(selectedFramePage, 0), frames.count - 1)
                    return frames[idx]
                }
                return viewModel?.selectedImage
            }()
            if let data = activeData, let image = UIImage(data: data) {
                PhotoFullScreenView(image: image)
            }
        }
        .onAppear {
            applyInitialTarget()
        }
        .onChange(of: initialTarget) { _, _ in
            applyInitialTarget()
        }
        .onChange(of: viewModel?.selectedComposedFrames.count ?? 0) { _, _ in
            applyInitialTarget()
        }
        .sheet(isPresented: $showingShareTemplates) {
            if let data = viewModel?.selectedImage, let image = UIImage(data: data) {
                MomentShareSheetView(
                    image: image,
                    moment: viewModel?.selectedMoment,
                    promptTitle: viewModel?.selectedPrompt ?? "无题",
                    mode: viewModel?.selectedMode ?? .serendipity,
                    archiveNumberText: viewModel?.archiveNumberText,
                    currentFilmTitle: viewModel?.currentFilmTitle,
                    onExportPurePhoto: { await viewModel?.export(original: false) }
                )
            }
        }
        .sheet(isPresented: $showingDocumentPicker) {
            if let exportURL {
                ArchiveDocumentPicker(url: exportURL)
            }
        }
        .confirmationDialog("删除作品后无法恢复，今日快门也不会返还。", isPresented: $showingDelete) {
            Button("删除作品", role: .destructive) {
                Task {
                    await viewModel?.deleteSelected()
                    if viewModel?.selectedArtwork == nil { dismiss() }
                }
            }
            Button("取消", role: .cancel) {}
        }
        .task {
            await viewModel?.open(dayKey: dayKey)
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回")

            Spacer()

            Text("LUMINOUS / ARCHIVE")
                .font(.system(size: 10.5, weight: .medium))
                .tracking(1.3)
                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)

            Spacer()

            let frames = viewModel?.selectedComposedFrames ?? []
            let isPartnerReadOnly = (frames.count == 2 && selectedFramePage == 1)
            if viewModel?.selectedArtwork != nil && !isPartnerReadOnly {
                Menu {
                    Button {
                        prepareExport(original: false)
                    } label: {
                        Label("导出调整后", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        prepareExport(original: true)
                    } label: {
                        Label("导出原图", systemImage: "photo")
                    }
                    Button {
                        showingShareTemplates = true
                    } label: {
                        Label("分享作品", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        showingDelete = true
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(LuminousTheme.ink)
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .disabled(exporting)
                .accessibilityLabel("更多操作")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
    }

    private var titleHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                if let capturedAt = viewModel?.selectedArtwork?.capturedAt {
                    Text(englishDate(capturedAt))
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
                Spacer()
                if let archiveNum = viewModel?.archiveNumberText {
                    Text(archiveNum)
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            }

            if viewModel?.selectedMode == .freestyle {
                VStack(alignment: .leading, spacing: 2) {
                    Text("无题")
                        .font(.system(size: 32, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    Text("UNTITLED")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.3)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            } else if let work = viewModel?.selectedAcrossTimeWork, work.state == .completed {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(work.format.englishName) · \(work.firstCaptureDate) — \(work.secondCaptureDate ?? work.firstCaptureDate)")
                        .font(.system(size: 10.5, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    Text(work.pairedPromptSnapshot?.title ?? (viewModel?.selectedPrompt ?? "跨日作品"))
                        .font(.system(size: 32, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    if let paired = work.pairedPromptSnapshot {
                        Text("01 · \(paired.firstPrompt)    02 · \(paired.secondPrompt)")
                            .font(.footnote)
                            .foregroundStyle(LuminousTheme.muted)
                    }
                }
            } else if let togetherCtx = viewModel?.selectedTogetherContext {
                VStack(alignment: .leading, spacing: 4) {
                    let formatLabel = togetherCtx.captureFormat == "halfFrame"
                        ? "BETWEEN US · HALF FRAME"
                        : (togetherCtx.captureFormat == "doubleExposure" ? "BETWEEN US · DOUBLE EXPOSURE" : "BETWEEN US")
                    Text(togetherCtx.englishTitle ?? formatLabel)
                        .font(.system(size: 10.5, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    Text(togetherCtx.promptTitle)
                        .font(.system(size: 32, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    if let first = togetherCtx.firstPrompt, let second = togetherCtx.secondPrompt {
                        Text("01 · \(first)    02 · \(second)")
                            .font(.footnote)
                            .foregroundStyle(LuminousTheme.muted)
                    } else if let assigned = togetherCtx.assignedPrompt, !assigned.isEmpty, assigned != togetherCtx.promptTitle {
                        Text("我的视角 · \(assigned)")
                            .font(.footnote)
                            .foregroundStyle(LuminousTheme.muted)
                    }
                }
            } else if let theme = viewModel?.selectedTheme {
                InspirationThemeView(theme: theme, size: .detail)
            } else {
                Text(viewModel?.selectedPrompt ?? "当日命题")
                    .font(.system(size: 32, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
            }
        }
    }

    private func applyInitialTarget() {
        let count = viewModel?.selectedComposedFrames.count ?? 0
        switch initialTarget {
        case .partner:
            selectedFramePage = (count == 2) ? 1 : 0
        case .role01:
            selectedFramePage = (count >= 2) ? 1 : 0
        case .role02:
            selectedFramePage = (count >= 3) ? 2 : ((count == 2) ? 1 : 0)
        case .mine, .composed:
            selectedFramePage = 0
        }
    }

    private var photoStage: some View {
        Group {
            let frames = viewModel?.selectedComposedFrames ?? []
            if frames.count >= 2 {
                let safeIndex = min(max(selectedFramePage, 0), frames.count - 1)
                let defaultLabels = frames.count == 2
                    ? ["01 / ME", "02 / YOU"]
                    : ["01 共同作品", "02 第一张原片", "03 第二张原片"]
                let labels = (viewModel?.selectedComposedFrameLabels.count == frames.count)
                    ? (viewModel?.selectedComposedFrameLabels ?? defaultLabels)
                    : defaultLabels
                VStack(spacing: 10) {
                    if let image = UIImage(data: frames[safeIndex]) {
                        Button {
                            showingFullScreen = true
                        } label: {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(labels[safeIndex])
                    }
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            ForEach(0..<frames.count, id: \.self) { idx in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedFramePage = idx
                                    }
                                } label: {
                                    Circle()
                                        .fill(idx == safeIndex ? LuminousTheme.ink : LuminousTheme.muted.opacity(0.35))
                                        .frame(width: idx == safeIndex ? 6 : 5, height: idx == safeIndex ? 6 : 5)
                                        .padding(4)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(labels[idx])
                            }
                        }
                        Text(labels[safeIndex])
                            .font(.system(size: 10.5, weight: .medium))
                            .tracking(0.8)
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                }
            } else if let data = viewModel?.selectedImage, let image = UIImage(data: data) {
                Button {
                    showingFullScreen = true
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("作品照片，轻点全屏欣赏")
            } else {
                ProgressView("读取作品中")
                    .frame(maxWidth: .infinity, minHeight: 280)
            }
        }
    }

    private var photoCaptionLine: some View {
        let timeStr = viewModel?.selectedArtwork.map { shortTime($0.capturedAt) }
        let cityStr = viewModel?.selectedMoment?.location?.city
        let leftParts = [timeStr, cityStr].compactMap { $0 }
        let filmStr: String? = {
            guard let base = viewModel?.currentFilmTitle else { return nil }
            guard let dev = viewModel?.adjustments.developmentSnapshot,
                  dev.mode != SeasonalDevelopmentMode.standard.rawValue,
                  TemperatureResponseProfile.isSupportedPolaroid(dev.filmStockID) else {
                return base
            }
            let devState = DevelopmentState(rawValue: dev.developmentState) ?? .normal
            let tag = devState.titleEn.uppercased()
            if dev.temperatureSource == TemperatureSource.actual.rawValue, let temp = dev.temperatureCelsius {
                return "\(base) · \(Int(temp.rounded()))°C · \(tag)"
            }
            return "\(base) · SIMULATED \(tag)"
        }()

        return Group {
            if !leftParts.isEmpty || filmStr != nil {
                HStack(alignment: .firstTextBaseline) {
                    if !leftParts.isEmpty {
                        Text(leftParts.joined(separator: " · "))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                    Spacer()
                    if let filmStr {
                        Text(filmStr)
                            .font(.footnote)
                            .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                    }
                }
            }
        }
    }

    private var bottomActionRow: some View {
        VStack(spacing: 0) {
            SettingsDivider(subtle: false)
                .padding(.bottom, LuminousSpacing.medium)

            HStack(spacing: 0) {
                Button {
                    showingShareTemplates = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18, weight: .light))
                        Text("分享")
                            .font(.caption)
                    }
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    editorDestination()
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .light))
                        Text("调整")
                            .font(.caption)
                    }
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("调整图像")

                Button {
                    prepareExport(original: false)
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 18, weight: .light))
                        Text("导出")
                            .font(.caption)
                    }
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .disabled(exporting)
            }
        }
    }

    private func prepareExport(original: Bool) {
        guard !exporting, let viewModel else { return }
        exporting = true
        Task { @MainActor in
            defer { exporting = false }
            guard let url = await viewModel.export(original: original) else { return }
            exportURL = url
            showingDocumentPicker = true
        }
    }

    private func englishDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.string(from: date).uppercased()
    }

    private func shortTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

private struct ArchiveDocumentPicker: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}
