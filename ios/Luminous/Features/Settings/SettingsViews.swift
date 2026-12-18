import SwiftUI
import UIKit
import UserNotifications

struct SettingsScreen: View {
    @State private var appearanceStore = AppearanceStore.shared
    @State private var prologueCoordinator = PrologueCoordinator.shared
    @StateObject private var togetherCoordinator = TogetherCoordinator.shared
    var viewModel: SettingsViewModel?

    @AppStorage("delayReveal") private var delayReveal = false
    @AppStorage("revealHour") private var revealHour = 20
    @AppStorage("revealMinute") private var revealMinute = 0
    @AppStorage("notifyReveal") private var notifyReveal = false
    @AppStorage("instantDevelopAnimation") private var instantDevelopAnimation = true
    @AppStorage("seasonalDevelopmentMode") private var seasonalDevelopmentModeRaw = SeasonalDevelopmentMode.natural.rawValue
    @AppStorage("shutterWarning") private var shutterWarning = true
    @AppStorage("saveToLibrary") private var saveToLibrary = false
    @AppStorage(AutoPaperPreferences.enabledKey) private var autoPaperEnabled = false
    @AppStorage(AutoPaperPreferences.templateKey) private var autoPaperTemplateId = AutoPaperTemplateID.classic.rawValue

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingTimePicker = false
    @State private var showingClearCacheConfirm = false
    @State private var showingNicknameSheet = false
    @State private var showingBirthdaySheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "LUMINOUS / SETTINGS",
                    title: "设置",
                    subtitle: "让灵光以你喜欢的方式出现。"
                )

                EditorialSettingsSection(number: "00", englishTitle: "PROFILE", accessibilityTitle: "个人资料") {
                    Button {
                        showingNicknameSheet = true
                    } label: {
                        SettingsNavigationRow(
                            title: "昵称",
                            trailingValue: DisplayNameResolver.profileDisplayName(togetherCoordinator.userProfile.nickname),
                            symbol: "chevron.right",
                            trailingValueIsSecondary: DisplayNameResolver.sanitizeNickname(togetherCoordinator.userProfile.nickname) == nil
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    Button {
                        showingBirthdaySheet = true
                    } label: {
                        SettingsNavigationRow(
                            title: "生日",
                            trailingValue: DisplayNameResolver.formatNumericBirthday(
                                year: togetherCoordinator.userProfile.birthdayYear,
                                month: togetherCoordinator.userProfile.birthdayMonth,
                                day: togetherCoordinator.userProfile.birthdayDay
                            ),
                            symbol: "chevron.right",
                            trailingValueIsSecondary: !togetherCoordinator.userProfile.hasBirthday
                        )
                    }
                    .buttonStyle(.plain)
                }
                .sheet(isPresented: $showingNicknameSheet) {
                    NicknameEditorSheet(initialNickname: togetherCoordinator.userProfile.nickname) { newNick in
                        Task {
                            await togetherCoordinator.updateProfile(
                                nickname: newNick,
                                birthdayYear: togetherCoordinator.userProfile.birthdayYear,
                                birthdayMonth: togetherCoordinator.userProfile.birthdayMonth,
                                birthdayDay: togetherCoordinator.userProfile.birthdayDay,
                                shareBirthday: togetherCoordinator.userProfile.shareBirthday
                            )
                        }
                    }
                }
                .sheet(isPresented: $showingBirthdaySheet) {
                    BirthdayPickerSheet(
                        initialYear: togetherCoordinator.userProfile.birthdayYear,
                        initialMonth: togetherCoordinator.userProfile.birthdayMonth,
                        initialDay: togetherCoordinator.userProfile.birthdayDay,
                        initialShare: togetherCoordinator.userProfile.shareBirthday,
                        isPaired: togetherCoordinator.isPaired
                    ) { year, month, day, share in
                        Task {
                            await togetherCoordinator.updateProfile(
                                nickname: togetherCoordinator.userProfile.nickname,
                                birthdayYear: year,
                                birthdayMonth: month,
                                birthdayDay: day,
                                shareBirthday: share
                            )
                        }
                    }
                }

                EditorialSettingsSection(number: "00", englishTitle: "APPEARANCE", accessibilityTitle: "外观与布局") {
                    NavigationLink {
                        AppearanceSettingsScreen()
                    } label: {
                        SettingsNavigationRow(
                            title: "外观与布局",
                            subtitle: "选择你喜欢的方式，观看每一天。",
                            trailingValue: AppearanceStore.shared.current.chineseName,
                            symbol: "arrow.up.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("外观与布局，当前为\(AppearanceStore.shared.current.chineseName)")
                }

                EditorialSettingsSection(number: "01", englishTitle: "CREATION", accessibilityTitle: "创作") {
                    NavigationLink {
                        InspirationModeSettingsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "灵感模式",
                            subtitle: viewModel?.todayMode.title ?? "随机灵感",
                            symbol: "arrow.up.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("灵感模式，当前为\(viewModel?.todayMode.title ?? "随机灵感")")
                }

                EditorialSettingsSection(number: "02", englishTitle: "BETWEEN US", accessibilityTitle: "彼此") {
                    NavigationLink {
                        BetweenUsEntryView(coordinator: togetherCoordinator)
                    } label: {
                        SettingsNavigationRow(
                            title: "拍摄伙伴",
                            subtitle: togetherCoordinator.isPaired ? togetherCoordinator.partnerDisplayInitial : "未连接",
                            symbol: "arrow.up.right"
                        )
                    }
                    .buttonStyle(.plain)

                    if togetherCoordinator.isPaired {
                        SettingsDivider()
                        SettingsToggleRow(
                            title: "共同摄影提醒",
                            isOn: Binding(
                                get: { togetherCoordinator.privacySettings.sharedReminderEnabled },
                                set: { enabled in
                                    Task { await togetherCoordinator.toggleSharedReminder(enabled) }
                                }
                            )
                        )
                        SettingsDivider()
                        NavigationLink {
                            SharedPrivacySettingsView(coordinator: togetherCoordinator)
                        } label: {
                            SettingsNavigationRow(
                                title: "共享信息",
                                subtitle: "仅同步必要作品信息",
                                symbol: "arrow.up.right"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                EditorialSettingsSection(number: "03", englishTitle: "DEVELOPMENT", accessibilityTitle: "显影") {
                    SettingsToggleRow(title: "延迟显影", isOn: $delayReveal)

                    if delayReveal {
                        VStack(alignment: .leading, spacing: 0) {
                            SettingsDivider()

                            Button {
                                showingTimePicker = true
                            } label: {
                                SettingsNavigationRow(
                                    title: "显影时间",
                                    subtitle: "晚于这个时间拍摄，将立即显影。",
                                    trailingValue: formattedRevealTime,
                                    symbol: "chevron.right",
                                    isMonospacedValue: true
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("显影时间，\(formattedRevealTime)，晚于这个时间拍摄，将立即显影。")
                            .accessibilityIdentifier("developmentTimeRow")

                            SettingsDivider()

                            SettingsToggleRow(title: "显影完成提醒", isOn: $notifyReveal)
                                .onChange(of: notifyReveal) { _, enabled in
                                    if enabled {
                                        Task {
                                            _ = try? await UNUserNotificationCenter.current()
                                                .requestAuthorization(options: [.alert, .sound])
                                        }
                                    }
                                }
                        }
                        .transition(.opacity)
                    }

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "即时相纸显影动画",
                        subtitle: "Classic 600 拍摄后模拟 60 秒化学显影过程。",
                        isOn: $instantDevelopAnimation
                    )

                    SettingsDivider()

                    NavigationLink {
                        SeasonalDevelopmentSettingsScreen()
                    } label: {
                        SettingsNavigationRow(
                            title: "季节显影",
                            trailingValue: SeasonalDevelopmentMode.from(raw: seasonalDevelopmentModeRaw).titleZh,
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("季节显影，当前为\(SeasonalDevelopmentMode.from(raw: seasonalDevelopmentModeRaw).titleZh)")

                    SettingsDivider()

                    HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                        Button {
                            prologueCoordinator.presentPreview()
                        } label: {
                            Text("序言")
                                .font(.body)
                                .foregroundStyle(LuminousTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("预览序言")

                        Toggle("", isOn: Binding(
                            get: { prologueCoordinator.isEnabled },
                            set: { prologueCoordinator.isEnabled = $0 }
                        ))
                        .labelsHidden()
                        .tint(LuminousTheme.forest)
                        .accessibilityLabel("每日启动展示序言")
                    }
                    .frame(minHeight: 50)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: delayReveal)

                EditorialSettingsSection(number: "03", englishTitle: "CAMERA", accessibilityTitle: "拍摄") {
                    SettingsToggleRow(
                        title: "快门前提醒",
                        subtitle: "按下快门后，当天不能再次拍摄。",
                        isOn: $shutterWarning
                    )

                    SettingsDivider()

                    NavigationLink {
                        MomentArchiveSettingsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "瞬间档案",
                            subtitle: "方向、光照、天气与位置记录"
                        )
                    }
                    .buttonStyle(.plain)
                }

                EditorialSettingsSection(number: "04", englishTitle: "PAPER", accessibilityTitle: "相纸") {
                    SettingsToggleRow(
                        title: "为无相纸胶片添加相纸",
                        subtitle: "仅对原色、黑白、暖调等无原生相纸的胶片生效，拍立得与半格相纸保持不变。",
                        isOn: $autoPaperEnabled
                    )

                    if autoPaperEnabled {
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            Text("相纸模板")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.ink)
                            HStack(spacing: 8) {
                                ForEach(AutoPaperTemplateID.allCases) { tpl in
                                    let isSelected = autoPaperTemplateId == tpl.rawValue
                                    Button {
                                        autoPaperTemplateId = tpl.rawValue
                                    } label: {
                                        VStack(spacing: 2) {
                                            Text(tpl.title)
                                                .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                                            Text(tpl.subtitle)
                                                .font(.system(size: 10))
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .foregroundStyle(isSelected ? LuminousTheme.paper : LuminousTheme.ink)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(isSelected ? LuminousTheme.forest : LuminousTheme.surface)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                EditorialSettingsSection(number: "05", englishTitle: "PHOTO & STORAGE", accessibilityTitle: "照片与存储") {
                    SettingsToggleRow(title: "导出时保存到系统相册", isOn: $saveToLibrary)

                    SettingsDivider()

                    SettingsValueRow(
                        title: "本机占用",
                        value: viewModel?.storageDescription ?? "正在计算…"
                    )

                    SettingsDivider()

                    SettingsActionRow(
                        title: "清理导出缓存",
                        subtitle: viewModel?.cacheStatusMessage
                    ) {
                        if (viewModel?.exportCacheBytes ?? 0) == 0 {
                            Task { await viewModel?.clearExportCache() }
                        } else {
                            showingClearCacheConfirm = true
                        }
                    }
                }

                EditorialSettingsSection(number: "05", englishTitle: "INFORMATION", accessibilityTitle: "信息") {
                    NavigationLink {
                        PrivacyAndPermissionsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(title: "隐私与权限")
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        AboutLuminousScreen()
                    } label: {
                        SettingsNavigationRow(title: "关于灵光摄影")
                    }
                    .buttonStyle(.plain)
                }

                #if DEBUG
                EditorialSettingsSection(number: "DEBUG", englishTitle: "FILM LAB", accessibilityTitle: "胶片实验室") {
                    NavigationLink {
                        FilmLabView()
                    } label: {
                        SettingsNavigationRow(
                            title: "Film Lab 胶片实验室",
                            subtitle: "Polaroid Classics 参数调试与成像对比（仅 Debug 可见）"
                        )
                    }
                    .buttonStyle(.plain)
                    SettingsDivider()
                    NavigationLink {
                        ChromaDebugPreviewView()
                    } label: {
                        SettingsNavigationRow(
                            title: "CHROMA 色彩分析预览",
                            subtitle: "代表色提取、聚类评分与色卡调试（仅 Debug 可见）"
                        )
                    }
                    .buttonStyle(.plain)
                    SettingsDivider()
                    NavigationLink {
                        ServerConnectionView()
                    } label: {
                        SettingsNavigationRow(
                            title: "服务器连接",
                            subtitle: "开发者选项 · Local / Cloudflare Tunnel 连通性测试（仅 Debug 可见）"
                        )
                    }
                    .buttonStyle(.plain)
                    SettingsDivider()
                    NavigationLink {
                        PairingDebugView()
                    } label: {
                        SettingsNavigationRow(
                            title: "设备身份与双人绑定",
                            subtitle: "Phase 3 · 匿名设备认证、邀请码与二维码绑定调试（仅 Debug 可见）"
                        )
                    }
                    .buttonStyle(.plain)
                }
                #endif

                if let error = viewModel?.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(LuminousTheme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                EditorialFooter()
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .sheet(isPresented: $showingTimePicker) {
            DevelopmentTimeSheet(hour: revealHour, minute: revealMinute) { newHour, newMinute in
                revealHour = newHour
                revealMinute = newMinute
            }
        }
        .alert("清理导出缓存", isPresented: $showingClearCacheConfirm) {
            Button("取消", role: .cancel) {}
            Button("清理") {
                Task { await viewModel?.clearExportCache() }
            }
        } message: {
            Text("仅删除临时导出缓存，不会删除原始作品、缩略图、每日记录或快门状态。")
        }
        .task {
            viewModel?.refreshInspiration()
            await viewModel?.refreshStorage()
        }
    }

    private var formattedRevealTime: String {
        String(format: "%02d:%02d", revealHour, revealMinute)
    }
}

struct DevelopmentTimeSheet: View {
    let initialHour: Int
    let initialMinute: Int
    let onSave: (Int, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftDate: Date
    @ScaledMetric(relativeTo: .caption2) private var eyebrowSize: CGFloat = 10.5
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24

    init(hour: Int, minute: Int, onSave: @escaping (Int, Int) -> Void) {
        self.initialHour = hour
        self.initialMinute = minute
        self.onSave = onSave
        var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        _draftDate = State(initialValue: Calendar.current.date(from: components) ?? Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                    Text("DEVELOPMENT TIME")
                        .font(.system(size: min(eyebrowSize, 13), weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(LuminousTheme.muted)
                    Text("显影时间")
                        .font(.system(size: titleSize, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    Text("选择照片在当天揭晓的时间。")
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.muted)
                }
                Spacer(minLength: LuminousSpacing.small)
                Button("完成") {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: draftDate)
                    onSave(parts.hour ?? initialHour, parts.minute ?? initialMinute)
                    dismiss()
                }
                .font(.body.weight(.medium))
                .foregroundStyle(LuminousTheme.forest)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .accessibilityLabel("完成显影时间选择")
            }

            SettingsDivider(subtle: false)

            VStack(spacing: LuminousSpacing.unit) {
                DatePicker("显影时间", selection: $draftDate, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "en_GB"))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("显影时间，24小时制")

                HStack(spacing: 48) {
                    Text("时")
                    Text("分")
                }
                .font(.caption)
                .foregroundStyle(LuminousTheme.muted)
                .accessibilityHidden(true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, LuminousSpacing.large)
        .padding(.top, LuminousSpacing.large)
        .padding(.bottom, LuminousSpacing.medium)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LuminousTheme.paper.ignoresSafeArea())
        .presentationDetents([.height(400), .medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(LuminousTheme.paper)
    }
}

struct InspirationModeSettingsScreen: View {
    var viewModel: SettingsViewModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                EditorialPageHeader(
                    eyebrow: "LUMINOUS / CREATION",
                    title: "灵感模式",
                    subtitle: "选择每日命题出现在你面前的节奏。"
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("今日 · \(viewModel?.todayMode.title ?? "随机灵感")")
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.ink)
                    Text(nextDayNotice)
                        .font(.footnote)
                        .foregroundStyle(LuminousTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SettingsDivider(subtle: false)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(InspirationMode.allCases.enumerated()), id: \.element) { index, mode in
                        let selected = viewModel?.preferredMode == mode
                        Button {
                            viewModel?.selectMode(mode)
                        } label: {
                            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(mode.englishName.uppercased())
                                        .font(.caption2.weight(.medium))
                                        .tracking(1.1)
                                        .foregroundStyle(LuminousTheme.muted)
                                    Text(mode.title)
                                        .font(.system(.title3, design: .serif))
                                        .fontWeight(selected ? .medium : .regular)
                                        .foregroundStyle(selected ? LuminousTheme.forest : LuminousTheme.ink)
                                    Text(mode.summary)
                                        .font(.subheadline)
                                        .foregroundStyle(LuminousTheme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: LuminousSpacing.small)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(LuminousTheme.forest)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mode.title)，\(mode.englishName)，\(mode.summary)")
                        .accessibilityAddTraits(selected ? [.isSelected] : [])

                        if index < InspirationMode.allCases.count - 1 {
                            SettingsDivider()
                        }
                    }
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .onAppear { viewModel?.refreshInspiration() }
    }

    @MainActor private var nextDayNotice: String {
        let preferred = viewModel?.preferredMode ?? .serendipity
        let today = viewModel?.todayMode ?? .serendipity
        if preferred == today {
            return "明日继续保持 · \(preferred.title)（修改后将于次日生效）"
        }
        return "明日生效 · \(preferred.title)（今日已生成命题保持不变）"
    }
}

struct PrivacyAndPermissionsScreen: View {
    var viewModel: SettingsViewModel?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                EditorialPageHeader(
                    eyebrow: "PRIVACY / LUMINOUS",
                    title: "你的照片，\n只属于你。",
                    subtitle: "作品与命题仅保存在本机。"
                )

                SettingsDivider(subtle: false)

                VStack(alignment: .leading, spacing: 0) {
                    privacyItem(
                        title: "本地存储",
                        status: "仅本机",
                        description: "照片原图、缩略图与每日命题均保存在当前设备的本机目录与 SwiftData 数据库中。V1 不包含账号系统或云端上传。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "相机权限",
                        status: viewModel?.cameraPermissionStatus ?? "检查中…",
                        description: "仅用于每天一次的取景与拍摄。权限拒绝或相机未就绪时不会消耗当天快门。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "相册权限",
                        status: viewModel?.photoLibraryPermissionStatus ?? "检查中…",
                        description: "仅在开启「导出时保存到系统相册」或手动导出作品时使用仅添加权限写入系统相册，不读取已有相册内容。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "通知权限",
                        status: viewModel?.notificationPermissionStatus ?? "检查中…",
                        description: "仅在开启「延迟显影」与「显影完成提醒」时，用于在本地安排当天的显影到达通知。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "位置权限",
                        status: viewModel?.locationPermissionStatus ?? "检查中…",
                        description: "仅在您主动开启自然光照、天气或位置记录后请求使用期间定位，不申请后台持续定位。默认不保存精确经纬度。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "天气与地理编码",
                        status: "按需请求",
                        description: "开启天气或城市记录后，仅在拍摄瞬间将位置信息用于 Apple WeatherKit 天气查询与系统地理编码以获取城市名。"
                    )
                }

                SettingsDivider(subtle: false)

                SettingsActionRow(
                    title: "前往系统设置管理权限",
                    symbol: "arrow.up.right"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .task { await viewModel?.refreshPermissions() }
    }

    private func privacyItem(title: String, status: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: LuminousSpacing.small) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(LuminousTheme.ink)
                Spacer(minLength: LuminousSpacing.small)
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(LuminousTheme.muted)
            }
            Text(description)
                .font(.subheadline)
                .foregroundStyle(LuminousTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

struct AboutLuminousScreen: View {
    @ScaledMetric(relativeTo: .title) private var brandSize: CGFloat = 32
    @ScaledMetric(relativeTo: .title3) private var statementSize: CGFloat = 22

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.large) {
                EditorialPageHeader(eyebrow: "LUMINOUS / ABOUT")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Luminous.")
                        .font(.system(size: brandSize, weight: .semibold, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    Text("灵光摄影")
                        .font(.title3)
                        .foregroundStyle(LuminousTheme.ink)
                    Text("ONE DAY. ONE FRAME.")
                        .font(.caption.weight(.medium))
                        .tracking(1.4)
                        .foregroundStyle(LuminousTheme.muted)
                        .padding(.top, 2)
                }

                SettingsDivider(subtle: false)

                VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
                    Text("每天一次快门，\n留下属于今天的瞬间。")
                        .font(.system(size: statementSize, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("每天随机获得一个摄影命题，每个自然日只有一次有效快门机会。拍下的照片进入个人摄影日历，成为时间里的一首无字诗。")
                        .font(.subheadline)
                        .foregroundStyle(LuminousTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SettingsDivider()

                SettingsValueRow(title: "版本", value: "Version \(appVersion)")
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
}

struct MomentArchiveSettingsScreen: View {
    var viewModel: SettingsViewModel?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    @AppStorage(MomentArchiveSettings.recordDirectionKey) private var recordDirection = true
    @AppStorage(MomentArchiveSettings.recordPerspectiveKey) private var recordPerspective = true
    @AppStorage(MomentArchiveSettings.recordLightKey) private var recordLight = false
    @AppStorage(MomentArchiveSettings.recordLunarKey) private var recordLunar = true
    @AppStorage(MomentArchiveSettings.recordWeatherKey) private var recordWeather = false
    @AppStorage(MomentArchiveSettings.recordCityKey) private var recordCity = false
    @AppStorage(MomentArchiveSettings.saveExactLocationKey) private var saveExactLocation = false

    @State private var showingClearLocationConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "MOMENT ARCHIVE / 瞬间档案",
                    title: "瞬间档案",
                    subtitle: "记录按下快门的那一刻：\n方向、光照、天气与天空的状态。"
                )

                VStack(alignment: .leading, spacing: 0) {
                    SettingsToggleRow(
                        title: "记录拍摄方向",
                        subtitle: "使用设备传感器记录镜头朝向（仅采集，不开启后台定位）。",
                        isOn: $recordDirection
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "记录拍摄姿态",
                        subtitle: "记录镜头仰俯角与横滚姿态。",
                        isOn: $recordPerspective
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "记录自然光照",
                        subtitle: "需要位置权限，用于本地计算太阳位置与光照时段。",
                        isOn: $recordLight
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "记录月相",
                        subtitle: "本地天文算法计算拍摄时的月相与照亮比例。",
                        isOn: $recordLunar
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "记录天气",
                        subtitle: "需要位置权限与网络连接（Apple WeatherKit）。",
                        isOn: $recordWeather
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "记录拍摄城市",
                        subtitle: "需要位置权限，仅保存地理编码后的城市名称。",
                        isOn: $recordCity
                    )

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "保存精确位置",
                        subtitle: "开启后将经纬度保存在本机瞬间档案中；默认关闭。",
                        isOn: $saveExactLocation
                    )
                }

                EditorialSettingsSection(number: "PRIVACY", englishTitle: "权限与隐私", accessibilityTitle: "权限与隐私") {
                    NavigationLink {
                        PrivacyAndPermissionsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "位置权限",
                            subtitle: viewModel?.locationPermissionStatus ?? "检查中…"
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    SettingsActionRow(
                        title: "清除历史作品中的位置数据",
                        subtitle: viewModel?.locationClearMessage ?? "仅删除已保存的城市、海拔与经纬度，不影响照片和快门记录。"
                    ) {
                        showingClearLocationConfirm = true
                    }

                    SettingsDivider()

                    SettingsActionRow(
                        title: "前往系统设置管理定位授权",
                        symbol: "arrow.up.right"
                    ) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .task { await viewModel?.refreshPermissions() }
        .onChange(of: recordLight) { _, newValue in
            if newValue { requestLocationIfNeeded() }
        }
        .onChange(of: recordWeather) { _, newValue in
            if newValue { requestLocationIfNeeded() }
        }
        .onChange(of: recordCity) { _, newValue in
            if newValue { requestLocationIfNeeded() }
        }
        .onChange(of: saveExactLocation) { _, newValue in
            if newValue { requestLocationIfNeeded() }
        }
        .alert("清除历史位置数据", isPresented: $showingClearLocationConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认清除", role: .destructive) {
                viewModel?.clearHistoricalLocationData(modelContext: modelContext)
            }
        } message: {
            Text("将清除所有历史作品档案中的城市名称、海拔及经纬度坐标，不会删除原始照片、每日命题或快门消费记录。")
        }
    }

    @MainActor
    private func requestLocationIfNeeded() {
        viewModel?.requestLocationPermission()
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            await viewModel?.refreshPermissions()
        }
    }
}

#Preview("设置首页") {
    NavigationStack {
        SettingsScreen(viewModel: nil)
    }
}

#Preview("显影时间选择") {
    DevelopmentTimeSheet(hour: 20, minute: 0) { _, _ in }
}

private struct AppearanceSettingsScreen: View {
    @State private var appearanceStore = AppearanceStore.shared
    @State private var prologueCoordinator = PrologueCoordinator.shared
    @State private var previewTab = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "LUMINOUS / APPEARANCE",
                    title: "外观与布局",
                    subtitle: "选择你喜欢的方式，观看每一天。"
                )

                VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
                    Picker("预览页面", selection: $previewTab) {
                        Text("首页").tag(0)
                        Text("日历").tag(1)
                        Text("档案").tag(2)
                    }
                    .pickerStyle(.segmented)

                    AppearanceLivePreview(appearance: appearanceStore.current, tab: previewTab)
                }

                SettingsDivider()

                VStack(spacing: LuminousSpacing.medium) {
                    ForEach(LuminousAppearance.allCases) { option in
                        let isSelected = option == appearanceStore.current
                        Button {
                            appearanceStore.select(option)
                        } label: {
                            HStack(spacing: LuminousSpacing.medium) {
                                AppearanceMiniThumbnail(appearance: option)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(option.chineseName) / \(option.englishName)")
                                        .font(LuminousTypography.control)
                                        .foregroundStyle(LuminousTheme.ink)
                                    Text(option.subtitle)
                                        .font(LuminousTypography.eyebrow)
                                        .foregroundStyle(LuminousTheme.muted)
                                }
                                Spacer(minLength: 8)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(LuminousTheme.forest)
                                }
                            }
                            .padding(LuminousSpacing.medium)
                            .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(isSelected ? LuminousTheme.forest : LuminousTheme.divider, lineWidth: isSelected ? 1.2 : 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AppearanceLivePreview: View {
    let appearance: LuminousAppearance
    let tab: Int

    var body: some View {
        VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
            switch tab {
            case 0:
                Text("Luminous.")
                    .font(LuminousTypography.section)
                    .foregroundStyle(LuminousTheme.ink)
                if appearance == .botanical {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("POETRY / 诗意")
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(LuminousTheme.muted)
                        Text("光落下的地方")
                            .font(LuminousTypography.detailPrompt)
                            .foregroundStyle(LuminousTheme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(LuminousSpacing.medium)
                    .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    Text("POETRY / 诗意")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(appearance == .darkroom ? LuminousTheme.filmBrown : LuminousTheme.muted)
                    Text("光落下的地方")
                        .font(LuminousTypography.detailPrompt)
                        .foregroundStyle(LuminousTheme.ink)
                }
            case 1:
                Text("2026 年 12 月")
                    .font(LuminousTypography.section)
                    .foregroundStyle(LuminousTheme.ink)
                HStack {
                    ForEach([9, 10, 11, 12, 13], id: \.self) { day in
                        Text("\(day)")
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(day == 11 ? LuminousTheme.onPrimary : LuminousTheme.ink)
                            .frame(width: 28, height: 28)
                            .background(day == 11 ? LuminousTheme.forest : Color.clear, in: Circle())
                        if day != 13 { Spacer() }
                    }
                }
            default:
                Text("NO. 001 · MOMENT ARCHIVE")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.filmBrown)
                HStack {
                    VStack(alignment: .leading) {
                        Text("16:40").font(LuminousTypography.detailPrompt).foregroundStyle(LuminousTheme.ink)
                        Text("GOLDEN HOUR").font(LuminousTypography.eyebrow).foregroundStyle(LuminousTheme.muted)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("蛾眉月").font(LuminousTypography.detailPrompt).foregroundStyle(LuminousTheme.ink)
                        Text("SX-70 · ISO 160").font(LuminousTypography.eyebrow).foregroundStyle(LuminousTheme.muted)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LuminousSpacing.large)
        .background(LuminousTheme.paper, in: RoundedRectangle(cornerRadius: appearance == .botanical ? 18 : 12))
        .overlay(
            RoundedRectangle(cornerRadius: appearance == .botanical ? 18 : 12)
                .strokeBorder(LuminousTheme.divider, lineWidth: 0.8)
        )
    }
}

private struct AppearanceMiniThumbnail: View {
    let appearance: LuminousAppearance

    private var bg: Color {
        switch appearance {
        case .editorial: Color(uiColor: UIColor(hex: 0xF8F7F4))
        case .botanical: Color(uiColor: UIColor(hex: 0xE9EDE5))
        case .darkroom: Color(uiColor: UIColor(hex: 0x151716))
        }
    }

    private var surface: Color {
        switch appearance {
        case .editorial: Color(uiColor: UIColor(hex: 0xF0F1EC))
        case .botanical: Color(uiColor: UIColor(hex: 0xCFD9CA))
        case .darkroom: Color(uiColor: UIColor(hex: 0x272D28))
        }
    }

    private var accent: Color {
        switch appearance {
        case .editorial: Color(uiColor: UIColor(hex: 0x222C25))
        case .botanical: Color(uiColor: UIColor(hex: 0x344B41))
        case .darkroom: Color(uiColor: UIColor(hex: 0xB49A73))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(accent).frame(width: 18, height: 3)
            if appearance == .botanical {
                RoundedRectangle(cornerRadius: 4).fill(surface)
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 3).fill(surface).frame(height: 10)
                    RoundedRectangle(cornerRadius: 3).fill(accent).frame(height: 10)
                }
            } else if appearance == .darkroom {
                Rectangle().fill(surface)
                Rectangle().fill(accent).frame(width: 14, height: 2)
            } else {
                Spacer(minLength: 2)
                Rectangle().fill(accent.opacity(0.6)).frame(height: 2)
                Rectangle().fill(accent.opacity(0.35)).frame(width: 24, height: 2)
                Spacer()
                Capsule().fill(accent).frame(width: 18, height: 6)
            }
        }
        .padding(6)
        .frame(width: 50, height: 62)
        .background(bg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(0.25), lineWidth: 0.6))
    }
}

struct SeasonalDevelopmentSettingsScreen: View {
    @AppStorage("seasonalDevelopmentMode") private var modeRaw = SeasonalDevelopmentMode.natural.rawValue

    private var selectedMode: SeasonalDevelopmentMode {
        SeasonalDevelopmentMode.from(raw: modeRaw)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "SEASONAL DEVELOPMENT",
                    title: "季节显影"
                )

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(SeasonalDevelopmentMode.allCases.enumerated()), id: \.element) { index, mode in
                        if index > 0 {
                            SettingsDivider()
                        }
                        Button {
                            modeRaw = mode.rawValue
                        } label: {
                            HStack(alignment: .top, spacing: LuminousSpacing.medium) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(mode.titleZh)
                                        .font(.system(size: 17, weight: .regular))
                                        .foregroundStyle(LuminousTheme.ink)
                                    Text(mode.subtitleZh)
                                        .font(.system(size: 13))
                                        .foregroundStyle(LuminousTheme.muted)
                                    if mode == .natural {
                                        Text("无法获取气温时，将根据季节与时间模拟。")
                                            .font(.system(size: 12))
                                            .foregroundStyle(LuminousTheme.tertiary)
                                            .padding(.top, 2)
                                    }
                                }
                                Spacer(minLength: 12)
                                if selectedMode == mode {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(LuminousTheme.forest)
                                        .padding(.top, 4)
                                }
                            }
                            .padding(.vertical, 16)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(mode.titleZh)，\(mode.subtitleZh)")
                        .accessibilityAddTraits(selectedMode == mode ? [.isSelected] : [])
                    }
                }

                Text("冬天留下绿色，夏天留下紫色。\n季节也参与了这张照片。")
                    .font(.system(size: 13))
                    .lineSpacing(5)
                    .foregroundStyle(LuminousTheme.tertiary)
                    .padding(.top, LuminousSpacing.small)
            }
            .padding(.horizontal, 24)
            .padding(.top, LuminousSpacing.medium)
            .padding(.bottom, 40)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }
}
