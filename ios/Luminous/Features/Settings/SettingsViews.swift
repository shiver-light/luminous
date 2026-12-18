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
    @AppStorage("shutterWarning") private var shutterWarning = true
    @AppStorage("saveToLibrary") private var saveToLibrary = false
    @AppStorage(AutoPaperPreferences.enabledKey) private var autoPaperEnabled = false
    @AppStorage(AutoPaperPreferences.templateKey) private var autoPaperTemplateId = AutoPaperTemplateID.classic.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "LUMINOUS / SETTINGS",
                    title: "设置"
                )

                // 01 / PERSONAL
                EditorialSettingsSection(number: "01", englishTitle: "PERSONAL", accessibilityTitle: "个人设置") {
                    NavigationLink {
                        ProfileSettingsView(coordinator: togetherCoordinator)
                    } label: {
                        SettingsNavigationRow(
                            title: "个人资料",
                            trailingValue: profileSummary,
                            symbol: "chevron.right",
                            trailingValueIsSecondary: sanitizedNickname == nil
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        AppearanceSettingsScreen()
                    } label: {
                        SettingsNavigationRow(
                            title: "外观",
                            trailingValue: appearanceStore.current.chineseName,
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("外观，当前为\(appearanceStore.current.chineseName)")

                    SettingsDivider()

                    HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                        Button {
                            prologueCoordinator.presentPreview()
                        } label: {
                            Text("序言")
                                .font(.body)
                                .foregroundStyle(LuminousTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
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
                    .frame(minHeight: 52)
                }

                // 02 / PHOTOGRAPHY
                EditorialSettingsSection(number: "02", englishTitle: "PHOTOGRAPHY", accessibilityTitle: "摄影设置") {
                    NavigationLink {
                        InspirationModeSettingsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "灵感模式",
                            subtitle: inspirationChangeNotice,
                            trailingValue: preferredInspirationMode.title,
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("灵感模式，当前为\(preferredInspirationMode.title)")

                    SettingsDivider()

                    SettingsToggleRow(
                        title: "按下快门前确认",
                        isOn: $shutterWarning
                    )

                    SettingsDivider()

                    NavigationLink {
                        DevelopmentSettingsView()
                    } label: {
                        SettingsNavigationRow(
                            title: "显影",
                            trailingValue: delayReveal ? formattedRevealTime : "即时",
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        PaperSettingsView()
                    } label: {
                        SettingsNavigationRow(
                            title: "胶片与相纸",
                            trailingValue: paperSummary,
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        MomentArchiveSettingsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "瞬间档案",
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                }

                // 03 / BETWEEN US
                EditorialSettingsSection(number: "03", englishTitle: "BETWEEN US", accessibilityTitle: "彼此") {
                    NavigationLink {
                        BetweenUsEntryView(coordinator: togetherCoordinator)
                    } label: {
                        SettingsNavigationRow(
                            title: "拍摄伙伴",
                            subtitle: togetherCoordinator.isPaired || togetherCoordinator.relationshipState == .invitationPending
                                ? nil
                                : "与另一个人，分享每天的一次快门。",
                            trailingValue: partnerSummary,
                            symbol: "chevron.right"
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
                    }
                }

                // 04 / ARCHIVE
                EditorialSettingsSection(number: "04", englishTitle: "ARCHIVE", accessibilityTitle: "存档") {
                    SettingsToggleRow(title: "导出时保存到相册", isOn: $saveToLibrary)

                    SettingsDivider()

                    NavigationLink {
                        StorageSettingsView(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "存储管理",
                            trailingValue: viewModel?.storageDescription ?? "正在计算…",
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                }

                // 05 / INFORMATION
                EditorialSettingsSection(number: "05", englishTitle: "INFORMATION", accessibilityTitle: "信息") {
                    NavigationLink {
                        PrivacyAndPermissionsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "隐私与权限",
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        AboutLuminousScreen()
                    } label: {
                        SettingsNavigationRow(
                            title: "关于灵光",
                            trailingValue: appVersionText,
                            symbol: "chevron.right"
                        )
                    }
                    .buttonStyle(.plain)
                }

                #if DEBUG
                // 06 / DEVELOPER
                EditorialSettingsSection(number: "06", englishTitle: "DEVELOPER", accessibilityTitle: "开发者工具") {
                    NavigationLink {
                        DeveloperSettingsView()
                    } label: {
                        SettingsNavigationRow(
                            title: "开发者工具",
                            trailingValue: "Debug",
                            symbol: "chevron.right"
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
        .task {
            viewModel?.refreshInspiration()
            await viewModel?.refreshStorage()
        }
    }

    private var sanitizedNickname: String? {
        DisplayNameResolver.sanitizeNickname(togetherCoordinator.userProfile.nickname)
    }

    private var profileSummary: String {
        sanitizedNickname ?? "未设置"
    }

    private var preferredInspirationMode: InspirationMode {
        viewModel?.preferredMode ?? viewModel?.todayMode ?? .serendipity
    }

    private var inspirationChangeNotice: String? {
        guard let vm = viewModel, vm.todayMode != vm.preferredMode else { return nil }
        return "今日仍为\(vm.todayMode.title)，明日起生效。"
    }

    private var paperSummary: String {
        guard autoPaperEnabled else { return "仅原生" }
        return AutoPaperTemplateID(rawValue: autoPaperTemplateId)?.title ?? AutoPaperTemplateID.classic.title
    }

    private var partnerSummary: String {
        if togetherCoordinator.isPaired {
            return togetherCoordinator.partnerDisplayInitial
        }
        if togetherCoordinator.relationshipState == .invitationPending {
            return "等待加入"
        }
        return "未连接"
    }

    private var appVersionText: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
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
                    title: "隐私与权限"
                )

                SettingsDivider(subtle: false)

                VStack(alignment: .leading, spacing: 0) {
                    privacyItem(
                        title: "个人作品",
                        status: "仅本机",
                        description: "单人摄影作品默认保存在当前设备的本机目录与数据库中。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "共同摄影",
                        status: "按需同步",
                        description: "开启共同摄影后，相关照片的加密副本及必要的拍摄信息将通过服务器同步给你的拍摄伙伴，并支持通过 Apple APNs 发送进度通知。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "相机权限",
                        status: viewModel?.cameraPermissionStatus ?? "检查中…",
                        description: "用于取景与拍摄。权限拒绝或相机未就绪时不会消耗当天快门。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "相册权限",
                        status: viewModel?.photoLibraryPermissionStatus ?? "检查中…",
                        description: "用于将作品保存到系统相册，不读取已有相册内容。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "通知权限",
                        status: viewModel?.notificationPermissionStatus ?? "检查中…",
                        description: "用于显影完成提醒及已启用的共同摄影相关通知。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "位置权限",
                        status: viewModel?.locationPermissionStatus ?? "检查中…",
                        description: "用于你主动开启的光照、天气及位置记录，不申请后台持续定位。默认不保存精确经纬度。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "天气与地理编码",
                        status: "按需请求",
                        description: "开启天气或城市记录后，仅在拍摄瞬间调用 Apple WeatherKit 与系统地理编码以获取天气和城市名。"
                    )
                    SettingsDivider()
                    privacyItem(
                        title: "信息共享",
                        status: "自主管理",
                        description: "你可以在拍摄伙伴设置中管理允许共享的信息。"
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

                SettingsValueRow(title: "版本", value: "Version \(appVersion) (Build \(appBuild))")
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

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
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
                    subtitle: "记录按下快门那一刻的环境与设备状态。"
                )

                EditorialSettingsSection(number: "01", englishTitle: "CAMERA", accessibilityTitle: "相机与姿态") {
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
                }

                EditorialSettingsSection(number: "02", englishTitle: "LIGHT & SKY", accessibilityTitle: "光照与天空") {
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
                }

                EditorialSettingsSection(number: "03", englishTitle: "LOCATION", accessibilityTitle: "位置") {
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

                EditorialSettingsSection(number: "04", englishTitle: "MANAGEMENT", accessibilityTitle: "档案管理") {
                    NavigationLink {
                        PrivacyAndPermissionsScreen(viewModel: viewModel)
                    } label: {
                        SettingsNavigationRow(
                            title: "位置权限",
                            trailingValue: viewModel?.locationPermissionStatus ?? "检查中…",
                            symbol: "chevron.right"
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
                    title: "外观"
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

struct ProfileSettingsView: View {
    @ObservedObject var coordinator: TogetherCoordinator
    @State private var showingNicknameSheet = false
    @State private var showingBirthdaySheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "PROFILE / LUMINOUS",
                    title: "个人资料"
                )

                EditorialSettingsSection(number: "01", englishTitle: "IDENTITY", accessibilityTitle: "个人身份") {
                    Button {
                        showingNicknameSheet = true
                    } label: {
                        SettingsNavigationRow(
                            title: "昵称",
                            trailingValue: DisplayNameResolver.profileDisplayName(coordinator.userProfile.nickname),
                            symbol: "chevron.right",
                            trailingValueIsSecondary: DisplayNameResolver.sanitizeNickname(coordinator.userProfile.nickname) == nil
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
                                year: coordinator.userProfile.birthdayYear,
                                month: coordinator.userProfile.birthdayMonth,
                                day: coordinator.userProfile.birthdayDay
                            ),
                            symbol: "chevron.right",
                            trailingValueIsSecondary: !coordinator.userProfile.hasBirthday
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .sheet(isPresented: $showingNicknameSheet) {
            NicknameEditorSheet(initialNickname: coordinator.userProfile.nickname) { newNick in
                Task {
                    await coordinator.updateProfile(
                        nickname: newNick,
                        birthdayYear: coordinator.userProfile.birthdayYear,
                        birthdayMonth: coordinator.userProfile.birthdayMonth,
                        birthdayDay: coordinator.userProfile.birthdayDay,
                        shareBirthday: coordinator.userProfile.shareBirthday
                    )
                }
            }
        }
        .sheet(isPresented: $showingBirthdaySheet) {
            BirthdayPickerSheet(
                initialYear: coordinator.userProfile.birthdayYear,
                initialMonth: coordinator.userProfile.birthdayMonth,
                initialDay: coordinator.userProfile.birthdayDay,
                initialShare: coordinator.userProfile.shareBirthday,
                isPaired: coordinator.isPaired
            ) { year, month, day, share in
                Task {
                    await coordinator.updateProfile(
                        nickname: coordinator.userProfile.nickname,
                        birthdayYear: year,
                        birthdayMonth: month,
                        birthdayDay: day,
                        shareBirthday: share
                    )
                }
            }
        }
    }
}

struct DevelopmentSettingsView: View {
    @AppStorage("delayReveal") private var delayReveal = false
    @AppStorage("revealHour") private var revealHour = 20
    @AppStorage("revealMinute") private var revealMinute = 0
    @AppStorage("notifyReveal") private var notifyReveal = false
    @AppStorage("instantDevelopAnimation") private var instantDevelopAnimation = true
    @AppStorage("seasonalDevelopmentMode") private var seasonalDevelopmentModeRaw = SeasonalDevelopmentMode.natural.rawValue
    @State private var showingTimePicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "DEVELOPMENT / LUMINOUS",
                    title: "显影"
                )

                EditorialSettingsSection(number: "01", englishTitle: "REVEAL", accessibilityTitle: "显影方式") {
                    SettingsSelectionRow(
                        title: "即时显影",
                        selected: !delayReveal
                    ) {
                        delayReveal = false
                    }

                    SettingsDivider()

                    SettingsSelectionRow(
                        title: "延迟显影",
                        selected: delayReveal
                    ) {
                        delayReveal = true
                    }

                    if delayReveal {
                        SettingsDivider()

                        Button {
                            showingTimePicker = true
                        } label: {
                            SettingsNavigationRow(
                                title: "显影时间",
                                subtitle: "晚于设定时间拍摄的作品将立即显影。",
                                trailingValue: String(format: "%02d:%02d", revealHour, revealMinute),
                                symbol: "chevron.right",
                                isMonospacedValue: true
                            )
                        }
                        .buttonStyle(.plain)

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
                }

                EditorialSettingsSection(number: "02", englishTitle: "FILM DEVELOPMENT", accessibilityTitle: "胶片显影") {
                    SettingsToggleRow(
                        title: "相纸显影动画",
                        subtitle: "模拟即时相纸逐渐显影的过程（适用于 Classic 600）。",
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
                }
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
    }
}

struct PaperSettingsView: View {
    @AppStorage(AutoPaperPreferences.enabledKey) private var autoPaperEnabled = false
    @AppStorage(AutoPaperPreferences.templateKey) private var autoPaperTemplateId = AutoPaperTemplateID.classic.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "FILM & PAPER",
                    title: "胶片与相纸"
                )

                EditorialSettingsSection(number: "01", englishTitle: "AUTO PAPER", accessibilityTitle: "自动相纸") {
                    SettingsToggleRow(
                        title: "自动添加相纸",
                        subtitle: "为没有原生相纸的胶片保留一圈留白。",
                        isOn: $autoPaperEnabled
                    )
                }

                if autoPaperEnabled {
                    EditorialSettingsSection(number: "02", englishTitle: "TEMPLATE", accessibilityTitle: "相纸模板") {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(AutoPaperTemplateID.allCases) { tpl in
                                let isSelected = autoPaperTemplateId == tpl.rawValue
                                Button {
                                    autoPaperTemplateId = tpl.rawValue
                                } label: {
                                    VStack(spacing: 8) {
                                        AutoPaperMiniPreview(template: tpl, isSelected: isSelected)
                                        VStack(spacing: 2) {
                                            Text(tpl.title)
                                                .font(.subheadline.weight(isSelected ? .medium : .regular))
                                                .foregroundStyle(LuminousTheme.ink)
                                            Text(paperChineseName(tpl))
                                                .font(.caption)
                                                .foregroundStyle(LuminousTheme.muted)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(tpl.title)，\(paperChineseName(tpl))")
                                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }

                Text("拍立得与半格摄影保留原生相纸。\n已拍摄的作品不受影响。")
                    .font(.footnote)
                    .foregroundStyle(LuminousTheme.muted)
                    .lineSpacing(4)
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
    }

    private func paperChineseName(_ tpl: AutoPaperTemplateID) -> String {
        switch tpl {
        case .classic: "经典"
        case .minimal: "极简"
        case .gallery: "画廊"
        }
    }
}

private struct AutoPaperMiniPreview: View {
    let template: AutoPaperTemplateID
    let isSelected: Bool

    private var ratios: (top: CGFloat, side: CGFloat, bottom: CGFloat, hex: String) {
        switch template {
        case .classic: (0.04, 0.04, 0.14, "#F7F4ED")
        case .minimal: (0.025, 0.025, 0.025, "#F9F8F3")
        case .gallery: (0.08, 0.08, 0.10, "#FAF9F5")
        }
    }

    var body: some View {
        let r = ratios
        let baseEdge: CGFloat = 76
        let topPad = max(2, baseEdge * r.top * 1.45)
        let sidePad = max(2, baseEdge * r.side * 1.45)
        let bottomPad = max(2, baseEdge * r.bottom * 1.45)
        let paperColor = Color.themeHex(r.hex) ?? Color(red: 0.97, green: 0.96, blue: 0.93)

        ZStack {
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        Color(red: 0.72, green: 0.77, blue: 0.73),
                        Color(red: 0.85, green: 0.82, blue: 0.75),
                        Color(red: 0.44, green: 0.50, blue: 0.43)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .aspectRatio(1.0, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    Circle()
                        .fill(Color(red: 0.95, green: 0.91, blue: 0.80).opacity(0.65))
                        .frame(width: 14, height: 14)
                        .offset(x: 10, y: -22)
                }
            }
            .padding(.top, topPad)
            .padding(.horizontal, sidePad)
            .padding(.bottom, bottomPad)
            .background(paperColor)
            .overlay(
                Rectangle()
                    .strokeBorder(
                        isSelected ? LuminousTheme.forest : LuminousTheme.divider.opacity(0.75),
                        lineWidth: isSelected ? 1.5 : 0.6
                    )
            )
        }
        .frame(height: 106, alignment: .center)
    }
}

struct StorageSettingsView: View {
    var viewModel: SettingsViewModel?
    @State private var showingClearCacheConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "STORAGE / LUMINOUS",
                    title: "存储管理"
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(viewModel?.storageDescription ?? "正在计算…")
                        .font(.system(size: 32, weight: .regular, design: .serif).monospacedDigit())
                        .foregroundStyle(LuminousTheme.ink)
                    Text("已使用本机空间")
                        .font(.footnote)
                        .foregroundStyle(LuminousTheme.muted)
                }

                EditorialSettingsSection(number: "01", englishTitle: "CACHE", accessibilityTitle: "缓存清理") {
                    let cacheBytes = viewModel?.exportCacheBytes ?? 0
                    let cacheLabel = cacheBytes == 0
                        ? "无需清理"
                        : ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file)
                    SettingsValueRow(title: "导出缓存", value: cacheLabel)

                    SettingsDivider()

                    SettingsActionRow(
                        title: "清理导出缓存",
                        subtitle: cacheBytes == 0 ? "当前没有可清理的导出缓存。" : (viewModel?.cacheStatusMessage ?? "清理缓存不会删除已保存的作品。"),
                        symbol: cacheBytes == 0 ? nil : "chevron.right"
                    ) {
                        if cacheBytes > 0 {
                            showingClearCacheConfirm = true
                        }
                    }
                    .opacity(cacheBytes == 0 ? 0.55 : 1.0)
                    .disabled(cacheBytes == 0)
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
        .task {
            await viewModel?.refreshStorage()
        }
        .alert("清理导出缓存", isPresented: $showingClearCacheConfirm) {
            Button("取消", role: .cancel) {}
            Button("清理") {
                Task { await viewModel?.clearExportCache() }
            }
        } message: {
            Text("清理缓存不会删除已保存的作品、原始照片或快门记录。")
        }
    }
}

#if DEBUG
struct DeveloperSettingsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LuminousSpacing.extraLarge) {
                EditorialPageHeader(
                    eyebrow: "DEVELOPER / DEBUG",
                    title: "开发者工具"
                )

                EditorialSettingsSection(number: "01", englishTitle: "IMAGING", accessibilityTitle: "影像调试") {
                    NavigationLink {
                        FilmLabView()
                    } label: {
                        SettingsNavigationRow(title: "Film Lab 胶片实验室", symbol: "chevron.right")
                    }
                    .buttonStyle(.plain)

                    SettingsDivider()

                    NavigationLink {
                        ChromaDebugPreviewView()
                    } label: {
                        SettingsNavigationRow(title: "CHROMA 色彩分析预览", symbol: "chevron.right")
                    }
                    .buttonStyle(.plain)
                }

                EditorialSettingsSection(number: "02", englishTitle: "NETWORK", accessibilityTitle: "网络与服务器") {
                    NavigationLink {
                        ServerConnectionView()
                    } label: {
                        SettingsNavigationRow(title: "服务器连接", symbol: "chevron.right")
                    }
                    .buttonStyle(.plain)
                }

                EditorialSettingsSection(number: "03", englishTitle: "TOGETHER", accessibilityTitle: "双人调试") {
                    NavigationLink {
                        PairingDebugView()
                    } label: {
                        SettingsNavigationRow(title: "设备身份与双人绑定", symbol: "chevron.right")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.large)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .editorialNavigationBarHidden()
    }
}
#endif
