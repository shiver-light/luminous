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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @State private var showingConfirmation = false
    @State private var showingThemeDetail = false
    @State private var focusReticlePoint: CGPoint?
    @State private var focusHideTask: Task<Void, Never>?
    @State private var zoomAutoCollapseTask: Task<Void, Never>?
    @State private var shutterPressed = false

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
        .task {
            await viewModel?.prepare()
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

    private var themeEyebrow: String {
        if mode == .freestyle || theme == nil {
            return "FREESTYLE / 今日灵光"
        }
        return "\(theme?.themeType.rawValue.uppercased() ?? "POETRY") / 今日灵光"
    }

    private var themeTitle: String {
        if mode == .freestyle {
            return "今日，无题。"
        }
        return theme?.title ?? "等待灵光"
    }

    @ViewBuilder private var themeVisualBadge: some View {
        if let theme, mode != .freestyle {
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
                .aspectRatio(viewModel.controls.filmPreset.filmProfile?.paperTemplate?.imageAspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if let data = viewModel?.imageData, let image = UIImage(data: data) {
                InstantRevealPhotoView(
                    image: image,
                    developStartAt: instantDevelopAnimation && !reduceMotion ? viewModel?.instantDevelopStartAt : nil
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
                value: viewModel.controls.filmPreset.title,
                highlighted: viewModel.controls.activePanel == .film || viewModel.controls.filmPreset != .original
            ) {
                viewModel.togglePanel(.film)
            }
            .frame(maxWidth: .infinity)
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
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(CameraFilmPreset.allCases) { preset in
                        let selected = viewModel.controls.filmPreset == preset
                        Button {
                            selectionFeedback.selectionChanged()
                            viewModel.setFilmPreset(preset)
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(filmSwatchColor(preset))
                                    .frame(width: 48, height: 48)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(
                                                selected ? LuminousCameraTheme.accent : LuminousCameraTheme.divider,
                                                lineWidth: selected ? 1.5 : 0.8
                                            )
                                    }
                                Text(preset.title)
                                    .font(.system(size: 11))
                                    .foregroundStyle(selected ? LuminousCameraTheme.accent : LuminousCameraTheme.secondaryText)
                            }
                            .frame(minWidth: 52, minHeight: 68)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("胶片滤镜：\(preset.title)")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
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

    private func filmSwatchColor(_ preset: CameraFilmPreset) -> Color {
        switch preset {
        case .original: Color(red: 46 / 255, green: 49 / 255, blue: 46 / 255)
        case .classic600: Color(red: 246 / 255, green: 243 / 255, blue: 235 / 255)
        case .warmFilm: Color(red: 140 / 255, green: 108 / 255, blue: 74 / 255)
        case .coolFilm: Color(red: 76 / 255, green: 98 / 255, blue: 116 / 255)
        case .monochrome: Color(red: 72 / 255, green: 72 / 255, blue: 72 / 255)
        case .muted: Color(red: 104 / 255, green: 108 / 255, blue: 100 / 255)
        case .vintage: Color(red: 118 / 255, green: 98 / 255, blue: 76 / 255)
        case .highContrast: Color(red: 28 / 255, green: 28 / 255, blue: 28 / 255)
        }
    }
}

private struct InstantRevealPhotoView: View {
    let image: UIImage
    let developStartAt: Date?
    @State private var skipped = false

    var body: some View {
        if let developStartAt, !skipped {
            TimelineView(.animation(minimumInterval: 0.25)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(developStartAt))
                let progress = min(1.0, elapsed / 60.0)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .opacity(0.15 + 0.85 * progress)
                    .saturation(0.2 + 0.8 * progress)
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
        } else {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        }
    }
}
