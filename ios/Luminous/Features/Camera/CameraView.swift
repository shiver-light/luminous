import AVFoundation
import SwiftUI
import UIKit

@MainActor
struct CameraView: View {
    var viewModel: CameraViewModel?
    var theme: PhotoPrompt?
    var mode: InspirationMode = .serendipity
    var onReturn: () -> Void = {}

    @AppStorage("shutterWarning") private var shutterWarning = true
    @AppStorage("instantDevelopAnimation") private var instantDevelopAnimation = true
    @StateObject private var togetherCoordinator = TogetherCoordinator.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var showingConfirmation = false
    @State private var showingThemeDetail = false
    @State private var focusReticlePoint: CGPoint?
    @State private var focusHideTask: Task<Void, Never>?
    @State private var zoomAutoCollapseTask: Task<Void, Never>?
    @State private var shutterPressed = false
    @State private var showingFormatSheet = false
    @State private var showingFinalizeConfirm = false

    private let shutterFeedback = UIImpactFeedbackGenerator(style: .medium)
    private let selectionFeedback = UISelectionFeedbackGenerator()

    var body: some View {
        VStack(spacing: 10) {
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 4)

            viewfinderSection
                .padding(.horizontal, 12)

            if let viewModel, viewModel.isReady {
                if viewModel.controls.activePanel == nil {
                    zoomPresetBar(viewModel: viewModel)
                }

                parameterEntryBar(viewModel: viewModel)
                    .padding(.horizontal, 16)

                if let activePanel = viewModel.controls.activePanel {
                    expandedPanelView(panel: activePanel, viewModel: viewModel)
                        .transition(.opacity)
                }
            } else {
                statusMessageBar
                    .padding(.horizontal, 16)
            }

            Rectangle()
                .fill(LuminousCameraTheme.divider)
                .frame(height: 0.8)

            shutterBottomBar
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: viewModel?.controls.activePanel)
        .background(LuminousCameraTheme.background.ignoresSafeArea())
        .foregroundStyle(LuminousCameraTheme.primaryText)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("今天只有一次快门，按下后无法重拍。", isPresented: $showingConfirmation) {
            Button("按下快门") { viewModel?.triggerShutter() }
            Button("继续构图", role: .cancel) {}
        }
        .sheet(isPresented: $showingThemeDetail) {
            themeDetailSheet
        }
        .sheet(isPresented: $showingFormatSheet) {
            if let viewModel {
                let together = TogetherCoordinator.shared
                CaptureFormatSheet(
                    selectedFormat: viewModel.captureFormat,
                    isFormatLocked: viewModel.isFormatLocked || (together.isPaired && together.isCaptureFormatLocked),
                    hasUnfinishedWork: viewModel.activeAcrossTimeWork != nil && viewModel.activeAcrossTimeWork?.secondCapture == nil,
                    onSelect: {
                        viewModel.selectCaptureFormat($0)
                    },
                    onFinalizeUnfinished: { showingFinalizeConfirm = true },
                    isPaired: together.isPaired,
                    isTogetherScope: together.isPaired,
                    selectedTogetherMode: together.effectiveCaptureFormat,
                    selectedTogetherSchedule: .sameDay,
                    onSelectTogetherScope: { _ in },
                    onSelectTogetherMode: { mode in
                        together.selectCaptureMode(mode)
                    },
                    onSelectTogetherSchedule: { _ in }
                )
                .onChange(of: together.isCaptureFormatLocked) { _, locked in
                    if locked { showingFormatSheet = false }
                }
            }
        }
        .alert("保留这一张？", isPresented: $showingFinalizeConfirm) {
            Button("保留这一张", role: .destructive) {
                Task { await viewModel?.finalizeUnfinishedAsSingle() }
            }
            Button("继续等待", role: .cancel) {}
        } message: {
            Text("第一张照片将作为独立作品保存。")
        }
        .task {
            await viewModel?.prepare()
        }
        .onChange(of: viewModel?.captureCompleted ?? false) { _, completed in
            if completed {
                onReturn()
            }
        }
        .onDisappear {
            viewModel?.handleDisappearOrBackground()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                viewModel?.handleDisappearOrBackground()
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                if theme != nil { showingThemeDetail = true }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(themeEyebrow)
                        .font(.system(size: 10.5, weight: .medium))
                        .tracking(1.1)
                        .foregroundStyle(LuminousCameraTheme.secondaryText)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        themeVisualBadge
                        Text(themeTitle)
                            .font(.system(size: 22, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousCameraTheme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("今日主题：\(themeTitle)")
            .accessibilityHint(theme != nil ? "轻点查看完整主题说明" : "")

            Spacer(minLength: 8)

            if let viewModel, viewModel.isReady {
                HStack(spacing: 2) {
                    if viewModel.captureFormat == .doubleExposure,
                       viewModel.activeAcrossTimeWork?.state == .readyForSecond,
                       viewModel.firstFrameReferenceImage != nil {
                        Button {
                            selectionFeedback.selectionChanged()
                            viewModel.toggleDoubleExposurePreviewMode()
                        } label: {
                            HStack(spacing: 4) {
                                CaptureFormatIcon(
                                    format: .doubleExposure,
                                    size: 16,
                                    color: viewModel.doubleExposurePreviewMode == .clear
                                        ? LuminousCameraTheme.primaryText.opacity(0.65)
                                        : LuminousCameraTheme.accent
                                )
                                Text(viewModel.doubleExposurePreviewMode.label)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .tracking(0.6)
                                    .foregroundStyle(LuminousCameraTheme.primaryText.opacity(0.85))
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切换双重曝光参考模式，当前为\(viewModel.doubleExposurePreviewMode.label)")
                    }
                    topIconButton(
                        systemName: viewModel.controls.flashMode.symbol,
                        highlighted: viewModel.controls.flashMode == .on,
                        label: "闪光灯，当前\(viewModel.controls.flashMode.title)"
                    ) {
                        selectionFeedback.selectionChanged()
                        viewModel.cycleFlash()
                    }

                    topIconButton(
                        systemName: "grid",
                        highlighted: viewModel.controls.gridEnabled,
                        label: viewModel.controls.gridEnabled ? "关闭九宫格" : "开启九宫格"
                    ) {
                        selectionFeedback.selectionChanged()
                        viewModel.toggleGrid()
                    }

                    topIconButton(
                        systemName: "slider.horizontal.3",
                        highlighted: viewModel.controls.activePanel == .advanced,
                        label: "高级摄影控制"
                    ) {
                        selectionFeedback.selectionChanged()
                        viewModel.togglePanel(.advanced)
                    }
                }
            }
        }
    }

    private func topIconButton(systemName: String, highlighted: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(highlighted ? LuminousCameraTheme.accent : LuminousCameraTheme.primaryText.opacity(0.82))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var resolvedPresentation: CapturePromptPresentation {
        CapturePromptResolver.resolve(
            togetherSession: togetherCoordinator.togetherSession,
            isPaired: togetherCoordinator.isPaired,
            isTogetherScope: togetherCoordinator.isTogetherScope,
            myUserId: togetherCoordinator.cachedUserId,
            personalMode: mode,
            personalPrompt: theme,
            acrossTimeWork: viewModel?.activeAcrossTimeWork,
            dayKey: togetherCoordinator.togetherSession?.sessionDate ?? ""
        )
    }

    private var themeEyebrow: String {
        resolvedPresentation.cameraEyebrow
    }

    private var themeTitle: String {
        resolvedPresentation.cameraTitle
    }

    @ViewBuilder private var themeVisualBadge: some View {
        let pres = resolvedPresentation
        if pres.scope == "together", pres.isColorPair,
           let hex = pres.myColorHex, let color = Color.themeHex(hex) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
        } else if pres.scope == "personal", let theme, mode != .freestyle {
            let colors = (theme.visual?.colors ?? []).compactMap(Color.themeHex)
            switch theme.themeType {
            case .color:
                if let first = colors.first {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(first)
                        .frame(width: 14, height: 14)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5))
                }
            case .colorPair:
                if colors.count >= 2 {
                    HStack(spacing: 0) {
                        colors[0]
                        colors[1]
                    }
                    .frame(width: 18, height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white.opacity(0.3), lineWidth: 0.5))
                }
            case .geometry:
                Image(systemName: "square.on.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(LuminousCameraTheme.accent)
            case .emotion:
                Circle()
                    .fill(LuminousCameraTheme.accent.opacity(0.6))
                    .frame(width: 10, height: 10)
            default:
                EmptyView()
            }
        }
    }

    // MARK: - Viewfinder

    private var viewfinderSection: some View {
        Group {
            if let viewModel, viewModel.isReady {
                ZStack {
                    CameraPreview(
                        camera: viewModel.camera,
                        zoomFactor: viewModel.zoomFactor,
                        onZoomChanged: { viewModel.setZoom($0) },
                        onTapFocus: { layerPoint, devicePoint in
                            viewModel.focus(at: devicePoint, lock: false)
                            showFocusReticle(at: layerPoint, persistent: false)
                        },
                        onLongPressLock: { layerPoint, devicePoint in
                            selectionFeedback.selectionChanged()
                            viewModel.focus(at: devicePoint, lock: true)
                            showFocusReticle(at: layerPoint, persistent: true)
                        }
                    )
                    LuminousCameraTheme.background
                        .opacity(viewModel.isSwitchingCamera ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: viewModel.isSwitchingCamera)

                    if viewModel.captureFormat == .doubleExposure,
                       viewModel.activeAcrossTimeWork?.state == .readyForSecond,
                       viewModel.doubleExposurePreviewMode != .clear,
                       let refImage = viewModel.firstFrameReferenceImage {
                        Image(uiImage: refImage)
                            .resizable()
                            .scaledToFill()
                            .opacity(viewModel.doubleExposurePreviewMode == .live ? 0.62 : 0.30)
                            .blendMode(viewModel.doubleExposurePreviewMode == .live ? .screen : .normal)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }

                    CameraOverlayView(
                        gridEnabled: viewModel.controls.gridEnabled,
                        levelEnabled: viewModel.controls.levelEnabled,
                        levelAngleDegrees: viewModel.motionLevel.angleDegrees,
                        isLevel: viewModel.motionLevel.isLevel,
                        focusPoint: focusReticlePoint,
                        aeAfLocked: viewModel.controls.aeAfLocked,
                        countdownRemaining: viewModel.countdownRemaining,
                        onUnlockAEAF: {
                            viewModel.unlockAEAF()
                            focusReticlePoint = nil
                        },
                        onCancelCountdown: {
                            viewModel.cancelCountdown()
                        }
                    )
                }
                .aspectRatio(
                    viewModel.captureFormat == .halfFrame
                        ? 0.75
                        : viewModel.controls.filmPreset.filmProfile?.paperTemplate?.imageAspectRatio,
                    contentMode: .fit
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(LuminousCameraTheme.divider.opacity(0.65), lineWidth: 0.8)
                }
            } else if let data = viewModel?.imageData, let image = UIImage(data: data) {
                InstantRevealPhotoView(
                    image: image,
                    profile: viewModel?.controls.filmPreset.filmProfile,
                    developStartAt: instantDevelopAnimation && !reduceMotion ? viewModel?.instantDevelopStartAt : nil,
                    temperatureCelsius: {
                        let mode = SeasonalDevelopmentMode.from(raw: UserDefaults.standard.string(forKey: "seasonalDevelopmentMode"))
                        return TemperatureProvider.shared.resolveTemperature(mode: mode).celsius
                    }()
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("今日拍下的照片")
            } else if viewModel?.todayState == .pendingReveal {
                ContentUnavailableView(
                    "灵光正在显影",
                    systemImage: "film",
                    description: Text(viewModel?.status ?? "今日快门已使用。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel?.todayState != nil {
                ContentUnavailableView(
                    "今日快门已使用",
                    systemImage: "camera.viewfinder",
                    description: Text(viewModel?.status ?? "今日快门已使用。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    ContentUnavailableView(
                        "相机准备中",
                        systemImage: "camera.viewfinder",
                        description: Text(viewModel?.status ?? "照片存储不可用。")
                    )
                    if viewModel?.permissionDenied == true {
                        Button("打开系统设置") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(LuminousCameraTheme.accent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Zoom Preset Selector

    private func zoomPresetBar(viewModel: CameraViewModel) -> some View {
        let presets = viewModel.capabilities.zoomPresets
        return HStack(spacing: 18) {
            ForEach(presets, id: \.displayFactor) { preset in
                let isSelected = isPresetSelected(preset, current: viewModel.zoomFactor, presets: presets)
                Button {
                    selectionFeedback.selectionChanged()
                    viewModel.setZoom(preset.displayFactor)
                } label: {
                    Text(isSelected ? preset.selectedLabel : preset.unselectedLabel)
                        .font(.system(size: 13, weight: isSelected ? .medium : .regular).monospacedDigit())
                        .foregroundStyle(isSelected ? LuminousCameraTheme.primaryText : LuminousCameraTheme.unselected)
                        .frame(width: 34, height: 34)
                        .background {
                            if isSelected {
                                Circle()
                                    .strokeBorder(LuminousCameraTheme.primaryText.opacity(0.45), lineWidth: 0.9)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("变焦 \(preset.selectedLabel)")
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("zoomValue")
        .accessibilityValue(String(format: "%.1f 倍", Double(viewModel.zoomFactor)))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.28)
                .onEnded { _ in
                    selectionFeedback.selectionChanged()
                    viewModel.togglePanel(.zoom)
                }
        )
    }

    private func isPresetSelected(_ preset: CameraZoomPreset, current: CGFloat, presets: [CameraZoomPreset]) -> Bool {
        guard let closest = presets.min(by: { abs($0.displayFactor - current) < abs($1.displayFactor - current) }) else {
            return false
        }
        return closest.displayFactor == preset.displayFactor
    }

    // MARK: - Parameter Entry Bar (ZOOM / EV / FILM)

    private func parameterEntryBar(viewModel: CameraViewModel) -> some View {
        HStack(spacing: 0) {
            parameterEntryButton(
                title: "ZOOM",
                value: nil,
                highlighted: viewModel.controls.activePanel == .zoom
            ) {
                viewModel.togglePanel(.zoom)
            }
            .frame(maxWidth: .infinity)
            .disabled(viewModel.capabilities.maxDisplayZoom <= viewModel.capabilities.minDisplayZoom)

            parameterEntryButton(
                title: "EV",
                value: viewModel.controls.isAutoExposure
                    ? formattedEV(viewModel.controls.evBias)
                    : "MANUAL",
                highlighted: viewModel.controls.activePanel == .ev || abs(viewModel.controls.evBias) >= 0.05
            ) {
                viewModel.togglePanel(.ev)
            }
            .frame(maxWidth: .infinity)

            parameterEntryButton(
                title: "FILM",
                value: viewModel.controls.filmPreset.stockBadgeText,
                highlighted: viewModel.controls.activePanel == .film || viewModel.controls.filmPreset != .original
            ) {
                viewModel.togglePanel(.film)
            }
            .frame(maxWidth: .infinity)

            Button {
                selectionFeedback.selectionChanged()
                showingFormatSheet = true
            } label: {
                VStack(spacing: 3) {
                    Text("FORMAT")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(1.0)
                        .foregroundStyle(
                            viewModel.captureFormat.isAcrossTime
                                ? LuminousCameraTheme.accent
                                : LuminousCameraTheme.primaryText.opacity(0.85)
                        )
                    Text(viewModel.captureFormat.chineseName)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(LuminousCameraTheme.secondaryText)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("拍摄方式：\(viewModel.captureFormat.chineseName)")
        }
    }

    private func parameterEntryButton(title: String, value: String?, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button {
            selectionFeedback.selectionChanged()
            action()
        } label: {
            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.1)
                    .foregroundStyle(highlighted ? LuminousCameraTheme.accent : LuminousCameraTheme.secondaryText)
                if let value {
                    Text(value)
                        .font(.system(size: 14, weight: .regular).monospacedDigit())
                        .foregroundStyle(highlighted ? LuminousCameraTheme.accent : LuminousCameraTheme.primaryText)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Expanded Panels (One at a Time)

    @ViewBuilder private func expandedPanelView(panel: CameraParameterPanel, viewModel: CameraViewModel) -> some View {
        switch panel {
        case .zoom:
            CameraParameterDial(
                title: "ZOOM",
                formattedValue: String(format: "%.1f×", Double(viewModel.zoomFactor)),
                value: Double(viewModel.zoomFactor),
                range: Double(viewModel.capabilities.minDisplayZoom)...Double(max(viewModel.capabilities.maxDisplayZoom, viewModel.capabilities.minDisplayZoom + 0.1)),
                isNonLinear: true,
                tickLabels: zoomTickLabels(for: viewModel.capabilities),
                resetTitle: "DONE",
                onChange: { newValue in
                    zoomAutoCollapseTask?.cancel()
                    viewModel.setZoom(CGFloat(newValue))
                },
                onReset: {
                    viewModel.togglePanel(.zoom)
                },
                onEditingEnded: {
                    scheduleZoomAutoCollapse(viewModel: viewModel)
                }
            )

        case .ev:
            CameraParameterDial(
                title: "EXPOSURE",
                formattedValue: formattedEV(viewModel.controls.evBias),
                value: Double(viewModel.controls.evBias),
                range: Double(viewModel.capabilities.minEV)...Double(viewModel.capabilities.maxEV),
                step: 0.1,
                tickLabels: [
                    String(format: "%+.0f", viewModel.capabilities.minEV),
                    "0",
                    String(format: "%+.0f", viewModel.capabilities.maxEV)
                ],
                resetTitle: "RESET",
                isResetHighlighted: abs(viewModel.controls.evBias) < 0.05,
                onChange: { newValue in
                    viewModel.setExposureBias(Float(newValue))
                },
                onReset: {
                    viewModel.setExposureBias(0)
                }
            )

        case .film:
            FilmStockSelectorPanel(
                selectedPreset: viewModel.controls.filmPreset,
                onSelect: { preset in
                    selectionFeedback.selectionChanged()
                    viewModel.setFilmPreset(preset)
                }
            )
            .background(LuminousCameraTheme.background)

        case .advanced:
            VStack(spacing: 8) {
                advancedToolSelector(viewModel: viewModel)
                advancedToolBody(viewModel: viewModel)
            }
            .background(LuminousCameraTheme.background)
        }
    }

    private func advancedToolSelector(viewModel: CameraViewModel) -> some View {
        let tools = viewModel.capabilities.supportedAdvancedTools
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(tools) { tool in
                    let active = viewModel.controls.activeAdvancedTool == tool
                    Button {
                        selectionFeedback.selectionChanged()
                        viewModel.selectAdvancedTool(tool)
                    } label: {
                        Text(tool.englishLabel)
                            .font(.system(size: 11, weight: active ? .semibold : .regular))
                            .tracking(1.1)
                            .foregroundStyle(active ? LuminousCameraTheme.accent : LuminousCameraTheme.secondaryText)
                            .frame(minWidth: 44, minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder private func advancedToolBody(viewModel: CameraViewModel) -> some View {
        switch viewModel.controls.activeAdvancedTool {
        case .whiteBalance:
            CameraParameterDial(
                title: "WHITE BALANCE",
                formattedValue: viewModel.controls.isAutoWhiteBalance
                    ? "AUTO"
                    : "\(Int(viewModel.controls.whiteBalanceKelvin.rounded())) K",
                value: Double(viewModel.controls.whiteBalanceKelvin),
                range: 2500...8000,
                step: 100,
                tickLabels: ["2500", "4000", "5500", "7000", "8000"],
                resetTitle: "AUTO",
                isResetHighlighted: viewModel.controls.isAutoWhiteBalance,
                onChange: { viewModel.setWhiteBalance(kelvin: Float($0)) },
                onReset: { viewModel.setWhiteBalance(kelvin: nil) }
            )

        case .iso:
            CameraParameterDial(
                title: "ISO",
                formattedValue: viewModel.controls.isAutoExposure
                    ? "AUTO"
                    : "\(Int(viewModel.controls.iso.rounded()))",
                value: Double(viewModel.controls.iso),
                range: Double(viewModel.capabilities.minISO)...Double(viewModel.capabilities.maxISO),
                isNonLinear: true,
                tickLabels: [
                    "\(Int(viewModel.capabilities.minISO))",
                    "\(Int((viewModel.capabilities.minISO * viewModel.capabilities.maxISO).squareRoot()))",
                    "\(Int(viewModel.capabilities.maxISO))"
                ],
                resetTitle: "AUTO",
                isResetHighlighted: viewModel.controls.isAutoExposure,
                onChange: { viewModel.setManualExposure(iso: Float($0), durationSeconds: nil) },
                onReset: { viewModel.setManualExposure(iso: nil, durationSeconds: nil) }
            )

        case .shutterSpeed:
            CameraParameterDial(
                title: "SHUTTER SPEED",
                formattedValue: viewModel.controls.isAutoExposure
                    ? "AUTO"
                    : formattedShutterSpeed(viewModel.controls.exposureDurationSeconds),
                value: viewModel.controls.exposureDurationSeconds,
                range: viewModel.capabilities.minExposureSeconds...viewModel.capabilities.maxExposureSeconds,
                isNonLinear: true,
                tickLabels: [
                    formattedShutterSpeed(viewModel.capabilities.minExposureSeconds),
                    formattedShutterSpeed((viewModel.capabilities.minExposureSeconds * viewModel.capabilities.maxExposureSeconds).squareRoot()),
                    formattedShutterSpeed(viewModel.capabilities.maxExposureSeconds)
                ],
                resetTitle: "AUTO",
                isResetHighlighted: viewModel.controls.isAutoExposure,
                onChange: { viewModel.setManualExposure(iso: nil, durationSeconds: $0) },
                onReset: { viewModel.setManualExposure(iso: nil, durationSeconds: nil) }
            )

        case .manualFocus:
            CameraParameterDial(
                title: "MANUAL FOCUS",
                formattedValue: viewModel.controls.isAutoFocus
                    ? "AUTO"
                    : String(format: "%.2f", viewModel.controls.lensPosition),
                value: Double(viewModel.controls.lensPosition),
                range: 0.0...1.0,
                step: 0.02,
                tickLabels: ["NEAR", "FAR"],
                resetTitle: "AUTO",
                isResetHighlighted: viewModel.controls.isAutoFocus,
                onChange: { viewModel.setManualFocus(lensPosition: Float($0)) },
                onReset: { viewModel.setManualFocus(lensPosition: nil) }
            )

        case .level:
            HStack {
                Text("取景水平仪")
                    .font(.subheadline)
                    .foregroundStyle(LuminousCameraTheme.primaryText)
                Spacer()
                Button(viewModel.controls.levelEnabled ? "已开启" : "已关闭") {
                    selectionFeedback.selectionChanged()
                    viewModel.toggleLevel()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(viewModel.controls.levelEnabled ? LuminousCameraTheme.accent : LuminousCameraTheme.secondaryText)
                .frame(minWidth: 64, minHeight: 44)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

        case .timer:
            HStack(spacing: 16) {
                Text("自拍定时")
                    .font(.subheadline)
                    .foregroundStyle(LuminousCameraTheme.secondaryText)
                Spacer()
                ForEach(CameraTimerOption.allCases, id: \.self) { option in
                    let selected = viewModel.controls.timerOption == option
                    Button(option.title) {
                        selectionFeedback.selectionChanged()
                        viewModel.setTimer(option)
                    }
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(selected ? LuminousCameraTheme.accent : LuminousCameraTheme.primaryText)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(option.accessibilityName)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Bottom Shutter Area

    private var shutterBottomBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center) {
                Button(action: onReturn) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .medium))
                        Text("返回")
                            .font(.subheadline)
                    }
                    .foregroundStyle(LuminousCameraTheme.primaryText)
                    .frame(minWidth: 64, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回")

                if let viewModel,
                   viewModel.captureFormat == .halfFrame,
                   viewModel.activeAcrossTimeWork?.state == .readyForSecond,
                   let refImage = viewModel.firstFrameReferenceImage {
                    Button {
                        viewModel.showFirstFrameExpanded.toggle()
                    } label: {
                        Image(uiImage: refImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .strokeBorder(LuminousCameraTheme.divider, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 10)
                    .accessibilityLabel("查看第一张半格参考照片")
                    .sheet(isPresented: Binding(
                        get: { viewModel.showFirstFrameExpanded },
                        set: { viewModel.showFirstFrameExpanded = $0 }
                    )) {
                        ZStack {
                            Color.black.ignoresSafeArea()
                            Image(uiImage: refImage)
                                .resizable()
                                .scaledToFit()
                                .padding(20)
                        }
                        .onTapGesture { viewModel.showFirstFrameExpanded = false }
                    }
                }

                Spacer()

                Button {
                    shutterFeedback.impactOccurred()
                    if viewModel?.countdownRemaining != nil {
                        viewModel?.cancelCountdown()
                    } else if shutterWarning {
                        showingConfirmation = true
                    } else {
                        viewModel?.triggerShutter()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .strokeBorder(LuminousCameraTheme.shutter, lineWidth: 1.8)
                            .frame(width: 76, height: 76)
                        Circle()
                            .fill(LuminousCameraTheme.shutter)
                            .frame(width: 62, height: 62)
                            .scaleEffect(shutterPressed ? 0.92 : 1.0)
                    }
                    .frame(minWidth: 84, minHeight: 84)
                    .opacity((viewModel?.isReady == true && viewModel?.isCapturing == false && viewModel?.isSwitchingCamera == false) ? 1.0 : 0.35)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in shutterPressed = true }
                        .onEnded { _ in shutterPressed = false }
                )
                .disabled(viewModel?.isReady != true || viewModel?.isCapturing == true || viewModel?.isSwitchingCamera == true)
                .accessibilityLabel("按下今日唯一快门")
                .accessibilityHint("快门按下后不可重拍")

                Spacer()

                if viewModel?.capabilities.supportsFrontCamera == true {
                    Button {
                        selectionFeedback.selectionChanged()
                        Task { await viewModel?.switchCamera() }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(LuminousCameraTheme.primaryText)
                            .frame(minWidth: 64, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel?.isReady != true || viewModel?.isCapturing == true || viewModel?.isSwitchingCamera == true)
                    .accessibilityLabel("翻转摄像头")
                } else {
                    Color.clear.frame(width: 64, height: 44)
                }
            }

            VStack(spacing: 2) {
                Text(viewModel?.todayState == nil ? "01 / 01 · 今日唯一快门" : "00 / 01 · 今日快门已使用")
                    .font(.system(size: 11).monospacedDigit())
                    .tracking(0.8)
                    .foregroundStyle(LuminousCameraTheme.secondaryText)

                if viewModel?.todayState == nil, let schedule = viewModel?.revealScheduleText {
                    Text(schedule)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(LuminousCameraTheme.secondaryText)
                }
            }
        }
    }

    private var statusMessageBar: some View {
        Text(viewModel?.status ?? "照片存储不可用。")
            .font(.footnote)
            .foregroundStyle(LuminousCameraTheme.secondaryText)
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
    }

    private var themeDetailSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                if let theme {
                    InspirationThemeView(theme: theme, size: .full)
                }
            }
            .padding(LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Helpers

    private func showFocusReticle(at point: CGPoint, persistent: Bool) {
        focusHideTask?.cancel()
        focusReticlePoint = point
        guard !persistent else { return }
        focusHideTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                focusReticlePoint = nil
            }
        }
    }

    private func scheduleZoomAutoCollapse(viewModel: CameraViewModel) {
        zoomAutoCollapseTask?.cancel()
        zoomAutoCollapseTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled, viewModel.controls.activePanel == .zoom {
                viewModel.controls.activePanel = nil
            }
        }
    }

    private func formattedEV(_ ev: Float) -> String {
        if abs(ev) < 0.05 { return "0.0" }
        return String(format: "%+.1f", ev)
    }

    private func formattedShutterSpeed(_ seconds: Double) -> String {
        if seconds >= 0.4 {
            return String(format: "%.1fs", seconds)
        }
        let denominator = max(1, Int((1.0 / seconds).rounded()))
        return "1/\(denominator)"
    }

    private func zoomTickLabels(for caps: CameraCapabilities) -> [String] {
        let minLabel = String(format: "%.1f", Double(caps.minDisplayZoom))
        let mid = ((caps.minDisplayZoom + caps.maxDisplayZoom) / 2.0)
        let midLabel = String(format: "%.1f", Double(mid))
        let maxLabel = String(format: "%.1f", Double(caps.maxDisplayZoom))
        return [minLabel, midLabel, maxLabel]
    }
}

@MainActor
private final class FilmStockPreviewCache {
    static let shared = FilmStockPreviewCache()

    private struct CacheKey: Hashable {
        let preset: CameraFilmPreset
        let version: Int
    }

    private var cache: [CacheKey: UIImage] = [:]

    private let sampleData: Data = {
        let size = CGSize(width: 320, height: 320)
        return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.94) { ctx in
            let cg = ctx.cgContext
            // Natural sky gradient
            let skyColors = [
                UIColor(red: 0.24, green: 0.48, blue: 0.78, alpha: 1).cgColor,
                UIColor(red: 0.78, green: 0.86, blue: 0.94, alpha: 1).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: skyColors, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 165), options: [])
            }
            // Foliage ground
            UIColor(red: 0.19, green: 0.35, blue: 0.21, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 165, width: 320, height: 155))
            // Cool slate-blue architectural block + deep shadow
            UIColor(red: 0.33, green: 0.44, blue: 0.56, alpha: 1).setFill()
            cg.fill(CGRect(x: 24, y: 92, width: 88, height: 168))
            UIColor(red: 0.07, green: 0.08, blue: 0.09, alpha: 1).setFill()
            cg.fill(CGRect(x: 46, y: 148, width: 44, height: 112))
            // Warm terracotta & amber sunlit subject
            UIColor(red: 0.85, green: 0.58, blue: 0.43, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 152, y: 108, width: 104, height: 104))
            // Specular highlight cloud
            UIColor(red: 0.98, green: 0.97, blue: 0.93, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 196, y: 34, width: 96, height: 42))
        }
    }()

    func image(for preset: CameraFilmPreset) -> UIImage? {
        let key = CacheKey(preset: preset, version: preset.filmProfile?.version ?? 1)
        return cache[key]
    }

    func preloadAllIfNeeded() async {
        for preset in CameraFilmPreset.allCases {
            let key = CacheKey(preset: preset, version: preset.filmProfile?.version ?? 1)
            guard cache[key] == nil else { continue }
            let data = sampleData
            let rendered: UIImage? = await Task.detached(priority: .utility) {
                if let profile = preset.filmProfile {
                    if let out = try? FilmEngine.shared.render(
                        data: data,
                        profile: profile,
                        seed: 1981,
                        quality: .preview(maxDimension: 180, includePaper: false)
                    ) {
                        return UIImage(data: out)
                    }
                } else {
                    let processor = ImageProcessingService()
                    let adj = preset.adjustments
                    if adj == ImageAdjustments() {
                        return UIImage(data: data)
                    }
                    if let out = try? await processor.render(original: data, adjustments: adj) {
                        return UIImage(data: out)
                    }
                }
                return nil
            }.value
            if let rendered {
                cache[key] = rendered
            }
        }
    }
}

@MainActor
private struct FilmStockSelectorPanel: View {
    let selectedPreset: CameraFilmPreset
    let onSelect: (CameraFilmPreset) -> Void
    @State private var loadedCount = 0

    private let panelBackground = Color(red: 16 / 255, green: 17 / 255, blue: 16 / 255)
    private let primaryText = Color(red: 248 / 255, green: 247 / 255, blue: 244 / 255)
    private let secondaryText = Color(red: 146 / 255, green: 150 / 255, blue: 143 / 255)
    private let unselectedBorder = Color(red: 48 / 255, green: 51 / 255, blue: 47 / 255)
    private let selectedAccent = Color(red: 209 / 255, green: 183 / 255, blue: 132 / 255)

    private var seasonalHintText: String {
        guard let id = selectedPreset.filmProfile?.id,
              TemperatureResponseProfile.isSupportedPolaroid(id) else {
            return "Polaroid Classics"
        }
        let mode = SeasonalDevelopmentMode.from(raw: UserDefaults.standard.string(forKey: "seasonalDevelopmentMode"))
        if mode == .standard {
            return "STANDARD"
        }
        let reading = TemperatureProvider.shared.resolveTemperature(mode: mode)
        guard let temp = reading.celsius else { return "Polaroid Classics" }
        let stateTag = TemperatureDevelopmentEngine.classifyState(temperatureCelsius: temp).titleEn.uppercased()
        if reading.source == .actual {
            return "\(Int(temp.rounded()))°C · \(stateTag)"
        } else {
            return "SIMULATED · \(stateTag)"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("FILM STOCK")
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(primaryText)
                Spacer()
                Text(seasonalHintText)
                    .font(.system(size: 10.5))
                    .tracking(0.8)
                    .foregroundStyle(secondaryText)
            }
            .padding(.horizontal, 14)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(CameraFilmPreset.allCases) { preset in
                            let selected = selectedPreset == preset
                            Button {
                                onSelect(preset)
                            } label: {
                                VStack(spacing: 6) {
                                    Group {
                                        if let img = FilmStockPreviewCache.shared.image(for: preset) {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Rectangle()
                                                .fill(unselectedBorder.opacity(0.4))
                                        }
                                    }
                                    .frame(width: 64, height: 64)
                                    .clipShape(RoundedRectangle(cornerRadius: 2.5))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 2.5)
                                            .strokeBorder(
                                                selected ? selectedAccent : unselectedBorder,
                                                lineWidth: selected ? 1.0 : 0.8
                                            )
                                    }

                                    VStack(spacing: 4) {
                                        Text(preset.title)
                                            .font(.system(size: 12, weight: selected ? .medium : .regular))
                                            .foregroundStyle(selected ? selectedAccent : primaryText)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
                                            .frame(maxWidth: .infinity)

                                        Circle()
                                            .fill(selected ? selectedAccent : Color.clear)
                                            .frame(width: 3.5, height: 3.5)
                                    }
                                }
                                .frame(width: 74)
                                .contentShape(Rectangle())
                            }
                            .id(preset)
                            .buttonStyle(.plain)
                            .accessibilityLabel("胶片滤镜：\(preset.title)")
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                }
                .onAppear {
                    proxy.scrollTo(selectedPreset, anchor: .center)
                }
            }
            .id(loadedCount)
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(panelBackground)
        .task {
            await FilmStockPreviewCache.shared.preloadAllIfNeeded()
            loadedCount += 1
        }
    }
}

@MainActor
private struct InstantRevealPhotoView: View {
    let image: UIImage
    let profile: FilmProfile?
    let developStartAt: Date?
    var temperatureCelsius: Double? = nil
    @State private var skipped = false
    @State private var peeled = false
    @State private var peelOffset: CGFloat = 0

    private var durationSeconds: Double {
        let base = Double(profile?.paperTemplate?.simulatedDevelopmentSeconds ?? 45)
        guard let temp = temperatureCelsius else { return base }
        let (cold, heat) = TemperatureDevelopmentEngine.computeFactors(temperatureCelsius: temp)
        return max(1.5, base * (1.0 + 0.35 * cold - 0.30 * heat))
    }

    private var veilColor: Color {
        guard let temp = temperatureCelsius else {
            return Color(red: 0.92, green: 0.91, blue: 0.88)
        }
        let (cold, heat) = TemperatureDevelopmentEngine.computeFactors(temperatureCelsius: temp)
        if cold > 0.1 {
            return Color(red: 0.84, green: 0.88, blue: 0.84) // 淡青灰 #D6E1D5
        } else if heat > 0.1 {
            return Color(red: 0.95, green: 0.84, blue: 0.87) // 极淡粉 #F1D5DD
        }
        return Color(red: 0.92, green: 0.91, blue: 0.88)
    }

    private var isPeelApart: Bool {
        profile?.paperTemplate?.templateKind == .peelApart
    }

    var body: some View {
        if let developStartAt, !skipped {
            TimelineView(.animation(minimumInterval: 0.25)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(developStartAt))
                let progress = min(1.0, elapsed / max(durationSeconds, 1))

                if isPeelApart && !peeled {
                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()

                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(red: 0.24, green: 0.24, blue: 0.22))
                            .overlay {
                                VStack(spacing: 10) {
                                    Image(systemName: progress >= 1.0 ? "hand.draw" : "hourglass")
                                        .font(.system(size: 24, weight: .light))
                                        .foregroundStyle(LuminousCameraTheme.accent)
                                    Text(progress >= 1.0 ? "滑动或轻点揭开相纸" : "Type 669 显影中 · \(max(0, Int((durationSeconds - elapsed).rounded())))s")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(LuminousCameraTheme.primaryText)
                                    Button("跳过显影动画") {
                                        skipped = true
                                        peeled = true
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(LuminousCameraTheme.secondaryText)
                                    .padding(.top, 4)
                                }
                            }
                            .offset(x: peelOffset)
                            .opacity(Double(max(0.2, 1.0 - abs(peelOffset) / 260.0)))
                            .gesture(
                                DragGesture(minimumDistance: 12)
                                    .onChanged { val in
                                        peelOffset = min(0, val.translation.width)
                                    }
                                    .onEnded { val in
                                        if val.translation.width < -70 || val.translation.height < -60 {
                                            withAnimation(.easeOut(duration: 0.25)) {
                                                peeled = true
                                            }
                                        } else {
                                            withAnimation(.easeOut(duration: 0.2)) {
                                                peelOffset = 0
                                            }
                                        }
                                    }
                            )
                            .onTapGesture {
                                if progress >= 1.0 {
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        peeled = true
                                    }
                                }
                            }
                    }
                } else {
                    ZStack {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .opacity(0.18 + 0.82 * progress)
                            .saturation(0.25 + 0.75 * progress)
                            .overlay {
                                veilColor
                                    .opacity(max(0, 0.72 * (1.0 - progress)))
                            }
                    }
                    .overlay(alignment: .bottom) {
                        if progress < 1.0 {
                            Button("跳过显影动画") {
                                skipped = true
                            }
                            .font(.caption)
                            .foregroundStyle(LuminousCameraTheme.secondaryText)
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
        } else {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        }
    }
}
