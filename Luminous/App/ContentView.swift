import SwiftUI
import UserNotifications
import Combine
import UIKit

struct ContentView: View {
    var viewModel: InspirationViewModel?
    var cameraViewModel: CameraViewModel?
    var libraryViewModel: LibraryViewModel?
    var settingsViewModel: SettingsViewModel?
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = 0
    @State private var cameraResetVersion = 0
    @State private var calendarNavigation = CalendarMonthNavigation()
    private let refreshTimer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { InspirationScreen(viewModel: viewModel, settingsViewModel: settingsViewModel,
                                                 onOpenCamera: { selection = viewModel?.shutterState == nil ? 1 : 2 })
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0))
                .safeAreaInset(edge: .bottom, spacing: 0) { floatingBar } }
                .tabItem { Label("灵光", systemImage: "sparkles") }.tag(0)
                .toolbar(.hidden, for: .tabBar)
            NavigationStack { CameraScreen(viewModel: cameraViewModel, theme: viewModel?.prompt)
                .id(cameraResetVersion)
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0))
                .safeAreaInset(edge: .bottom, spacing: 0) { floatingBar } }
                .tabItem { Label("快门", systemImage: "camera") }.tag(1)
                .toolbar(.hidden, for: .tabBar)
            NavigationStack { CalendarScreen(viewModel: libraryViewModel, navigation: $calendarNavigation,
                                             onDebugReset: {
                                                 cameraResetVersion += 1
                                                 await refreshStatus()
                                             })
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0))
                .safeAreaInset(edge: .bottom, spacing: 0) { floatingBar } }
                .tabItem { Label("时光", systemImage: "calendar") }.tag(2)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(LuminousTheme.forest)
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: selection) { _, _ in Task { await refreshStatus() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await refreshStatus()
                    if selection == 1 { await cameraViewModel?.prepare() }
                }
            }
            if phase == .background { cameraViewModel?.camera.stop() }
        }
        .onReceive(refreshTimer) { _ in Task { await refreshStatus() } }
    }

    private var floatingBar: some View {
        FloatingTabBar(selection: $selection) { tag in
            if tag == 2 { calendarNavigation.returnToCurrentMonth() }
        }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.bottom, LuminousSpacing.small)
            .frame(maxWidth: .infinity)
    }

    @MainActor private func refreshStatus() async {
        calendarNavigation.syncWithClock()
        await libraryViewModel?.refresh(visibleMonth: calendarNavigation.selectedDate)
        await viewModel?.refresh()
        if selection == 1, cameraViewModel?.todayState == .pendingReveal {
            await cameraViewModel?.prepare()
        }
    }
}

