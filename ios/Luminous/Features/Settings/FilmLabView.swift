#if DEBUG
import PhotosUI
import SwiftUI
import UIKit

@MainActor
struct FilmLabView: View {
    @State private var selectedProfileID: String = FilmProfileCatalog.polaroid600.id
    @State private var workingProfiles: [String: FilmProfile] = Dictionary(
        uniqueKeysWithValues: FilmProfileCatalog.allProfiles.map { ($0.id, $0) }
    )
    @State private var renderOptions = FilmRenderOptions()
    @State private var includePaper = true
    @State private var seed: UInt64 = 19810600
    @State private var sourceImageData: Data = FilmLabView.makeSamplePhotoData()
    @State private var pickerItem: PhotosPickerItem?

    @State private var comparisonImages: [String: UIImage] = [:]
    @State private var detailImage: UIImage?
    @State private var isRendering = false
    @State private var zoomScale: CGFloat = 1.0
    @State private var exportedJSON: String?
    @State private var showingJSONSheet = false
    @State private var seasonalEnabled = false
    @State private var debugTemperatureCelsius: Double = -5.0
    @State private var debugIncludeDefects = true
    @State private var debugForcedDefect: ChemicalDefectType = .none

    private var currentProfile: FilmProfile {
        workingProfiles[selectedProfileID] ?? FilmProfileCatalog.polaroid600
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                EditorialPageHeader(
                    eyebrow: "DEBUG / FILM LAB",
                    title: "Film Lab",
                    subtitle: "Polaroid Classics 参数调试与四款胶片实拍对比。"
                )

                sourceAndActionsBar

                detailPreviewSection

                comparisonGridSection

                profileSelectorSection

                seasonalLabSection

                stageTogglesSection

                parameterSlidersSection
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.extraLarge)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .task { await renderAll() }
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    sourceImageData = data
                    await renderAll()
                }
            }
        }
        .sheet(isPresented: $showingJSONSheet) {
            NavigationStack {
                ScrollView {
                    Text(exportedJSON ?? "")
                        .font(.caption.monospaced())
                        .padding()
                        .textSelection(.enabled)
                }
                .navigationTitle("\(currentProfile.name) JSON")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("关闭") { showingJSONSheet = false }
                    }
                }
            }
        }
    }

    private var sourceAndActionsBar: some View {
        HStack(spacing: 12) {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("导入测试照片", systemImage: "photo")
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(LuminousTheme.divider, lineWidth: 1))
            }

            Button("重置默认") {
                workingProfiles[selectedProfileID] = FilmProfileCatalog.profile(id: selectedProfileID) ?? FilmProfileCatalog.polaroid600
                renderOptions = FilmRenderOptions()
                Task { await renderCurrent() }
            }
            .font(.subheadline)
            .foregroundStyle(LuminousTheme.forest)

            Spacer()

            Button("导出 JSON") {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                if let data = try? encoder.encode(currentProfile) {
                    exportedJSON = String(data: data, encoding: .utf8)
                    showingJSONSheet = true
                }
            }
            .font(.subheadline)
            .foregroundStyle(LuminousTheme.forest)
        }
    }

    private var detailPreviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(currentProfile.name) · \(currentProfile.eraLabel)")
                    .font(.headline)
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Toggle("相纸", isOn: $includePaper)
                    .labelsHidden()
                    .tint(LuminousTheme.toggleOn)
                    .onChange(of: includePaper) { _, _ in Task { await renderAll() } }
                Text("相纸")
                    .font(.caption)
                    .foregroundStyle(LuminousTheme.muted)
            }

            ZStack {
                if let detailImage {
                    Image(uiImage: detailImage)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoomScale)
                        .frame(maxWidth: .infinity, maxHeight: 360)
                        .clipped()
                        .gesture(
                            MagnificationGesture()
                                .onChanged { val in zoomScale = min(max(val, 1.0), 4.0) }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                zoomScale = zoomScale > 1.2 ? 1.0 : 2.5
                            }
                        }
                } else {
                    ProgressView()
                        .frame(height: 240)
                }
            }
            .frame(maxWidth: .infinity)
            .background(LuminousTheme.paper)
            .overlay(Rectangle().stroke(LuminousTheme.divider, lineWidth: 0.6))

            if isRendering {
                Text("GPU 渲染中…")
                    .font(.caption2)
                    .foregroundStyle(LuminousTheme.muted)
            } else {
                Text("双击或双指缩放查看颗粒与显影边缘细节（当前 \(String(format: "%.1f×", zoomScale))）")
                    .font(.caption2)
                    .foregroundStyle(LuminousTheme.muted)
            }
        }
    }

    private var comparisonGridSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("4-STOCK COMPARISON")
                .font(.caption2.weight(.medium))
                .tracking(1.2)
                .foregroundStyle(LuminousTheme.muted)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(FilmProfileCatalog.allProfiles) { profile in
                    Button {
                        selectedProfileID = profile.id
                        Task { await renderCurrent() }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            if let img = comparisonImages[profile.id] {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 150)
                            } else {
                                Color.gray.opacity(0.1).frame(height: 150)
                            }
                            HStack {
                                Text(profile.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(LuminousTheme.ink)
                                Spacer()
                                Text(profile.eraLabel)
                                    .font(.caption2)
                                    .foregroundStyle(LuminousTheme.muted)
                            }
                        }
                        .padding(8)
                        .overlay(
                            Rectangle().stroke(
                                selectedProfileID == profile.id ? LuminousTheme.forest : LuminousTheme.divider,
                                lineWidth: selectedProfileID == profile.id ? 1.5 : 0.6
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var profileSelectorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PAPER TEMPLATE")
                .font(.caption2.weight(.medium))
                .tracking(1.2)
                .foregroundStyle(LuminousTheme.muted)

            Picker("相纸模板", selection: Binding(
                get: { currentProfile.paperTemplate?.templateKind ?? .classic },
                set: { newKind in
                    var copy = currentProfile
                    copy.paperTemplate = FilmProfileCatalog.paperTemplate(for: newKind)
                    workingProfiles[selectedProfileID] = copy
                    Task { await renderCurrent() }
                }
            )) {
                ForEach(PaperTemplateKind.allCases, id: \.self) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var stageTogglesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PIPELINE STAGES")
                .font(.caption2.weight(.medium))
                .tracking(1.2)
                .foregroundStyle(LuminousTheme.muted)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                stageToggle("镜头柔焦", isOn: $renderOptions.enableLensSoftness)
                stageToggle("高光扩散", isOn: $renderOptions.enableBloom)
                stageToggle("色彩与色温", isOn: $renderOptions.enableColorResponse)
                stageToggle("色调曲线", isOn: $renderOptions.enableToneCurve)
                stageToggle("胶片颗粒", isOn: $renderOptions.enableGrain)
                stageToggle("显影纹理", isOn: $renderOptions.enableDevelopmentVariation)
                stageToggle("光学暗角", isOn: $renderOptions.enableVignette)
            }
        }
    }

    private func stageToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(.caption)
            .tint(LuminousTheme.toggleOn)
            .onChange(of: isOn.wrappedValue) { _, _ in
                Task { await renderCurrent() }
            }
    }

    private var parameterSlidersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PARAMETERS")
                .font(.caption2.weight(.medium))
                .tracking(1.2)
                .foregroundStyle(LuminousTheme.muted)

            sliderRow("饱和度", value: binding(\.saturation), range: 0.4...1.3)
            sliderRow("反差", value: binding(\.contrast), range: 0.7...1.3)
            sliderRow("暖色偏移 (K)", value: binding(\.warmthOffsetKelvin), range: -400...900)
            sliderRow("柔焦半径", value: binding(\.softnessRadius), range: 0...1.5)
            sliderRow("颗粒强度", value: binding(\.grainAmount), range: 0...0.08)
            sliderRow("显影不均匀", value: binding(\.developmentVariation), range: 0...0.20)
            sliderRow("边缘不规则", value: binding(\.edgeIrregularity), range: 0...0.20)
            sliderRow("暗角", value: binding(\.vignetteAmount), range: 0...0.40)
            sliderRow("高光 Bloom", value: binding(\.bloomAmount), range: 0...0.30)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<FilmProfile, Double>) -> Binding<Double> {
        Binding(
            get: { currentProfile[keyPath: keyPath] },
            set: { newValue in
                var copy = currentProfile
                copy[keyPath: keyPath] = newValue
                workingProfiles[selectedProfileID] = copy
                Task { await renderCurrent() }
            }
        )
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption).foregroundStyle(LuminousTheme.ink)
                Spacer()
                Text(String(format: "%.3f", value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(LuminousTheme.muted)
            }
            Slider(value: value, in: range)
                .tint(LuminousTheme.forest)
        }
    }

    private func renderAll() async {
        isRendering = true
        defer { isRendering = false }
        let data = sourceImageData
        let opts = renderOptions
        let paper = includePaper
        let curSeed = seed
        let sEnabled = seasonalEnabled
        let sTemp = debugTemperatureCelsius
        let sDefects = debugIncludeDefects
        let sForced = debugForcedDefect == .none ? nil : debugForcedDefect
        let profiles = FilmProfileCatalog.allProfiles.map { workingProfiles[$0.id] ?? $0 }

        var results: [String: UIImage] = [:]
        for p in profiles {
            let seasonalParams: ResolvedSeasonalRenderParameters? = sEnabled ? TemperatureDevelopmentEngine.resolve(
                filmStockID: p.id,
                mode: .seasonal,
                temperatureCelsius: sTemp,
                temperatureSource: .simulated,
                capturedAt: Date(),
                timezoneIdentifier: TimeZone.current.identifier,
                developmentSeed: Int64(bitPattern: curSeed),
                forcedDefectType: sForced,
                includeDefects: sDefects
            ).resolvedRenderParameters : nil

            let rendered = try? await Task.detached(priority: .userInitiated) {
                let jpeg = try FilmEngine.shared.render(
                    data: data,
                    profile: p,
                    seed: curSeed,
                    options: opts,
                    quality: .preview(maxDimension: 640, includePaper: paper),
                    seasonalParams: seasonalParams
                )
                return UIImage(data: jpeg)
            }.value
            if let rendered {
                results[p.id] = rendered
            }
        }
        comparisonImages = results
        await renderCurrent()
    }

    private func renderCurrent() async {
        isRendering = true
        defer { isRendering = false }
        let data = sourceImageData
        let profile = currentProfile
        let opts = renderOptions
        let paper = includePaper
        let curSeed = seed
        let seasonalParams: ResolvedSeasonalRenderParameters? = seasonalEnabled ? TemperatureDevelopmentEngine.resolve(
            filmStockID: profile.id,
            mode: .seasonal,
            temperatureCelsius: debugTemperatureCelsius,
            temperatureSource: .simulated,
            capturedAt: Date(),
            timezoneIdentifier: TimeZone.current.identifier,
            developmentSeed: Int64(bitPattern: curSeed),
            forcedDefectType: debugForcedDefect == .none ? nil : debugForcedDefect,
            includeDefects: debugIncludeDefects
        ).resolvedRenderParameters : nil
        let img = try? await Task.detached(priority: .userInitiated) {
            let jpeg = try FilmEngine.shared.render(
                data: data,
                profile: profile,
                seed: curSeed,
                options: opts,
                quality: .preview(maxDimension: 960, includePaper: paper),
                seasonalParams: seasonalParams
            )
            return UIImage(data: jpeg)
        }.value
        if let img {
            detailImage = img
            comparisonImages[profile.id] = img
        }
    }

    private var seasonalLabSection: some View {
        let presets: [Double] = [-15, -5, 0, 5, 10, 15, 18, 22, 25, 28, 32, 35, 40, 45]
        return VStack(alignment: .leading, spacing: 10) {
            Toggle("启用季节显影预览", isOn: $seasonalEnabled)
                .onChange(of: seasonalEnabled) { _, _ in Task { await renderAll() } }

            if seasonalEnabled {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { temp in
                            let selected = Int(debugTemperatureCelsius.rounded()) == Int(temp)
                            Button("\(Int(temp))°C") {
                                debugTemperatureCelsius = temp
                                Task { await renderAll() }
                            }
                            .font(.caption.monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? LuminousTheme.forest : LuminousTheme.surface)
                            .foregroundStyle(selected ? LuminousTheme.onPrimary : LuminousTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }

                Toggle("启用化学缺陷", isOn: $debugIncludeDefects)
                    .onChange(of: debugIncludeDefects) { _, _ in Task { await renderAll() } }

                Picker("指定缺陷", selection: $debugForcedDefect) {
                    ForEach(ChemicalDefectType.allCases, id: \.self) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .onChange(of: debugForcedDefect) { _, _ in Task { await renderAll() } }
            }
        }
        .padding(12)
        .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 10))
    }

    static func makeSamplePhotoData() -> Data {
        let size = CGSize(width: 1200, height: 960)
        return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.95) { ctx in
            let cg = ctx.cgContext
            // Sky gradient
            let skyColors = [UIColor(red: 0.24, green: 0.48, blue: 0.78, alpha: 1).cgColor,
                             UIColor(red: 0.78, green: 0.86, blue: 0.94, alpha: 1).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: skyColors, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 480), options: [])
            }
            // Architecture + foliage ground
            UIColor(red: 0.20, green: 0.34, blue: 0.22, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 480, width: 1200, height: 480))
            // Architectural warm stone
            UIColor(red: 0.72, green: 0.67, blue: 0.60, alpha: 1).setFill()
            cg.fill(CGRect(x: 80, y: 240, width: 320, height: 520))
            // Deep shadow doorway
            UIColor(red: 0.08, green: 0.09, blue: 0.10, alpha: 1).setFill()
            cg.fill(CGRect(x: 170, y: 420, width: 140, height: 340))
            // Skin-tone portrait proxy
            UIColor(red: 0.85, green: 0.66, blue: 0.54, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 560, y: 260, width: 220, height: 220))
            // Specular highlight cloud
            UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 840, y: 90, width: 240, height: 110))
        }
    }
}
#endif
