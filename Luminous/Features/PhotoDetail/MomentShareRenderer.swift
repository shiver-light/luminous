import ImageIO
import SwiftUI
import UIKit

enum MomentShareTemplateMode: String, CaseIterable, Identifiable {
    case purePhoto
    case editorialCard
    case momentArchive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .purePhoto: "纯净照片"
        case .editorialCard: "摄影作品"
        case .momentArchive: "瞬间档案"
        }
    }

    var subtitle: String {
        switch self {
        case .purePhoto: "仅导出画面，移除精确位置信息"
        case .editorialCard: "暖白杂志相卡与今日命题"
        case .momentArchive: "包含环境与摄影记录的收藏长图"
        }
    }
}

struct MomentShareOptions {
    var includeDirection = true
    var includeWeather = true
    var includeLightAndLunar = true
    var includePerspective = true
    var includeEXIF = true
    var includeCity = true
    var includeExactCoordinates = false
}

enum MomentShareRenderer {
    static func stripGPSMetadata(from jpegData: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(jpegData as CFData, nil),
              let uti = CGImageSourceGetType(source),
              let mutableData = CFDataCreateMutable(nil, 0),
              let destination = CGImageDestinationCreateWithData(mutableData, uti, 1, nil) else {
            return jpegData
        }
        var properties = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        properties[kCGImagePropertyGPSDictionary] = kCFNull
        CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return jpegData }
        return mutableData as Data
    }

    @MainActor
    static func renderEditorialCard(
        image: UIImage,
        promptTitle: String,
        mode: InspirationMode,
        capturedAt: Date,
        archiveNumberText: String?
    ) -> UIImage? {
        let view = EditorialShareCardView(
            image: image,
            promptTitle: mode == .freestyle ? "无题" : promptTitle,
            capturedAt: capturedAt,
            archiveNumberText: archiveNumberText
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        return renderer.uiImage
    }

    @MainActor
    static func renderArchivePoster(
        image: UIImage,
        moment: MomentMetadata,
        promptTitle: String,
        mode: InspirationMode,
        archiveNumberText: String?,
        currentFilmTitle: String?,
        options: MomentShareOptions
    ) -> UIImage? {
        let view = MomentArchiveSharePosterView(
            image: image,
            moment: moment,
            promptTitle: mode == .freestyle ? "无题" : promptTitle,
            archiveNumberText: archiveNumberText,
            currentFilmTitle: currentFilmTitle,
            options: options
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        return renderer.uiImage
    }
}

private struct EditorialShareCardView: View {
    let image: UIImage
    let promptTitle: String
    let capturedAt: Date
    let archiveNumberText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("LUMINOUS")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.6)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                Spacer()
                if let archiveNumberText {
                    Text(archiveNumberText)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            }

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 460)

            VStack(alignment: .leading, spacing: 6) {
                Text(promptTitle)
                    .font(.system(size: 28, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Text(englishDate)
                    .font(.system(size: 11, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            Rectangle()
                .fill(LuminousTheme.divider)
                .frame(height: 0.8)

            HStack {
                Text("Luminous.")
                    .font(.system(size: 15, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Text("ONE DAY. ONE FRAME.")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.3)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }
        }
        .padding(32)
        .frame(width: 524)
        .background(Color(red: 248 / 255, green: 247 / 255, blue: 244 / 255))
    }

    private var englishDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.string(from: capturedAt).uppercased()
    }
}

private struct MomentArchiveSharePosterView: View {
    let image: UIImage
    let moment: MomentMetadata
    let promptTitle: String
    let archiveNumberText: String?
    let currentFilmTitle: String?
    let options: MomentShareOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("LUMINOUS / MOMENT ARCHIVE")
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                Spacer()
                if let archiveNumberText {
                    Text(archiveNumberText)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                }
            }

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 460)

            VStack(alignment: .leading, spacing: 4) {
                Text(promptTitle)
                    .font(.system(size: 26, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Text(dateTimeText)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }

            Rectangle().fill(LuminousTheme.divider).frame(height: 0.8)

            VStack(alignment: .leading, spacing: 10) {
                if options.includeDirection, let o = moment.cameraOrientation,
                   let az = o.normalizedAzimuth, let cn = o.chineseDirection, let clock = o.clockLabel {
                    row("DIRECTION", "\(Int(az.rounded()))° \(o.englishAbbreviation ?? "") · \(cn) · \(clock)")
                }
                if options.includeWeather, let w = moment.weather, w.status == .available, let temp = w.temperatureCelsius {
                    row("ATMOSPHERE", "\(w.condition ?? "") \(Int(temp.rounded()))°C")
                }
                if options.includeLightAndLunar {
                    if let s = moment.solarPosition {
                        row("LIGHT", "\(s.lightPeriod.chineseName) · 太阳高度 \(Int(s.elevationDegrees.rounded()))°")
                    }
                    if let l = moment.lunarPhase {
                        row("LUNAR", "\(l.phase.chineseName) · 照亮 \(Int(l.illuminationPercent.rounded()))%")
                    }
                }
                if options.includePerspective, let o = moment.cameraOrientation {
                    let cat = PerspectiveCategory.classify(elevationDegrees: o.elevationDegrees)
                    row("PERSPECTIVE", "\(cat.chineseTitle) \(Int(abs(o.elevationDegrees).rounded()))°")
                }
                if options.includeEXIF {
                    let parts = [
                        moment.cameraEXIF?.formattedLens,
                        moment.cameraEXIF?.formattedAperture,
                        moment.cameraEXIF?.formattedShutter,
                        moment.cameraEXIF?.iso.map { "ISO \($0)" },
                        currentFilmTitle
                    ].compactMap { $0 }
                    if !parts.isEmpty {
                        row("CAMERA", parts.joined(separator: "  ·  "))
                    }
                }
                if options.includeCity, let city = moment.location?.city {
                    row("LOCATION", city)
                }
                if options.includeExactCoordinates, let lat = moment.location?.latitude, let lon = moment.location?.longitude {
                    row("COORDINATES", String(format: "%.2f°, %.2f°", lat, lon))
                }
            }

            Rectangle().fill(LuminousTheme.divider).frame(height: 0.8)

            HStack {
                Text("Luminous.")
                    .font(.system(size: 15, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Text("ONE DAY. ONE FRAME.")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.3)
                    .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
            }
        }
        .padding(32)
        .frame(width: 524)
        .background(Color(red: 248 / 255, green: 247 / 255, blue: 244 / 255))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .tracking(1.1)
                .foregroundStyle(LuminousArchiveTheme.secondaryMuted)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(LuminousTheme.ink)
            Spacer(minLength: 0)
        }
    }

    private var dateTimeText: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: moment.timeZoneIdentifier) ?? .current
        formatter.dateFormat = "yyyy.MM.dd · HH:mm:ss"
        return formatter.string(from: moment.capturedAt)
    }
}