private struct InspirationScreen: View {
    var viewModel: InspirationViewModel?
    var settingsViewModel: SettingsViewModel?
    let onOpenCamera: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var daySize: CGFloat = 78
    @ScaledMetric(relativeTo: .title) private var promptSize: CGFloat = 30
    @State private var candidateToConfirm: PhotoPrompt?

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center) {
                        Text("Luminous.")
                            .font(LuminousTypography.brand)
                            .foregroundStyle(LuminousTheme.ink)
                        Spacer()
                        NavigationLink {
                            SettingsScreen(viewModel: settingsViewModel)
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 19, weight: .regular))
                                .frame(width: 44, height: 44)
                        }
                        .foregroundStyle(LuminousTheme.ink)
                        .accessibilityLabel("设置")
                    }
                    .padding(.bottom, compact ? LuminousSpacing.small : LuminousSpacing.large)

                    HStack(alignment: .lastTextBaseline, spacing: LuminousSpacing.medium) {
                        Text(dayNumber)
                            .font(.system(size: daySize * (compact ? 0.85 : 1), weight: .light, design: .serif))
                            .monospacedDigit()
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(LuminousTheme.ink)
                        VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                            Text(englishMonth).lineLimit(1).minimumScaleFactor(0.7)
                            Text(englishWeekday).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.muted)
                        .padding(.bottom, LuminousSpacing.small)
                    }
                    Rectangle()
                        .fill(LuminousTheme.divider)
                        .frame(height: 1)
                        .padding(.top, LuminousSpacing.small)
                        .padding(.bottom, compact ? LuminousSpacing.small : LuminousSpacing.medium)

                    Text("今日灵光")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(LuminousTheme.muted)
                        .padding(.bottom, LuminousSpacing.small)
                    if viewModel?.mode == .choice, viewModel?.prompt == nil,
                       let candidates = viewModel?.candidates, !candidates.isEmpty {
                        VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                            Text("选择今日灵光")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.muted)
                            ForEach(candidates, id: \.id) { candidate in
                                Button { candidateToConfirm = candidate } label: {
                                    InspirationThemeView(theme: candidate, size: .compact)
                                        .overlay(alignment: .bottom) { LuminousTheme.divider.frame(height: 1) }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("预览并选择，\(candidate.themeType.chineseName)主题，\(candidate.title)")
                            }
                        }
                    } else if let theme = viewModel?.prompt {
                        InspirationThemeView(theme: theme,
                                             size: viewModel?.shutterState == nil ? .full : .detail)
                    } else {
                        Text(viewModel?.mode == .freestyle ? "今日，无题。" : viewModel?.prompt?.title ?? "今日命题读取中")
                            .font(.system(size: promptSize, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(viewModel?.mode == .freestyle ? "把今天交给自己的直觉。" :
                             viewModel?.prompt?.hint ?? "每天一个命题，一次快门，一首无字的诗。")
                            .font(LuminousTypography.supporting)
                            .foregroundStyle(LuminousTheme.muted)
                            .lineSpacing(LuminousSpacing.unit)
                            .padding(.top, LuminousSpacing.small)
                    }

                    if showsPhotoStage {
                        TodayPhotoStage(
                            state: viewModel?.shutterState,
                            statusKnown: viewModel?.isStatusKnown == true,
                            imageData: viewModel?.todayImage,
                            revealAt: viewModel?.revealAt
                        )
                        .frame(height: min(max(geometry.size.width * (compact ? 0.61 : 0.76), compact ? 210 : 240),
                                           compact ? 240 : 300))
                        .padding(.top, compact ? LuminousSpacing.small : LuminousSpacing.medium)
                    }

                    HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                        VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                            Text(viewModel?.isStatusKnown == true ? (viewModel?.statusText ?? "") : "今日快门状态读取中")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.ink)
                            if let error = viewModel?.errorMessage {
                                Text(error)
                                    .font(LuminousTypography.eyebrow)
                                    .foregroundStyle(.red)
                            }
                        }
                        Spacer(minLength: LuminousSpacing.small)
                        Button(action: onOpenCamera) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(LuminousTheme.paper)
                                .frame(width: 52, height: 52)
                                .background(LuminousTheme.forest, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel?.isStatusKnown != true)
                        .accessibilityLabel(viewModel?.shutterState == nil ? "前往快门页面" : "查看摄影日历")
                    }
                    .padding(.top, LuminousSpacing.medium)
                }
                .padding(.horizontal, LuminousSpacing.large)
                .padding(.top, compact ? LuminousSpacing.small : LuminousSpacing.medium)
                .padding(.bottom, LuminousSpacing.floatingBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(LuminousTheme.paper)
        .task { await viewModel?.refresh() }
        .sheet(item: $candidateToConfirm) { candidate in
            NavigationStack {
                ScrollView {
                    InspirationThemeView(theme: candidate, size: .full)
                        .padding(LuminousSpacing.large)
                }
                .background(LuminousTheme.paper)
                .navigationTitle("确认今日灵光")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("继续看看") { candidateToConfirm = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("确认选定") {
                            Task { await viewModel?.confirm(candidateID: candidate.id) }
                            candidateToConfirm = nil
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @MainActor private var dayNumber: String {
        guard let date = viewModel?.todayDate else { return "--" }
        return String(format: "%02d", Calendar.current.component(.day, from: date))
    }

    @MainActor private var showsPhotoStage: Bool {
        guard viewModel?.shutterState == nil else { return true }
        if viewModel?.mode == .choice, viewModel?.prompt == nil { return false }
        guard let theme = viewModel?.prompt else { return true }
        return theme.themeType == .poetry || theme.themeType == .narrative
    }

    @MainActor private var englishMonth: String {
        viewModel?.todayDate.formatted(Date.FormatStyle().month(.wide).locale(Locale(identifier: "en_US"))) ?? ""
    }

    @MainActor private var englishWeekday: String {
        viewModel?.todayDate.formatted(Date.FormatStyle().weekday(.wide).locale(Locale(identifier: "en_US"))) ?? ""
    }
}

private struct CameraScreen: View {
    var viewModel: CameraViewModel?
    var theme: PhotoPrompt?
    @AppStorage("shutterWarning") private var shutterWarning = true
    @State private var showingConfirmation = false
    @State private var showingZoomSlider = false
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                if let theme {
                    Text("\(theme.themeType.chineseName) · \(theme.title)")
                        .font(.subheadline.weight(.medium))
                        .accessibilityLabel("今日\(theme.themeType.chineseName)主题，\(theme.title)")
                }
                Spacer(minLength: 8)
                if let viewModel, viewModel.isReady {
                    Button { viewModel.toggleFlash() } label: {
                        Image(systemName: viewModel.flashEnabled ? "bolt.fill" : "bolt.slash.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(viewModel.flashEnabled ? Color.yellow : .white)
                    .accessibilityLabel(viewModel.flashEnabled ? "关闭闪光灯" : "打开闪光灯")
                    .accessibilityValue(viewModel.flashEnabled ? "已开启" : "已关闭")
                }
            }
            if let viewModel, viewModel.isReady {
                CameraPreview(camera: viewModel.camera, zoomFactor: viewModel.zoomFactor,
                              onZoomChanged: { viewModel.setZoom($0) })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else if let data = viewModel?.imageData, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("今日拍下的照片")
            } else if viewModel?.todayState == .pendingReveal {
                ContentUnavailableView("灵光正在显影", systemImage: "film",
                                       description: Text(viewModel?.status ?? "今日快门已使用。"))
                    .frame(maxHeight: .infinity)
            } else if viewModel?.todayState != nil {
                ContentUnavailableView("今日快门已使用", systemImage: "camera.viewfinder",
                                       description: Text(viewModel?.status ?? "今日快门已使用。"))
                    .frame(maxHeight: .infinity)
            } else {
                ContentUnavailableView("相机准备中", systemImage: "camera.viewfinder",
                                       description: Text(viewModel?.status ?? "照片存储不可用。"))
                    .frame(maxHeight: .infinity)
            }
            Text(viewModel?.status ?? "照片存储不可用。")
                .font(LuminousTypography.supporting)
                .foregroundStyle(.white.opacity(0.76))
                .accessibilityLabel(viewModel?.status ?? "照片存储不可用")
            if viewModel?.permissionDenied == true {
                Button("打开系统设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            if let viewModel, viewModel.isReady, viewModel.maximumZoomFactor > 1 {
                HStack(spacing: 8) {
                    zoomButton("1×", factor: 1, label: "一倍变焦", viewModel: viewModel)
                    if viewModel.maximumZoomFactor >= 2 {
                        zoomButton("2×", factor: 2, label: "二倍变焦", viewModel: viewModel)
                    }
                    Button { showingZoomSlider.toggle() } label: {
                        Text(String(format: "%.1f×", Double(viewModel.zoomFactor)))
                            .font(.subheadline.monospacedDigit())
                            .frame(minWidth: 48, minHeight: 44)
                            .padding(.horizontal, 5)
                            .background(.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("当前倍率，展开精细变焦")
                    .accessibilityValue(String(format: "%.1f 倍", Double(viewModel.zoomFactor)))
                    .accessibilityIdentifier("zoomValue")
                }
                if showingZoomSlider {
                    Slider(value: Binding(
                        get: { Double(viewModel.zoomFactor) },
                        set: { viewModel.setZoom(CGFloat($0)) }
                    ), in: 1...Double(viewModel.maximumZoomFactor))
                        .accessibilityLabel("变焦倍率")
                        .accessibilityValue(String(format: "%.1f 倍", Double(viewModel.zoomFactor)))
                }
            }
            Button {
                if shutterWarning { showingConfirmation = true }
                else { Task { await viewModel?.capture() } }
            } label: {
                Image(systemName: "circle.circle.fill")
                    .font(.system(size: 72))
                    .frame(minWidth: 88, minHeight: 88)
            }
            .disabled(viewModel?.isReady != true || viewModel?.isCapturing == true)
            .accessibilityLabel("按下今日唯一快门")
            .accessibilityHint("快门按下后不可重拍")
        }
        .padding(16)
        .background(Color.black)
        .foregroundStyle(.white)
        .navigationTitle("快门")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("今天只有一次快门，按下后无法重拍。", isPresented: $showingConfirmation) {
            Button("按下快门") { Task { await viewModel?.capture() } }
            Button("继续构图", role: .cancel) { }
        }
        .task { await viewModel?.prepare() }
    }

    @MainActor private func zoomButton(_ title: String, factor: CGFloat, label: String, viewModel: CameraViewModel) -> some View {
        let selected = abs(viewModel.zoomFactor - factor) < 0.05
        return Button { viewModel.setZoom(factor) } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(selected ? Color.black : .white)
                .frame(width: 44, height: 44)
                .background(selected ? Color.white : Color.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

#if DEBUG
struct DebugEasterEggTapTracker {
    static let triggerKeys: Set<String> = [
        "1991-11-01", "2002-04-29", "1966-06-09", "1965-05-21", "2023-11-05"
    ]
    private(set) var count = 0
    private var lastKey: String?

    mutating func register(dayKey: String) -> Bool {
        guard Self.triggerKeys.contains(dayKey) else { reset(); return false }
        if lastKey != dayKey { count = 0 }
        lastKey = dayKey
        count += 1
        guard count == 10 else { return false }
        reset()
        return true
    }

    mutating func reset() {
        count = 0
        lastKey = nil
    }
}

private enum DebugEasterEggAction: Equatable {
    case shutter, inspiration

    var title: String {
        switch self {
        case .shutter: "重置今日快门与作品？"
        case .inspiration: "重抽今日灵感主题？"
        }
    }
    var message: String {
        switch self {
        case .shutter: "将删除今天的作品文件和快门记录，历史日期不变。"
        case .inspiration: "将保留今天的灵感模式，重新生成随机主题或自选候选。今天已拍摄时不能重抽。"
        }
    }
}
#endif

private struct CalendarScreen: View {
    var viewModel: LibraryViewModel?
    @Binding var navigation: CalendarMonthNavigation
    var onDebugReset: (() async -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPickerOpen = false
    @State private var isYearGridOpen = false
    #if DEBUG
    @State private var debugTaps = DebugEasterEggTapTracker()
    @State private var showingDebugMenu = false
    @State private var showingDebugConfirmation = false
    @State private var debugAction: DebugEasterEggAction = .shutter
    #endif
    private let pickerColumns = Array(repeating: GridItem(.flexible(), spacing: LuminousSpacing.small), count: 3)
    private var layout: MonthLayout { MonthLayout(containing: navigation.selectedDate, calendar: navigation.calendar) }

    var body: some View {
        ScrollView {
            VStack(spacing: LuminousSpacing.medium) {
            HStack(spacing: 0) {
                Button { shiftMonth(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                    .accessibilityLabel("上个月")
                Spacer()
                Button(action: togglePicker) {
                    HStack(spacing: LuminousSpacing.small) {
                        Text(navigation.selectedDate, format: .dateTime.month().year())
                            .font(LuminousTypography.section)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .rotationEffect(.degrees(isPickerOpen ? 180 : 0))
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("年月选择")
                .accessibilityValue(navigation.selectedDate.formatted(.dateTime.year().month()))
                .accessibilityHint(isPickerOpen ? "收起年月选择器" : "展开年月选择器")
                Spacer()
                Button { shiftMonth(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                    .disabled(!navigation.canAdvance)
                    .accessibilityLabel("下个月")
            }
            .foregroundStyle(LuminousTheme.ink)

            ZStack(alignment: .top) {
                calendarGrid
                    .id(navigation.selected)
                if isPickerOpen {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: closePicker)
                        .zIndex(1)
                    monthPicker
                        .transition(.opacity)
                        .zIndex(2)
                }
            }
            if let error = viewModel?.errorMessage { Text(error).foregroundStyle(.red) }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.extraLarge)
            .frame(maxWidth: .infinity)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { value in
            guard !isPickerOpen, abs(value.translation.width) > abs(value.translation.height) * 1.2 else { return }
            shiftMonth(value.translation.width < 0 ? 1 : -1)
        })
        .background(LuminousTheme.paper)
        .navigationTitle("时光")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("今月") { goToCurrentMonth() }
                    .foregroundStyle(navigation.isCurrentMonth ? LuminousTheme.muted : LuminousTheme.forest)
                    .disabled(navigation.isCurrentMonth)
                    .accessibilityIdentifier("returnToCurrentMonth")
                    .accessibilityHint("返回系统当前年月")
            }
        }
        .task(id: navigation.selected) { await viewModel?.refresh(visibleMonth: navigation.selectedDate) }
        #if DEBUG
        .onChange(of: navigation.selected) { _, _ in debugTaps.reset() }
        .confirmationDialog("调试彩蛋", isPresented: $showingDebugMenu) {
            Button("重置今日快门与作品", role: .destructive) { debugAction = .shutter; showingDebugConfirmation = true }
            Button("重置今日灵感主题") { debugAction = .inspiration; showingDebugConfirmation = true }
            Button("取消", role: .cancel) { }
        } message: {
            Text("仅 Debug 版本可用。选择一项调试操作。")
        }
        .alert(debugAction.title, isPresented: $showingDebugConfirmation) {
            Button(debugAction == .shutter ? "确认重置今日快门" : "确认重抽今日灵感", role: .destructive) {
                Task {
                    let succeeded: Bool
                    switch debugAction {
                    case .shutter: succeeded = await viewModel?.resetTodayForDebug() == true
                    case .inspiration: succeeded = await viewModel?.resetTodayThemeForDebug() == true
                    }
                    if succeeded { await onDebugReset?() }
                }
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text(debugAction.message)
        }
        #endif
    }

    @MainActor private var calendarGrid: some View {
        VStack(spacing: LuminousSpacing.small) {
            HStack(spacing: LuminousSpacing.unit) {
                ForEach(0..<7) { index in
                    Text(layout.weekdaySymbols[index])
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<((layout.leadingBlankCount + layout.dayCount + 6) / 7), id: \.self) { week in
                HStack(spacing: LuminousSpacing.unit) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = week * 7 + column - layout.leadingBlankCount + 1
                        if (1...layout.dayCount).contains(day) {
                            dayCell(day).frame(maxWidth: .infinity)
                        } else {
                            Color.clear.frame(maxWidth: .infinity).frame(height: 56)
                        }
                    }
                }
            }
        }
    }

    @MainActor @ViewBuilder private func dayCell(_ day: Int) -> some View {
        let date = layout.date(for: day)!
        let key = DayKeyProvider().key(for: date)
        let entry = viewModel?.entries[key]
        let cell = ZStack(alignment: .topLeading) {
                if let data = entry?.thumbnail, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(LuminousTheme.moss)
                }
                Text("\(day)")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.ink)
                    .padding(4)
                    .background(LuminousTheme.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 4))
                if entry?.state == .pendingReveal {
                    Image(systemName: "film").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if entry?.state == .deleted {
                    Image(systemName: "trash").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if entry?.state == .failedConsumed {
                    Image(systemName: "exclamationmark.triangle").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if entry == nil && navigation.calendar.isDate(date, inSameDayAs: navigation.now) {
                    Image(systemName: "camera").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        #if DEBUG
        if DebugEasterEggTapTracker.triggerKeys.contains(key) {
            Button {
                if debugTaps.register(dayKey: key) { showingDebugMenu = true }
            } label: { cell }
                .buttonStyle(.plain)
                .accessibilityLabel("\(navigation.calendar.component(.year, from: date))年\(navigation.calendar.component(.month, from: date))月\(day)日")
                .accessibilityValue("已点击\(debugTaps.count)次")
        } else {
            NavigationLink { PhotoDetailScreen(dayKey: key, viewModel: viewModel) } label: { cell }
                .disabled(entry?.state != .revealed || date > navigation.now)
                .accessibilityLabel("\(day) 日，\(statusText(entry?.state))")
        }
        #else
        NavigationLink { PhotoDetailScreen(dayKey: key, viewModel: viewModel) } label: { cell }
            .disabled(entry?.state != .revealed || date > navigation.now)
            .accessibilityLabel("\(day) 日，\(statusText(entry?.state))")
        #endif
    }

    private var monthPicker: some View {
        VStack(spacing: LuminousSpacing.medium) {
            HStack(spacing: 0) {
                Button {
                    if isYearGridOpen { _ = navigation.stepYearPage(-1) }
                    else { _ = navigation.stepPickerYear(-1) }
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .disabled(isYearGridOpen ? navigation.yearPageStart <= 1 : navigation.pickerYear <= 1)
                .accessibilityLabel(isYearGridOpen ? "更早年份" : "上一年")
                Spacer()
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { isYearGridOpen.toggle() }
                } label: {
                    HStack(spacing: LuminousSpacing.unit) {
                        Text(String(navigation.pickerYear))
                            .font(LuminousTypography.section)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .rotationEffect(.degrees(isYearGridOpen ? 180 : 0))
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("选择年份")
                .accessibilityValue(String(navigation.pickerYear))
                Spacer()
                Button {
                    if isYearGridOpen { _ = navigation.stepYearPage(1) }
                    else { _ = navigation.stepPickerYear(1) }
                } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(isYearGridOpen ? navigation.yearPageStart + 12 > navigation.current.year : !navigation.canAdvancePickerYear)
                .accessibilityLabel(isYearGridOpen ? "较近年份" : "下一年")
            }
            if isYearGridOpen { yearGrid }
            else { monthGrid }
        }
        .padding(LuminousSpacing.medium)
        .background(LuminousTheme.paper, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(LuminousTheme.divider, lineWidth: 1))
        .padding(.horizontal, LuminousSpacing.small)
    }

    private var monthGrid: some View {
        LazyVGrid(columns: pickerColumns, spacing: LuminousSpacing.small) {
            ForEach(1...12, id: \.self) { month in
                let selected = navigation.selected == YearMonth(year: navigation.pickerYear, month: month)
                let future = YearMonth(year: navigation.pickerYear, month: month) > navigation.current
                Button {
                    if navigation.selectMonth(month) {
                        isPickerOpen = false
                        isYearGridOpen = false
                    }
                } label: {
                    Text("\(month)月")
                        .font(LuminousTypography.control)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(selected ? Color.white : LuminousTheme.ink)
                        .background(selected ? LuminousTheme.filmSurface : LuminousTheme.pickerTile,
                                    in: RoundedRectangle(cornerRadius: 8))
                }
                .disabled(future)
                .opacity(future ? 0.4 : 1)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
    }

    private var yearGrid: some View {
        LazyVGrid(columns: pickerColumns, spacing: LuminousSpacing.small) {
            ForEach(0..<12, id: \.self) { offset in
                let year = navigation.yearPageStart + offset
                let selected = year == navigation.pickerYear
                Button {
                    if navigation.selectYear(year) {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { isYearGridOpen = false }
                    }
                } label: {
                    Text(String(year))
                        .font(LuminousTypography.control.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(selected ? Color.white : LuminousTheme.ink)
                        .background(selected ? LuminousTheme.filmSurface : LuminousTheme.pickerTile,
                                    in: RoundedRectangle(cornerRadius: 8))
                }
                .disabled(year > navigation.current.year)
                .opacity(year > navigation.current.year ? 0.4 : 1)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
    }

    private func togglePicker() {
        if !isPickerOpen { _ = navigation.selectYear(navigation.selected.year) }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            isPickerOpen.toggle()
            isYearGridOpen = false
        }
    }

    private func closePicker() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
            isPickerOpen = false
            isYearGridOpen = false
        }
    }

    private func shiftMonth(_ amount: Int) {
        _ = navigation.shift(amount)
        if isPickerOpen { closePicker() }
    }

    private func goToCurrentMonth() {
        navigation.returnToCurrentMonth()
        closePicker()
    }
    private func statusText(_ state: ShutterState?) -> String {
        switch state {
        case .revealed: "已显影"
        case .pendingReveal: "等待显影"
        case .failedConsumed: "拍摄失败，快门已使用"
        case .deleted: "作品已删除"
        case .capturing, .processing: "拍摄处理中"
        case nil: "未拍摄"
        }
    }
}

private enum AdjustmentTool: String, CaseIterable, Identifiable {
    case exposure, contrast, saturation, warmth, sharpness, highlights, shadows

    var id: Self { self }

    var title: String {
        switch self {
        case .exposure: "曝光"
        case .contrast: "对比度"
        case .saturation: "饱和度"
        case .warmth: "色温"
        case .sharpness: "锐度"
        case .highlights: "高光"
        case .shadows: "阴影"
        }
    }

    var symbol: String {
        switch self {
        case .exposure: "plusminus"
        case .contrast: "circle.lefthalf.filled"
        case .saturation: "drop.fill"
        case .warmth: "thermometer.medium"
        case .sharpness: "circle.dotted"
        case .highlights: "sun.max"
        case .shadows: "moon"
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .exposure: -2...2
        case .contrast: 0.5...1.5
        case .saturation: 0...2
        case .warmth: -1...1
        case .sharpness: 0...1
        case .highlights: 0...1
        case .shadows: 0...1
        }
    }

    var keyPath: WritableKeyPath<ImageAdjustments, Double> {
        switch self {
        case .exposure: \.exposure
        case .contrast: \.contrast
        case .saturation: \.saturation
        case .warmth: \.warmth
        case .sharpness: \.sharpness
        case .highlights: \.highlights
        case .shadows: \.shadows
        }
    }
}

private struct PhotoDetailScreen: View {
    let dayKey: String
    var viewModel: LibraryViewModel?
    @Environment(\.dismiss) private var dismiss
    @State private var showingDelete = false
    @State private var showingShareSheet = false
    @State private var showingDocumentPicker = false
    @State private var exporting = false
    @State private var exportURL: URL?

    var body: some View {
        ScrollView {
            VStack(spacing: LuminousSpacing.medium) {
                if let data = viewModel?.selectedImage, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("作品照片")
                } else {
                    ProgressView("读取作品中")
                        .frame(maxWidth: .infinity, minHeight: 280)
                }
                VStack(spacing: 4) {
                    Text(viewModel?.selectedMode.title ?? "随机灵感")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(LuminousTheme.muted)
                    if let theme = viewModel?.selectedTheme {
                        InspirationThemeView(theme: theme, size: .detail)
                    } else {
                        Text(viewModel?.selectedPrompt ?? "无题")
                            .font(LuminousTypography.detailPrompt)
                    }
                    if let capturedAt = viewModel?.selectedArtwork?.capturedAt {
                        Text(capturedAt, format: .dateTime.year().month().day().hour().minute())
                            .font(LuminousTypography.supporting).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                if let error = viewModel?.errorMessage {
                    Text(error)
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(.red)
                }
            }
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper)
        .navigationTitle("作品详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let viewModel, viewModel.selectedArtwork != nil {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink {
                        PhotoEditorScreen(viewModel: viewModel)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("调整图像")

                    Menu {
                        Button {
                            prepareExport(original: false, share: false)
                        } label: {
                            Label("导出调整后", systemImage: "square.and.arrow.down")
                        }
                        Button {
                            prepareExport(original: true, share: false)
                        } label: {
                            Label("导出原图", systemImage: "photo")
                        }
                        Button {
                            prepareExport(original: false, share: true)
                        } label: {
                            Label("分享", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) { showingDelete = true } label: {
                            Label("删除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .frame(width: 44, height: 44)
                    }
                    .disabled(exporting)
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .task { await viewModel?.open(dayKey: dayKey) }
        .sheet(isPresented: $showingShareSheet) {
            if let exportURL { ArtworkShareSheet(url: exportURL) }
        }
        .sheet(isPresented: $showingDocumentPicker) {
            if let exportURL { ArtworkDocumentPicker(url: exportURL) }
        }
        .confirmationDialog("删除作品后无法恢复，今日快门也不会返还。", isPresented: $showingDelete) {
            Button("删除作品", role: .destructive) {
                Task {
                    await viewModel?.deleteSelected()
                    if viewModel?.selectedArtwork == nil { dismiss() }
                }
            }
            Button("取消", role: .cancel) { }
        }
    }

    private func prepareExport(original: Bool, share: Bool) {
        guard !exporting, let viewModel else { return }
        exporting = true
        Task { @MainActor in
            defer { exporting = false }
            guard let url = await viewModel.export(original: original) else { return }
            exportURL = url
            if share { showingShareSheet = true }
            else { showingDocumentPicker = true }
        }
    }
}

private struct ArtworkShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

private struct ArtworkDocumentPicker: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) { }
}

private struct PhotoEditorScreen: View {
    var viewModel: LibraryViewModel?
    @Environment(\.dismiss) private var dismiss
    @State private var showingOriginal = false
    @State private var selectedTool: AdjustmentTool = .exposure
    @State private var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            if let data = viewModel?.selectedImage, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("调整预览")
            } else {
                ProgressView("读取作品中")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let viewModel { editorPanel(viewModel) }
        }
        .background(LuminousTheme.paper)
        .navigationTitle("编辑")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    viewModel?.cancelEditing()
                    Task { await viewModel?.updatePreview() }
                    dismiss()
                } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("取消编辑")
                Button { viewModel?.undoAdjustment() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(viewModel?.canUndo != true)
                    .accessibilityLabel("撤销调整")
                Button { viewModel?.redoAdjustment() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(viewModel?.canRedo != true)
                    .accessibilityLabel("重做调整")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") {
                    guard let viewModel else { return }
                    isSaving = true
                    Task {
                        if await viewModel.saveEditing() { dismiss() }
                        isSaving = false
                    }
                }
                .disabled(isSaving || viewModel?.selectedArtwork == nil)
                .accessibilityLabel("保存图像调整")
            }
        }
        .onAppear { viewModel?.beginEditing() }
        .onDisappear {
            viewModel?.cancelEditing()
            Task { await viewModel?.updatePreview() }
        }
        .task(id: viewModel?.adjustments) { await viewModel?.updatePreview() }
        .onChange(of: viewModel?.adjustments) { _, _ in showingOriginal = false }
    }

    @MainActor private func editorPanel(_ viewModel: LibraryViewModel) -> some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    showingOriginal.toggle()
                    Task { await viewModel.preview(original: showingOriginal) }
                } label: {
                    Label(showingOriginal ? "查看调整效果" : "查看原图", systemImage: "square.on.square")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(showingOriginal ? "查看调整效果" : "查看原图")
                Spacer()
                Text("调整即时预览")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(.secondary)
                Spacer()
                Button { viewModel.resetAdjustments() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("重置全部调整")
            }
            .padding(.horizontal, 12)
            .font(.system(size: 21, weight: .regular))
            .buttonStyle(.plain)
            .foregroundStyle(LuminousTheme.forest)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    editTool("胶片", symbol: "camera.filters", selected: viewModel.adjustments.film) {
                        viewModel.toggleFilm()
                    }
                    ForEach(AdjustmentTool.allCases) { tool in
                        editTool(tool.title, symbol: tool.symbol, selected: selectedTool == tool) {
                            selectedTool = tool
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 12) {
                Text(selectedTool.title)
                    .font(LuminousTypography.eyebrow)
                    .frame(width: 48, alignment: .leading)
                Slider(value: adjustmentBinding(selectedTool, viewModel), in: selectedTool.range) { editing in
                    if editing { viewModel.beginContinuousAdjustment() }
                    else { viewModel.endContinuousAdjustment() }
                }
                    .accessibilityLabel(selectedTool.title)
                Text(String(format: "%.1f", viewModel.adjustments[keyPath: selectedTool.keyPath]))
                    .font(LuminousTypography.eyebrow.monospacedDigit())
                    .frame(width: 32, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            if let error = viewModel.errorMessage {
                Text(error).font(LuminousTypography.eyebrow).foregroundStyle(.red)
            }
        }
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private func editTool(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 18))
                    .frame(width: 42, height: 42)
                    .background(selected ? LuminousTheme.moss : Color.clear, in: Circle())
                Text(title).font(LuminousTypography.eyebrow)
            }
            .foregroundStyle(selected ? LuminousTheme.forest : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(selected ? "已选择" : "未选择")
    }

    @MainActor private func adjustmentBinding(_ tool: AdjustmentTool, _ viewModel: LibraryViewModel) -> Binding<Double> {
        Binding(
            get: { viewModel.adjustments[keyPath: tool.keyPath] },
            set: { viewModel.setAdjustment(tool.keyPath, to: $0) }
        )
    }
}

private struct SettingsScreen: View {
    var viewModel: SettingsViewModel?
    @AppStorage("delayReveal") private var delayReveal = false
    @AppStorage("revealHour") private var revealHour = 20
    @AppStorage("revealMinute") private var revealMinute = 0
    @AppStorage("notifyReveal") private var notifyReveal = false
    @AppStorage("shutterWarning") private var shutterWarning = true
    @AppStorage("saveToLibrary") private var saveToLibrary = false

    var body: some View {
        List {
            Section("创作") {
                NavigationLink {
                    InspirationModeSettingsScreen(viewModel: viewModel)
                } label: {
                    HStack {
                        Text("灵感模式")
                        Spacer()
                        Text(viewModel?.todayMode.title ?? "随机灵感")
                            .foregroundStyle(LuminousTheme.muted)
                    }
                }
            }
            Section("显影") {
                Toggle("延迟显影", isOn: $delayReveal)
                if delayReveal {
                    Picker("显影小时", selection: $revealHour) {
                        ForEach(0..<24) { Text(String(format: "%02d 时", $0)).tag($0) }
                    }
                    Picker("显影分钟", selection: $revealMinute) {
                        ForEach(0..<60) { Text(String(format: "%02d 分", $0)).tag($0) }
                    }
                    Text(String(format: "当天 %02d:%02d 显影", revealHour, revealMinute))
                        .font(LuminousTypography.supporting)
                        .monospacedDigit()
                    Text("在这个时间之后拍摄，会立即显影。")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(.secondary)
                    Toggle("显影完成提醒", isOn: $notifyReveal)
                        .onChange(of: notifyReveal) { _, enabled in
                            if enabled {
                                Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
                            }
                        }
                }
            }
            Section("拍摄") { Toggle("快门前不可逆提醒", isOn: $shutterWarning) }
            Section("照片") {
                Toggle("导出时保存到系统相册", isOn: $saveToLibrary)
                HStack { Text("本机占用"); Spacer(); Text(viewModel?.storageDescription ?? "不可用") }
                Button("清理导出缓存") { Task { await viewModel?.clearExportCache() } }
            }
            Section("隐私") {
                Text("作品和命题仅保存在本机。灵光摄影不会上传照片，也不会请求位置或通讯录权限。")
            }
            Section("关于") { Text("每天一个命题，一次快门，一首无字的诗。") }
            if let error = viewModel?.errorMessage { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            viewModel?.refreshInspiration()
            await viewModel?.refreshStorage()
        }
    }
}

private struct InspirationModeSettingsScreen: View {
    var viewModel: SettingsViewModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
                Text("今日 · \(viewModel?.todayMode.title ?? "随机灵感")")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.ink)
                Text("明日生效 · \(viewModel?.preferredMode.title ?? "随机灵感")")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
                Rectangle().fill(LuminousTheme.divider).frame(height: 1)
                ForEach(InspirationMode.allCases, id: \.self) { mode in
                    Button { viewModel?.selectMode(mode) } label: {
                        HStack(alignment: .top, spacing: LuminousSpacing.medium) {
                            Image(systemName: mode.symbol)
                                .font(.system(size: 20, weight: .regular))
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                                Text(mode.title).font(LuminousTypography.section)
                                Text(mode.englishName.uppercased())
                                    .font(LuminousTypography.eyebrow)
                                    .foregroundStyle(LuminousTheme.muted)
                                Text(mode.summary)
                                    .font(LuminousTypography.supporting)
                                    .foregroundStyle(LuminousTheme.muted)
                            }
                            Spacer(minLength: LuminousSpacing.small)
                            if viewModel?.preferredMode == mode {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(LuminousTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                        .overlay(alignment: .bottom) { LuminousTheme.divider.frame(height: 1) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(mode.title)，\(mode.englishName)，\(mode.summary)")
                    .accessibilityAddTraits(viewModel?.preferredMode == mode ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.vertical, LuminousSpacing.medium)
        }
        .background(LuminousTheme.paper)
        .navigationTitle("灵感模式")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { viewModel?.refreshInspiration() }
    }
}

#Preview { ContentView(viewModel: nil, cameraViewModel: nil, libraryViewModel: nil, settingsViewModel: nil) }

#Preview("相机状态") { NavigationStack { CameraScreen(viewModel: nil, theme: nil) } }
#Preview("日历空状态") {
    NavigationStack { CalendarScreen(viewModel: nil, navigation: .constant(CalendarMonthNavigation())) }
}