struct MomentShareSheetView: View {
    let image: UIImage
    let moment: MomentMetadata?
    let promptTitle: String
    let mode: InspirationMode
    let archiveNumberText: String?
    let currentFilmTitle: String?
    let onExportPurePhoto: () async -> URL?

    @Environment(\.dismiss) private var dismiss
    @State private var selectedMode: MomentShareTemplateMode = .editorialCard
    @State private var options = MomentShareOptions()
    @State private var showingExactWarning = false
    @State private var previewImage: UIImage?
    @State private var shareURL: URL?
    @State private var showingActivity = false
    @State private var exporting = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                    Picker("分享模板", selection: $selectedMode) {
                        ForEach(MomentShareTemplateMode.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(selectedMode.subtitle)
                        .font(.footnote)
                        .foregroundStyle(LuminousArchiveTheme.secondaryMuted)

                    if let previewImage {
                        Image(uiImage: previewImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 340)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    if selectedMode == .momentArchive, moment != nil {
                        VStack(alignment: .leading, spacing: 0) {
                            SettingsToggleRow(title: "拍摄方向", isOn: $options.includeDirection)
                            SettingsDivider()
                            SettingsToggleRow(title: "当时天气", isOn: $options.includeWeather)
                            SettingsDivider()
                            SettingsToggleRow(title: "光照与月相", isOn: $options.includeLightAndLunar)
                            SettingsDivider()
                            SettingsToggleRow(title: "拍摄姿态", isOn: $options.includePerspective)
                            SettingsDivider()
                            SettingsToggleRow(title: "摄影参数", isOn: $options.includeEXIF)
                            SettingsDivider()
                            SettingsToggleRow(title: "拍摄城市", isOn: $options.includeCity)
                            if moment?.location?.latitude != nil {
                                SettingsDivider()
                                SettingsToggleRow(
                                    title: "包含精确位置",
                                    subtitle: "默认关闭；开启后将显示拍摄经纬度。",
                                    isOn: $options.includeExactCoordinates
                                )
                                .onChange(of: options.includeExactCoordinates) { _, newValue in
                                    if newValue { showingExactWarning = true }
                                }
                            }
                        }
                    }
                }
                .padding(LuminousSpacing.large)
            }
            .background(LuminousTheme.paper.ignoresSafeArea())
            .navigationTitle("分享作品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(exporting ? "生成中…" : "分享") {
                        performShare()
                    }
                    .disabled(exporting)
                }
            }
            .alert("分享精确位置提示", isPresented: $showingExactWarning) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("分享图片中将包含经纬度信息，请确认分享对象可信。")
            }
            .sheet(isPresented: $showingActivity) {
                if let shareURL {
                    ActivityShareController(url: shareURL)
                }
            }
            .onAppear { refreshPreview() }
            .onChange(of: selectedMode) { _, _ in refreshPreview() }
            .onChange(of: options.includeDirection) { _, _ in refreshPreview() }
            .onChange(of: options.includeWeather) { _, _ in refreshPreview() }
            .onChange(of: options.includeLightAndLunar) { _, _ in refreshPreview() }
            .onChange(of: options.includePerspective) { _, _ in refreshPreview() }
            .onChange(of: options.includeEXIF) { _, _ in refreshPreview() }
            .onChange(of: options.includeCity) { _, _ in refreshPreview() }
            .onChange(of: options.includeExactCoordinates) { _, _ in refreshPreview() }
        }
    }

    @MainActor
    private func refreshPreview() {
        switch selectedMode {
        case .purePhoto:
            previewImage = image
        case .editorialCard:
            previewImage = MomentShareRenderer.renderEditorialCard(
                image: image,
                promptTitle: promptTitle,
                mode: mode,
                capturedAt: moment?.capturedAt ?? Date(),
                archiveNumberText: archiveNumberText
            )
        case .momentArchive:
            if let moment {
                previewImage = MomentShareRenderer.renderArchivePoster(
                    image: image,
                    moment: moment,
                    promptTitle: promptTitle,
                    mode: mode,
                    archiveNumberText: archiveNumberText,
                    currentFilmTitle: currentFilmTitle,
                    options: options
                )
            } else {
                previewImage = image
            }
        }
    }

    private func performShare() {
        exporting = true
        Task { @MainActor in
            defer { exporting = false }
            switch selectedMode {
            case .purePhoto:
                if let url = await onExportPurePhoto(),
                   let raw = try? Data(contentsOf: url) {
                    let clean = MomentShareRenderer.stripGPSMetadata(from: raw)
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("luminous-share-\(UUID().uuidString).jpg")
                    try? clean.write(to: tempURL, options: .atomic)
                    shareURL = tempURL
                    showingActivity = true
                }
            case .editorialCard, .momentArchive:
                if let rendered = previewImage, let data = rendered.jpegData(compressionQuality: 0.92) {
                    let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("luminous-share-\(UUID().uuidString).jpg")
                    try? data.write(to: tempURL, options: .atomic)
                    shareURL = tempURL
                    showingActivity = true
                }
            }
        }
    }
}

private struct ActivityShareController: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
