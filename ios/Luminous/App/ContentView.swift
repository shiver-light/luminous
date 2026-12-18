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
    @Environment(AppearanceStore.self) private var appearanceStore
    @State private var selection = 0
    @State private var calendarNavigation = CalendarMonthNavigation()
    @State private var showingDebugMenu = false
    @State private var timeExceptionSelection: TimeExceptionSelection?
    @State private var activeTimeExceptionEntry: TimeExceptionResolvedEntry?
    @State private var showingDebugConfirmation = false
    @State private var debugAction: DebugEasterEggAction = .shutter
    private let refreshTimer = Timer.publish(every: 4, on: .main, in: .common).autoconnect()
    @State private var lastAdaptivePollAt: Date = .distantPast

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { InspirationScreen(viewModel: viewModel, libraryViewModel: libraryViewModel, settingsViewModel: settingsViewModel,
                                                 onOpenCamera: { selection = viewModel?.shutterState == nil ? 1 : 2 })
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0))
                .safeAreaInset(edge: .bottom, spacing: 0) { floatingBar } }
                .tabItem { Label("灵光", systemImage: "sparkles") }.tag(0)
                .toolbar(.hidden, for: .tabBar)
            NavigationStack { CameraView(viewModel: cameraViewModel, theme: viewModel?.prompt,
                                       mode: viewModel?.mode ?? .serendipity,
                                       onReturn: { selection = 0 })
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0)) }
                .tabItem { Label("快门", systemImage: "camera") }.tag(1)
                .toolbar(.hidden, for: .tabBar)
            NavigationStack { CalendarScreen(viewModel: libraryViewModel, navigation: $calendarNavigation,
                                             showingDebugMenu: $showingDebugMenu,
                                             onTimeExceptionUnlocked: { entry in
                                                 activeTimeExceptionEntry = entry
                                                 timeExceptionSelection = TimeExceptionTextResolver.resolveSelection(entry: entry)
                                                 withAnimation(.easeOut(duration: 0.25)) { showingDebugMenu = true }
                                             })
                .toolbar(.hidden, for: .tabBar)
                .background(NativeTabBarHider().frame(width: 0, height: 0))
                .safeAreaInset(edge: .bottom, spacing: 0) { floatingBar } }
                .tabItem { Label("时光", systemImage: "calendar") }.tag(2)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(LuminousTheme.forest)
        .toolbar(.hidden, for: .tabBar)
        .overlay {
            if showingDebugMenu, let timeExceptionSelection {
                TimeExceptionLetter(reduceMotion: UIAccessibility.isReduceMotionEnabled,
                                    selection: timeExceptionSelection,
                                    appearance: appearanceStore.current) {
                    chooseDebugAction(.shutter)
                } onReselect: {
                    chooseDebugAction(.inspiration)
                } onDismiss: {
                    activeTimeExceptionEntry = nil
                    dismissDebugMenu()
                }
                .zIndex(100)
            }
        }
        .alert(debugAction.title, isPresented: $showingDebugConfirmation) {
            Button(debugAction == .shutter ? "确认重置今日快门" : "确认重抽今日灵感", role: .destructive) {
                confirmTimeExceptionAction()
            }
            Button("取消", role: .cancel) { activeTimeExceptionEntry = nil }
        } message: {
            Text(debugAction.message)
        }
        .onChange(of: selection) { _, newSelection in
            #if DEBUG
            CameraDebugTrace.record("tab selected=\(newSelection)")
            #endif
            Task {
                await refreshStatus()
                if let route = PushNotificationManager.shared.pendingDeepLinkRoute {
                    handlePushRoute(route)
                    PushNotificationManager.shared.pendingDeepLinkRoute = nil
                }
            }
        }
        .onChange(of: PushNotificationManager.shared.pendingDeepLinkRoute) { _, route in
            guard let route else { return }
            handlePushRoute(route)
            PushNotificationManager.shared.pendingDeepLinkRoute = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { showingDebugMenu = false }
            if phase == .active {
                Task {
                    await refreshStatus()
                    if selection == 1 { await cameraViewModel?.prepare() }
                }
            }
            if phase == .background { cameraViewModel?.camera.stop() }
        }
        .onReceive(refreshTimer) { now in
            guard scenePhase == .active else { return }
            let interval = TogetherCoordinator.shared.recommendedPollIntervalSeconds(now: now)
            if interval > 0 && now.timeIntervalSince(lastAdaptivePollAt) >= interval {
                lastAdaptivePollAt = now
                Task {
                    await TogetherCoordinator.shared.refreshTogetherProgress()
                    await libraryViewModel?.refresh(visibleMonth: calendarNavigation.selectedDate)
                    await viewModel?.refresh()
                    if selection == 1, cameraViewModel?.todayState == .pendingReveal {
                        await cameraViewModel?.prepare()
                    }
                }
            }
        }
    }

    private var floatingBar: some View {
        FloatingTabBar(selection: $selection) { tag in
            if tag == 2 { calendarNavigation.returnToCurrentMonth() }
        }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.bottom, LuminousSpacing.small)
            .frame(maxWidth: .infinity)
    }

    @MainActor private func handlePushRoute(_ route: PushRoute) {
        let coordinator = TogetherCoordinator.shared
        switch route {
        case .partner(let pairingId):
            if let pairingId, let currentId = coordinator.pairingStatus?.pairingId, pairingId != currentId {
                return
            }
            selection = 0
        case .prompt(let sessionId, _), .promptSelect(let sessionId, _), .home(let sessionId, _):
            if let sessionId, let currentSession = coordinator.togetherSession?.sessionId, sessionId != currentSession {
                selection = 0
                return
            }
            selection = 0
        case .artwork(let dayKey, _, _), .letter(_, let dayKey):
            selection = 2
            if let dayKey {
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                formatter.locale = Locale(identifier: "en_US_POSIX")
                if let date = formatter.date(from: dayKey) {
                    let comps = Calendar.current.dateComponents([.year, .month], from: date)
                    if let y = comps.year, let m = comps.month {
                        _ = calendarNavigation.selectYear(y)
                        _ = calendarNavigation.selectMonth(m)
                    }
                }
            }
        }
    }

    @MainActor private func refreshStatus() async {
        calendarNavigation.syncWithClock()
        if TogetherCoordinator.shared.isPaired || TogetherCoordinator.shared.relationshipState == .invitationPending {
            lastAdaptivePollAt = Date()
            await TogetherCoordinator.shared.refreshOnForeground()
        }
        await libraryViewModel?.refresh(visibleMonth: calendarNavigation.selectedDate)
        await viewModel?.refresh()
    }

    @MainActor private func dismissDebugMenu() {
        withAnimation(.easeOut(duration: 0.22)) { showingDebugMenu = false }
    }

    @MainActor private func chooseDebugAction(_ action: DebugEasterEggAction) {
        dismissDebugMenu()
        debugAction = action
        showingDebugConfirmation = true
    }

    @MainActor private func confirmTimeExceptionAction() {
        let entry = activeTimeExceptionEntry
        let eggId = entry?.primaryEggId ?? TimeExceptionSpecialDate.all[0].id
        let todayKey = DayKeyProvider().key(for: Date())
        let userId = TimeExceptionUsageStore.shared.resolvedUserId(
            authenticatedUserId: TogetherCoordinator.shared.cachedUserId
        )
        let opId = UUID().uuidString.lowercased()
        let actionKind: TimeExceptionAction = (debugAction == .shutter) ? .resetShutter : .reselectInspiration
        guard TimeExceptionUsageStore.shared.beginUsage(
            eggId: eggId,
            eggIds: entry?.eggIds,
            dateKey: entry?.dateKey,
            dayKey: todayKey,
            userId: userId,
            operationId: opId,
            action: actionKind
        ) else {
            activeTimeExceptionEntry = nil
            return
        }
        let chosenAction = debugAction
        Task {
            let succeeded: Bool
            switch chosenAction {
            case .shutter: succeeded = await libraryViewModel?.resetTodayForDebug() == true
            case .inspiration: succeeded = await libraryViewModel?.resetTodayThemeForDebug() == true
            }
            if succeeded {
                TimeExceptionUsageStore.shared.commitUsage(operationId: opId)
                #if DEBUG
                CameraDebugTrace.record("content debug reset callback")
                #endif
                cameraViewModel?.invalidateAfterDebugReset()
                await refreshStatus()
                if selection == 1 { await cameraViewModel?.prepare() }
            } else {
                TimeExceptionUsageStore.shared.cancelUsage(operationId: opId)
            }
            activeTimeExceptionEntry = nil
        }
    }
}

@MainActor
private struct InspirationScreen: View {
    var viewModel: InspirationViewModel?
    var libraryViewModel: LibraryViewModel?
    var settingsViewModel: SettingsViewModel?
    let onOpenCamera: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppearanceStore.self) private var appearanceStore
    @ScaledMetric(relativeTo: .largeTitle) private var daySize: CGFloat = 78
    @ScaledMetric(relativeTo: .title) private var promptSize: CGFloat = 30
    @ScaledMetric(relativeTo: .title2) private var revealedTitleSize: CGFloat = 26
    @State private var candidateToConfirm: PhotoPrompt?
    @State private var pairedCandidateToConfirm: PairedPrompt?
    @State private var showFormatSheet = false
    @State private var showBetweenUsSheet = false
    @State private var showFinalizeUnfinishedConfirm = false
    @State private var navigateToTodayDetail = false
    @ObservedObject private var togetherCoordinator = TogetherCoordinator.shared

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            let isCaptured = viewModel?.isStatusKnown == true && viewModel?.shutterState != nil
            let contentWidth = max(geometry.size.width - LuminousSpacing.large * 2, 1)
            let maxPhotoHeight = max(240, geometry.size.height * (compact ? 0.48 : 0.56))

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                        .padding(.bottom, compact || isCaptured ? LuminousSpacing.small : LuminousSpacing.large)

                    dateHeader(compact: compact, isCaptured: isCaptured)

                    if !isCaptured, todayTimeMarksCount > 0 {
                        HStack {
                            Spacer()
                            TimeMarksView(count: todayTimeMarksCount)
                        }
                        .padding(.top, 4)
                    }

                    Rectangle()
                        .fill(LuminousTheme.divider)
                        .frame(height: 1)
                        .padding(.top, LuminousSpacing.small)
                        .padding(.bottom, compact ? LuminousSpacing.small : LuminousSpacing.medium)

                    if viewModel?.isStatusKnown == true, viewModel?.shutterState == .revealed {
                        revealedContent(contentWidth: contentWidth, maxPhotoHeight: maxPhotoHeight)
                    } else if viewModel?.isStatusKnown == true, viewModel?.shutterState == .pendingReveal {
                        pendingRevealContent(compact: compact, contentWidth: contentWidth, maxPhotoHeight: maxPhotoHeight)
                    } else {
                        preCaptureOrFallbackContent(compact: compact, contentWidth: contentWidth, maxPhotoHeight: maxPhotoHeight)
                    }

                    if let error = viewModel?.errorMessage {
                        Text(error)
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(.red)
                            .padding(.top, LuminousSpacing.small)
                    }
                }
                .padding(.horizontal, LuminousSpacing.large)
                .padding(.top, compact ? LuminousSpacing.small : LuminousSpacing.medium)
                .padding(.bottom, LuminousSpacing.floatingBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: viewModel?.shutterState)
            }
        }
        .background(LuminousTheme.paper)
        .task { await viewModel?.refresh() }
        .navigationDestination(isPresented: $navigateToTodayDetail) {
            PhotoDetailView(
                dayKey: viewModel?.todayKey ?? "",
                viewModel: libraryViewModel,
                initialTarget: todayDetailTarget
            ) {
                PhotoEditorScreen(viewModel: libraryViewModel)
            }
        }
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
                            if togetherCoordinator.isPaired && togetherCoordinator.isTogetherScope {
                                Task { await togetherCoordinator.confirmFirstWins(choiceId: candidate.id) }
                            } else {
                                Task { await viewModel?.confirm(candidateID: candidate.id) }
                            }
                            candidateToConfirm = nil
                        }
                    }
                }
            }
        }
        .sheet(item: $pairedCandidateToConfirm) { candidate in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: LuminousSpacing.medium) {
                        PairedPromptArtwork(prompt: candidate, size: .full)
                            .frame(height: 180)
                            .frame(maxWidth: .infinity)
                            .background(LuminousTheme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                        Text(candidate.englishTitle)
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(LuminousTheme.muted)
                        Text(candidate.title)
                            .font(.system(size: promptSize, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousTheme.ink)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("01 · \(candidate.firstPrompt)")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.ink)
                            Text("02 · \(candidate.secondPrompt)")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.muted)
                        }
                        .padding(.top, 4)
                    }
                    .padding(LuminousSpacing.large)
                }
                .background(LuminousTheme.paper)
                .navigationTitle("确认跨日灵光")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("继续看看") { pairedCandidateToConfirm = nil }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("确认选定") {
                            if togetherCoordinator.isPaired && togetherCoordinator.isTogetherScope {
                                Task { await togetherCoordinator.confirmFirstWins(choiceId: candidate.id) }
                            } else {
                                Task { await viewModel?.confirmPairedCandidate(id: candidate.id) }
                            }
                            pairedCandidateToConfirm = nil
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showFormatSheet) {
            let together = TogetherCoordinator.shared
            CaptureFormatSheet(
                selectedFormat: viewModel?.captureFormat ?? .single,
                isFormatLocked: (viewModel?.isFormatLocked ?? false) || (together.isPaired && together.isCaptureFormatLocked),
                hasUnfinishedWork: viewModel?.activeAcrossTimeWork != nil,
                onSelect: { format in
                    Task { await viewModel?.selectCaptureFormat(format) }
                    showFormatSheet = false
                },
                onFinalizeUnfinished: viewModel?.activeAcrossTimeWork != nil ? {
                    showFormatSheet = false
                    showFinalizeUnfinishedConfirm = true
                } : nil,
                isPaired: together.isPaired,
                isTogetherScope: together.isPaired,
                selectedTogetherMode: together.effectiveCaptureFormat,
                selectedTogetherSchedule: .sameDay,
                onSelectTogetherScope: { _ in },
                onSelectTogetherMode: { mode in
                    together.selectCaptureMode(mode)
                    showFormatSheet = false
                },
                onSelectTogetherSchedule: { _ in
                    showFormatSheet = false
                },
                onInvitePartner: {
                    showFormatSheet = false
                    showBetweenUsSheet = true
                }
            )
            .presentationDetents([.medium])
            .onChange(of: together.isCaptureFormatLocked) { _, locked in
                if locked { showFormatSheet = false }
            }
        }
        .sheet(isPresented: $showBetweenUsSheet) {
            NavigationStack {
                BetweenUsEntryView(coordinator: TogetherCoordinator.shared)
            }
        }
        .confirmationDialog("保留这一张？", isPresented: $showFinalizeUnfinishedConfirm) {
            Button("保留为单幅") {
                Task { await viewModel?.finalizeUnfinishedAsSingle() }
            }
            Button("继续等待", role: .cancel) {}
        } message: {
            Text("结束当前跨日拍摄后，已拍下的第一张作品会保留为单幅作品。")
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: "\(togetherCoordinator.isPaired)-\(togetherCoordinator.togetherSession?.sessionId ?? "")-\(togetherCoordinator.togetherSession?.status ?? "")") {
            guard togetherCoordinator.isPaired else { return }
            if togetherCoordinator.togetherSession == nil {
                await togetherCoordinator.loadOrCreateDayContext()
            }
            while !Task.isCancelled {
                let ts = togetherCoordinator.togetherSession
                let format = ts?.confirmedCaptureFormat ?? ts?.captureFormat ?? ""
                let needsComposition = (format == "halfFrame" || format == "doubleExposure")
                let isComposedOrNotNeeded = !needsComposition || (togetherCoordinator.composedManifest?.dayKey == ts?.sessionDate)
                let isDone = ts?.status == "completed" &&
                    (togetherCoordinator.partnerPhotoData != nil || togetherCoordinator.sessionPhotos.isEmpty) &&
                    isComposedOrNotNeeded
                let delaySeconds: Double = if ts?.selectionLockedAt == nil {
                    4.0
                } else if isDone {
                    6.0
                } else {
                    8.0
                }
                try? await Task.sleep(for: .seconds(delaySeconds))
                if Task.isCancelled { break }
                await togetherCoordinator.loadOrCreateDayContext()
            }
        }
        .onChange(of: togetherCoordinator.composedManifest?.composedOriginalName) { _, _ in
            Task {
                await viewModel?.refresh()
                await libraryViewModel?.refresh(visibleMonth: Date())
            }
        }
        .onChange(of: togetherCoordinator.togetherSession?.revision) { _, _ in
            Task {
                await viewModel?.refresh()
                await libraryViewModel?.refresh(visibleMonth: Date())
            }
        }
        .onChange(of: togetherCoordinator.lastArtworkRestoreToken) { _, _ in
            Task {
                await viewModel?.refresh()
                await libraryViewModel?.refresh(visibleMonth: Date())
            }
        }
    }

    private var todayTimeMarksCount: Int {
        guard TimeExceptionPolicy.shouldShowTimeMarks else { return 0 }
        _ = TimeExceptionUsageStore.shared.usageRevision
        let todayKey = viewModel?.todayKey ?? DayKeyProvider().key(for: Date())
        let userId = TimeExceptionUsageStore.shared.resolvedUserId(
            authenticatedUserId: togetherCoordinator.cachedUserId
        )
        return TimeExceptionUsageStore.shared.usedCount(dayKey: todayKey, userId: userId)
    }

    private var topBar: some View {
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
    }

    private func dateHeader(compact: Bool, isCaptured: Bool) -> some View {
        let scale: CGFloat = isCaptured ? (compact ? 0.56 : 0.65) : (compact ? 0.85 : 1.0)
        return HStack(alignment: .lastTextBaseline, spacing: LuminousSpacing.medium) {
            Text(dayNumber)
                .font(.system(size: daySize * scale, weight: .light, design: .serif))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .foregroundStyle(LuminousTheme.ink)
            VStack(alignment: .leading, spacing: LuminousSpacing.unit) {
                Text(englishMonth).lineLimit(1).minimumScaleFactor(0.7)
                Text(englishWeekday).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(LuminousTypography.supporting)
            .foregroundStyle(LuminousTheme.muted)
            .padding(.bottom, isCaptured ? 4 : LuminousSpacing.small)
        }
    }

    @ViewBuilder
    private func revealedContent(contentWidth: CGFloat, maxPhotoHeight: CGFloat) -> some View {
        Text("TODAY'S FRAME / 今日作品")
            .font(.system(size: 11, weight: .medium))
            .tracking(1.2)
            .foregroundStyle(LuminousTheme.muted)
            .padding(.bottom, LuminousSpacing.medium)

        let todayTimeMarksCount = self.todayTimeMarksCount
        let samePromptTogetherSession: TogetherSessionPayload? = {
            guard togetherCoordinator.isPaired,
                  let ts = togetherCoordinator.togetherSession,
                  TogetherCaptureMode.resolve(confirmed: ts.confirmedCaptureFormat, fallback: ts.captureFormat) == .samePrompt else {
                return nil
            }
            return ts
        }()
        let partnerRenderedImage: UIImage? = {
            guard let ts = samePromptTogetherSession else {
                return nil
            }
            let snapshot = TogetherProgressResolver.resolve(
                session: ts,
                myUserId: togetherCoordinator.cachedUserId,
                myName: togetherCoordinator.displayName,
                partnerName: togetherCoordinator.partnerDisplayInitial,
                localShutterConsumed: viewModel?.shutterState != nil,
                shutterRecord: togetherCoordinator.shutterSyncRecord,
                pendingOps: togetherCoordinator.pendingOps,
                syncTasks: togetherCoordinator.syncTasks,
                sessionPhotos: togetherCoordinator.sessionPhotos,
                partnerPhotoAvailable: togetherCoordinator.partnerPhotoData != nil,
                myChromaHex: viewModel?.todayChroma?.representativeHex,
                partnerChromaHex: nil,
                isStale: togetherCoordinator.lastSyncFailed
            )
            let partnerAllowed = togetherCoordinator.sessionPhotos.first(where: {
                $0.uploaderUserId != togetherCoordinator.cachedUserId
            })?.downloadAllowed == true
            guard snapshot.isRevealed,
                  partnerAllowed,
                  let pData = togetherCoordinator.partnerDisplayData ?? togetherCoordinator.partnerPhotoData else {
                return nil
            }
            return UIImage(data: pData)
        }()
        let partnerShotInSamePrompt: Bool = {
            guard let ts = samePromptTogetherSession,
                  let myId = togetherCoordinator.cachedUserId else { return false }
            return (ts.userAId == myId) ? (ts.userBShotAt != nil) : (ts.userAShotAt != nil)
        }()

        if let data = viewModel?.todayImage, let image = UIImage(data: data) {
            if samePromptTogetherSession != nil && (partnerRenderedImage != nil || partnerShotInSamePrompt) {
                VStack(spacing: LuminousSpacing.small) {
                    TabView(selection: $samePromptPage) {
                        Button {
                            todayDetailTarget = .mine
                            navigateToTodayDetail = true
                        } label: {
                            AdaptiveRevealedPhotoView(
                                image: image,
                                availableWidth: contentWidth,
                                maxHeight: maxPhotoHeight,
                                timeMarksCount: todayTimeMarksCount
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("点击进入作品详情")
                        .tag(0)

                        Group {
                            if let partnerRenderedImage {
                                Button {
                                    todayDetailTarget = .partner
                                    navigateToTodayDetail = true
                                } label: {
                                    AdaptiveRevealedPhotoView(
                                        image: partnerRenderedImage,
                                        availableWidth: contentWidth,
                                        maxHeight: maxPhotoHeight,
                                        timeMarksCount: 0
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(.isButton)
                                .accessibilityHint("点击进入作品详情")
                            } else {
                                TodayPhotoStage(
                                    state: .pendingReveal,
                                    statusKnown: true,
                                    imageData: nil,
                                    revealAt: nil
                                )
                                .frame(height: min(max(contentWidth * 0.68, 200), 260))
                            }
                        }
                        .tag(1)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: maxPhotoHeight)

                    HStack(spacing: 14) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { samePromptPage = 0 }
                        } label: {
                            Text("01 / ME")
                                .font(.system(size: 11, weight: samePromptPage == 0 ? .medium : .regular, design: .monospaced))
                                .tracking(1.0)
                                .foregroundStyle(samePromptPage == 0 ? LuminousTheme.ink : LuminousTheme.muted)
                        }
                        .buttonStyle(.plain)

                        Text("·")
                            .font(.caption)
                            .foregroundStyle(LuminousTheme.divider)

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { samePromptPage = 1 }
                        } label: {
                            Text("02 / YOU")
                                .font(.system(size: 11, weight: samePromptPage == 1 ? .medium : .regular, design: .monospaced))
                                .tracking(1.0)
                                .foregroundStyle(samePromptPage == 1 ? LuminousTheme.ink : LuminousTheme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            } else {
                Button {
                    todayDetailTarget = .mine
                    navigateToTodayDetail = true
                } label: {
                    AdaptiveRevealedPhotoView(
                        image: image,
                        availableWidth: contentWidth,
                        maxHeight: maxPhotoHeight,
                        timeMarksCount: todayTimeMarksCount
                    )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("点击进入作品详情")
            }
        } else {
            TodayPhotoStage(
                state: .revealed,
                statusKnown: true,
                imageData: nil,
                revealAt: viewModel?.revealAt
            )
            .frame(height: 220)
            .overlay(alignment: .bottomTrailing) {
                TimeMarksView(count: todayTimeMarksCount)
                    .padding(.trailing, 14)
                    .padding(.bottom, 10)
            }
        }

        Button {
            todayDetailTarget = (samePromptPage == 1 && partnerRenderedImage != nil) ? .partner : .mine
            navigateToTodayDetail = true
        } label: {
            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 10) {
                        compactThemeSwatch
                        Text(artworkTitle)
                            .font(.system(size: revealedTitleSize, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        Text(artworkAnnotation)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(LuminousTheme.muted)
                        ChromaMicroSwatch(signature: viewModel?.todayChroma)
                    }
                }
                Spacer(minLength: LuminousSpacing.small)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
        .accessibilityLabel("查看今日作品详情，\(artworkTitle)")

        Rectangle()
            .fill(LuminousTheme.divider)
            .frame(height: 0.8)
            .padding(.vertical, LuminousSpacing.medium)

        Text("今天的世界，已被收藏。")
            .font(LuminousTypography.supporting)
            .foregroundStyle(LuminousTheme.muted)

        togetherPostCaptureCard(availableWidth: contentWidth, maxHeight: maxPhotoHeight)
    }

    @ViewBuilder
    private func pendingRevealContent(compact: Bool, contentWidth: CGFloat, maxPhotoHeight: CGFloat) -> some View {
        Text("PENDING REVEAL / 等待显影")
            .font(.system(size: 11, weight: .medium))
            .tracking(1.2)
            .foregroundStyle(LuminousTheme.muted)
            .padding(.bottom, LuminousSpacing.medium)

        let todayTimeMarksCount = self.todayTimeMarksCount

        TodayPhotoStage(
            state: .pendingReveal,
            statusKnown: true,
            imageData: nil,
            revealAt: viewModel?.revealAt
        )
        .frame(height: min(max(contentWidth * (compact ? 0.56 : 0.68), 200), 260))
        .overlay(alignment: .bottomTrailing) {
            TimeMarksView(
                count: todayTimeMarksCount,
                color: LuminousTheme.ink
            )
            .padding(.trailing, 14)
            .padding(.bottom, 10)
        }

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                compactThemeSwatch
                Text(artworkTitle)
                    .font(.system(size: revealedTitleSize, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(artworkAnnotation)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(LuminousTheme.muted)
        }
        .padding(.top, 14)

        Rectangle()
            .fill(LuminousTheme.divider)
            .frame(height: 0.8)
            .padding(.vertical, LuminousSpacing.medium)

        HStack(alignment: .center, spacing: LuminousSpacing.medium) {
            Text(viewModel?.statusText ?? "今日快门已使用，等待显影")
                .font(LuminousTypography.supporting)
                .foregroundStyle(LuminousTheme.muted)
            Spacer(minLength: LuminousSpacing.small)
            Button(action: onOpenCamera) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(LuminousTheme.ink)
                    .frame(width: 44, height: 44, alignment: .trailing)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看摄影日历")
        }

        togetherPostCaptureCard(availableWidth: contentWidth, maxHeight: maxPhotoHeight)
    }

    @State private var showTogetherDetailSheet = false
    @State private var samePromptPage: Int = 0
    @State private var todayDetailTarget: ArtworkPresentationTarget = .mine

    @ViewBuilder
    private func togetherPostCaptureCard(availableWidth: CGFloat, maxHeight: CGFloat) -> some View {
        if togetherCoordinator.isPaired,
           let ts = togetherCoordinator.togetherSession,
           (togetherCoordinator.isTogetherScope || ts.userAShotAt != nil || ts.userBShotAt != nil || togetherCoordinator.partnerPhotoData != nil) {
            let snapshot = TogetherProgressResolver.resolve(
                session: ts,
                myUserId: togetherCoordinator.cachedUserId,
                myName: togetherCoordinator.displayName,
                partnerName: togetherCoordinator.partnerDisplayInitial,
                localShutterConsumed: viewModel?.shutterState != nil,
                shutterRecord: togetherCoordinator.shutterSyncRecord,
                pendingOps: togetherCoordinator.pendingOps,
                syncTasks: togetherCoordinator.syncTasks,
                sessionPhotos: togetherCoordinator.sessionPhotos,
                partnerPhotoAvailable: togetherCoordinator.partnerPhotoData != nil,
                myChromaHex: viewModel?.todayChroma?.representativeHex,
                partnerChromaHex: nil,
                isStale: togetherCoordinator.lastSyncFailed
            )
            VStack(alignment: .leading, spacing: 8) {
                TogetherStatusDotsView(
                    leftInitial: snapshot.myName,
                    rightInitial: snapshot.partnerName,
                    leftProgress: snapshot.myProgress,
                    rightProgress: snapshot.partnerProgress,
                    leftChromaHex: snapshot.myChromaHex,
                    rightChromaHex: snapshot.partnerChromaHex,
                    accentColor: LuminousTheme.forest,
                    onTap: { showTogetherDetailSheet = true }
                )
                let resolvedMode = TogetherCaptureMode.resolve(confirmed: ts.confirmedCaptureFormat, fallback: ts.captureFormat)
                let isComposedMode = (resolvedMode?.isComposedFormat == true)
                    && togetherCoordinator.composedManifest?.dayKey == ts.sessionDate
                let isSamePromptRevealedHome = (resolvedMode == .samePrompt)
                    && viewModel?.shutterState == .revealed
                if !isComposedMode,
                   !isSamePromptRevealedHome,
                   snapshot.isRevealed,
                   let partnerData = togetherCoordinator.partnerDisplayData ?? togetherCoordinator.partnerPhotoData,
                   let partnerImage = UIImage(data: partnerData) {
                    AdaptiveRevealedPhotoView(
                        image: partnerImage,
                        availableWidth: availableWidth,
                        maxHeight: maxHeight,
                        timeMarksCount: 0
                    )
                    .padding(.top, 4)
                } else if !isSamePromptRevealedHome || !snapshot.isRevealed, let hint = snapshot.statusHint {
                    Text(hint)
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.muted)
                }
            }
            .padding(.top, 10)
            .sheet(isPresented: $showTogetherDetailSheet) {
                let formatTitle = togetherCoordinator.effectiveCaptureFormat.title
                let promptTitle = ts.myResolvedPrompt?.promptTitle ?? viewModel?.prompt?.title ?? "今日灵光"
                TogetherDetailSheetView(
                    promptTitle: promptTitle,
                    captureFormatTitle: formatTitle,
                    snapshot: snapshot,
                    myRoleText: ts.myResolvedPrompt?.hint,
                    partnerRoleText: nil
                )
            }
        }
    }

    @ViewBuilder
    private func preCaptureOrFallbackContent(compact: Bool, contentWidth: CGFloat, maxPhotoHeight: CGFloat) -> some View {
        let isBotanical = appearanceStore.current == .botanical
        let isDarkroom = appearanceStore.current == .darkroom
        let currentFormat = viewModel?.captureFormat ?? .single
        let isTogetherActive = togetherCoordinator.isPaired && togetherCoordinator.isTogetherScope
        HStack {
            Text(
                isTogetherActive
                    ? "BETWEEN US · \(togetherCoordinator.effectiveCaptureFormat.englishTitle)"
                    : (currentFormat.isAcrossTime ? "\(currentFormat.englishName) · 跨日灵光" : "今日灵光")
            )
            .font(LuminousTypography.eyebrow)
            .foregroundStyle(isDarkroom ? LuminousTheme.forest : LuminousTheme.muted)
            Spacer()
            Button {
                if isTogetherActive && togetherCoordinator.isCaptureFormatLocked {
                    togetherCoordinator.statusBanner = "今日摄影形式已确定。"
                } else {
                    showFormatSheet = true
                }
            } label: {
                let effectiveTogetherMode = togetherCoordinator.effectiveCaptureFormat
                let pillTitle = isTogetherActive
                    ? (effectiveTogetherMode == .samePrompt ? "单幅" : effectiveTogetherMode.title)
                    : currentFormat.chineseName
                HStack(spacing: 5) {
                    CaptureFormatIcon(
                        format: isTogetherActive
                            ? (effectiveTogetherMode == .twoHalves ? .halfFrame : (effectiveTogetherMode == .doubleExposure ? .doubleExposure : .single))
                            : currentFormat,
                        size: 13,
                        color: (isTogetherActive || currentFormat.isAcrossTime) ? LuminousTheme.forest : LuminousTheme.muted
                    )
                    Text(pillTitle)
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle((isTogetherActive || currentFormat.isAcrossTime) ? LuminousTheme.forest : LuminousTheme.muted)
                    if isTogetherActive && togetherCoordinator.isCaptureFormatLocked {
                        Image(systemName: "lock")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(LuminousTheme.muted)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(LuminousTheme.surface.opacity(0.65), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, LuminousSpacing.small)

        if isTogetherActive {
            VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                if let ts = togetherCoordinator.togetherSession,
                   let assignment = togetherCoordinator.currentAssignment() {
                    let promptPresentation = CapturePromptResolver.resolve(
                        togetherSession: ts,
                        isPaired: true,
                        isTogetherScope: true,
                        myUserId: togetherCoordinator.cachedUserId,
                        personalMode: nil,
                        personalPrompt: nil,
                        acrossTimeWork: nil,
                        dayKey: ts.sessionDate
                    )
                    if let resolved = ts.myResolvedPrompt {
                        if let paired = Self.resolvePairedPrompt(from: resolved, format: togetherCoordinator.effectiveCaptureFormat) {
                            PairedPromptArtwork(prompt: paired, size: .full)
                                .frame(height: compact ? 130 : 165)
                                .frame(maxWidth: .infinity)
                                .background(LuminousTheme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
                            Text(paired.englishTitle)
                                .font(LuminousTypography.eyebrow)
                                .foregroundStyle(LuminousTheme.muted)
                            Text(paired.title)
                                .font(.system(size: promptSize, weight: .regular, design: .serif))
                                .foregroundStyle(LuminousTheme.ink)
                            togetherDualAssignmentRow(
                                assignmentIndex: promptPresentation.assignmentIndex,
                                firstText: paired.firstPrompt,
                                secondText: paired.secondPrompt,
                                firstColorHex: nil,
                                secondColorHex: nil,
                                isColorPair: false
                            )
                        } else {
                            let theme = Self.resolvePhotoPrompt(from: resolved)
                            if isBotanical {
                                InspirationThemeView(theme: theme, size: .full)
                                    .padding(LuminousSpacing.large)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 20))
                            } else {
                                InspirationThemeView(theme: theme, size: .full)
                            }
                            if promptPresentation.isDualPrompt || promptPresentation.isColorPair {
                                let idx = promptPresentation.assignmentIndex
                                let firstText = (idx == 0 ? promptPresentation.myPrompt : promptPresentation.partnerPrompt)
                                    ?? resolved.firstPrompt
                                    ?? ""
                                let secondText = (idx == 1 ? promptPresentation.myPrompt : promptPresentation.partnerPrompt)
                                    ?? resolved.secondPrompt
                                    ?? ""
                                let firstColor = (idx == 0 ? promptPresentation.myColorHex : promptPresentation.partnerColorHex)
                                    ?? theme.visual?.colors?.first
                                let secondColor = (idx == 1 ? promptPresentation.myColorHex : promptPresentation.partnerColorHex)
                                    ?? theme.visual?.colors?.dropFirst().first
                                togetherDualAssignmentRow(
                                    assignmentIndex: idx,
                                    firstText: firstText,
                                    secondText: secondText,
                                    firstColorHex: firstColor,
                                    secondColorHex: secondColor,
                                    isColorPair: promptPresentation.isColorPair
                                )
                            }
                        }
                    } else {
                        if !assignment.englishTitle.isEmpty {
                            Text(assignment.englishTitle)
                                .font(LuminousTypography.eyebrow)
                                .foregroundStyle(LuminousTheme.muted)
                        }
                        Text(assignment.fullTitle)
                            .font(.system(size: promptSize, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousTheme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if togetherCoordinator.captureSchedule == .acrossDays {
                        let step = (ts.userAShotAt != nil || ts.userBShotAt != nil) ? "02 / 02" : "01 / 02"
                        let dayMsg = assignment.myScheduledDay == "TODAY" ? "今天，由你记录。" : "等待下一束光。"
                        Text("\(step) · \(dayMsg)")
                            .font(LuminousTypography.supporting)
                            .foregroundStyle(LuminousTheme.forest)
                    }
                    let snapshot = TogetherProgressResolver.resolve(
                        session: ts,
                        myUserId: togetherCoordinator.cachedUserId,
                        myName: togetherCoordinator.displayName,
                        partnerName: togetherCoordinator.partnerDisplayInitial,
                        localShutterConsumed: viewModel?.shutterState != nil,
                        shutterRecord: togetherCoordinator.shutterSyncRecord,
                        pendingOps: togetherCoordinator.pendingOps,
                        syncTasks: togetherCoordinator.syncTasks,
                        sessionPhotos: togetherCoordinator.sessionPhotos,
                        partnerPhotoAvailable: togetherCoordinator.partnerPhotoData != nil,
                        myChromaHex: viewModel?.todayChroma?.representativeHex,
                        partnerChromaHex: nil,
                        isStale: togetherCoordinator.lastSyncFailed
                    )
                    TogetherStatusDotsView(
                        leftInitial: snapshot.myName,
                        rightInitial: snapshot.partnerName,
                        leftProgress: snapshot.myProgress,
                        rightProgress: snapshot.partnerProgress,
                        leftChromaHex: snapshot.myChromaHex,
                        rightChromaHex: snapshot.partnerChromaHex,
                        accentColor: LuminousTheme.forest,
                        onTap: { showTogetherDetailSheet = true }
                    )
                    .padding(.top, 4)
                    if snapshot.isRevealed,
                       let partnerData = togetherCoordinator.partnerDisplayData ?? togetherCoordinator.partnerPhotoData,
                       let partnerImage = UIImage(data: partnerData) {
                        AdaptiveRevealedPhotoView(
                            image: partnerImage,
                            availableWidth: contentWidth,
                            maxHeight: maxPhotoHeight,
                            timeMarksCount: 0
                        )
                        .padding(.top, 8)
                    } else if let hint = snapshot.statusHint {
                        Text(hint)
                            .font(LuminousTypography.supporting)
                            .foregroundStyle(LuminousTheme.muted)
                            .padding(.top, 4)
                    }
                } else if let ts = togetherCoordinator.togetherSession,
                          let candidates = ts.myCandidates, !candidates.isEmpty {
                    Text("选择今日共同灵感")
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.muted)
                    Text("先确认先生效，选定灵感时将同时确定摄影形式。")
                        .font(.caption)
                        .foregroundStyle(LuminousTheme.tertiary)
                    ForEach(candidates) { cand in
                        if let paired = Self.resolvePairedPrompt(from: cand, format: togetherCoordinator.effectiveCaptureFormat) {
                            Button { pairedCandidateToConfirm = paired } label: {
                                HStack(spacing: LuminousSpacing.medium) {
                                    PairedPromptArtwork(prompt: paired, size: .compact)
                                        .frame(width: 72, height: 72)
                                        .background(LuminousTheme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(paired.title)
                                            .font(.system(size: 19, weight: .regular, design: .serif))
                                            .foregroundStyle(LuminousTheme.ink)
                                        Text("01 \(paired.firstPrompt)  ·  02 \(paired.secondPrompt)")
                                            .font(LuminousTypography.supporting)
                                            .foregroundStyle(LuminousTheme.muted)
                                    }
                                    Spacer(minLength: 4)
                                }
                                .padding(LuminousSpacing.small)
                                .background(isBotanical ? LuminousTheme.surface : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                            .disabled(togetherCoordinator.isBusy)
                        } else {
                            let resolved = Self.resolvePhotoPrompt(from: cand)
                            Button { candidateToConfirm = resolved } label: {
                                if isBotanical {
                                    InspirationThemeView(theme: resolved, size: .compact)
                                        .padding(LuminousSpacing.medium)
                                        .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                                } else {
                                    InspirationThemeView(theme: resolved, size: .compact)
                                        .overlay(alignment: .bottom) { LuminousTheme.divider.frame(height: 1) }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(togetherCoordinator.isBusy)
                            .accessibilityLabel("预览并选择，\(resolved.themeType.chineseName)主题，\(resolved.title)")
                        }
                    }
                } else {
                    Button {
                        Task { await togetherCoordinator.loadOrCreateDayContext() }
                    } label: {
                        Text("点击加载今日共同灵感")
                            .font(.system(size: promptSize, weight: .regular, design: .serif))
                            .foregroundStyle(LuminousTheme.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let work = viewModel?.activeAcrossTimeWork {
            VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                let stepLabel = work.state == .readyForSecond ? "02/02" : "01/02"
                Text("\(work.format.englishName) · \(stepLabel)")
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.forest)

                if let paired = work.pairedPromptSnapshot {
                    Text(paired.title)
                        .font(.system(size: promptSize, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                    HStack(spacing: 12) {
                        Text("01 · \(paired.firstPrompt)")
                            .font(LuminousTypography.supporting)
                            .foregroundStyle(LuminousTheme.muted)
                        Text("02 · \(paired.secondPrompt)")
                            .font(LuminousTypography.supporting)
                            .foregroundStyle(work.state == .readyForSecond ? LuminousTheme.ink : LuminousTheme.muted)
                    }
                    if work.format == .doubleExposure {
                        PairedPromptArtwork(prompt: paired, size: .full)
                            .frame(height: 150)
                            .frame(maxWidth: .infinity)
                            .background(LuminousTheme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 16))
                            .padding(.top, 4)
                    }
                } else {
                    Text(work.format == .halfFrame ? "半格 · 自由拍摄" : "双曝 · 自由拍摄")
                        .font(.system(size: promptSize, weight: .regular, design: .serif))
                        .foregroundStyle(LuminousTheme.ink)
                }

                if work.format == .halfFrame, let hfData = viewModel?.unfinishedHalfFrameImage {
                    TodayPhotoStage(
                        state: .revealed,
                        statusKnown: true,
                        imageData: hfData,
                        revealAt: nil
                    )
                    .frame(height: min(max(contentWidth * (compact ? 0.56 : 0.66), 200), 260))
                    .padding(.top, 4)
                }

                Text(work.state == .readyForSecond
                     ? (work.format == .halfFrame ? "明天，另一半。等待第二格。" : "第一重光已留存，等待下一次曝光。")
                     : (work.format == .halfFrame ? "第一格已留存，明日可拍摄另一半。" : "FIRST EXPOSURE · 01/02 · 等待下一次光。"))
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
                    .padding(.top, 2)
            }
        } else if currentFormat.isAcrossTime,
                  viewModel?.mode == .choice,
                  viewModel?.pairedSelection?.confirmed == false,
                  let pairedCandidates = viewModel?.pairedSelection?.candidates,
                  !pairedCandidates.isEmpty {
            VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                Text("选择今日跨日灵光")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
                ForEach(pairedCandidates, id: \.id) { candidate in
                    Button { pairedCandidateToConfirm = candidate } label: {
                        HStack(spacing: LuminousSpacing.medium) {
                            PairedPromptArtwork(prompt: candidate, size: .compact)
                                .frame(width: 72, height: 72)
                                .background(LuminousTheme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(candidate.title)
                                    .font(.system(size: 19, weight: .regular, design: .serif))
                                    .foregroundStyle(LuminousTheme.ink)
                                Text("01 \(candidate.firstPrompt)  ·  02 \(candidate.secondPrompt)")
                                    .font(LuminousTypography.supporting)
                                    .foregroundStyle(LuminousTheme.muted)
                            }
                            Spacer(minLength: 4)
                        }
                        .padding(LuminousSpacing.small)
                        .background(isBotanical ? LuminousTheme.surface : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if currentFormat.isAcrossTime, let paired = viewModel?.pairedSelection?.selected {
            VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                PairedPromptArtwork(prompt: paired, size: .full)
                    .frame(height: compact ? 130 : 165)
                    .frame(maxWidth: .infinity)
                    .background(LuminousTheme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
                Text(paired.englishTitle)
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(LuminousTheme.muted)
                Text(paired.title)
                    .font(.system(size: promptSize, weight: .regular, design: .serif))
                    .foregroundStyle(LuminousTheme.ink)
                Text("01 · \(paired.firstPrompt)    02 · \(paired.secondPrompt)")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
            }
        } else if viewModel?.mode == .choice, viewModel?.prompt == nil,
           let candidates = viewModel?.candidates, !candidates.isEmpty {
            VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                Text("选择今日灵光")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.muted)
                ForEach(candidates, id: \.id) { candidate in
                    Button { candidateToConfirm = candidate } label: {
                        if isBotanical {
                            InspirationThemeView(theme: candidate, size: .compact)
                                .padding(LuminousSpacing.medium)
                                .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                        } else {
                            InspirationThemeView(theme: candidate, size: .compact)
                                .overlay(alignment: .bottom) { LuminousTheme.divider.frame(height: 1) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预览并选择，\(candidate.themeType.chineseName)主题，\(candidate.title)")
                }
            }
        } else if let theme = viewModel?.prompt {
            if isBotanical && viewModel?.shutterState == nil {
                InspirationThemeView(theme: theme, size: .full)
                    .padding(LuminousSpacing.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 20))
            } else {
                InspirationThemeView(theme: theme,
                                     size: viewModel?.shutterState == nil ? .full : .detail)
            }
        } else {
            let freestyleBody = VStack(alignment: .leading, spacing: 0) {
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
            if isBotanical {
                freestyleBody
                    .padding(LuminousSpacing.large)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LuminousTheme.moss, in: RoundedRectangle(cornerRadius: 20))
            } else {
                freestyleBody
            }
        }

        if showsPhotoStage {
            TodayPhotoStage(
                state: viewModel?.shutterState,
                statusKnown: viewModel?.isStatusKnown == true,
                imageData: viewModel?.todayImage,
                revealAt: viewModel?.revealAt
            )
            .frame(height: min(max(contentWidth * (compact ? 0.61 : 0.76), compact ? 210 : 240),
                               compact ? 240 : 300))
            .padding(.top, compact ? LuminousSpacing.small : LuminousSpacing.medium)
        }

        if isBotanical && viewModel?.shutterState == nil {
            HStack(spacing: LuminousSpacing.small) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("SHUTTER")
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(LuminousTheme.muted)
                    Text(viewModel?.isStatusKnown == true ? (viewModel?.statusText ?? "") : "读取中")
                        .font(LuminousTypography.supporting)
                        .foregroundStyle(LuminousTheme.ink)
                }
                .padding(LuminousSpacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LuminousTheme.surface, in: RoundedRectangle(cornerRadius: 18))

                Button(action: onOpenCamera) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CAMERA")
                                .font(LuminousTypography.eyebrow)
                                .foregroundStyle(LuminousTheme.onPrimary.opacity(0.78))
                            Text("前往拍摄")
                                .font(LuminousTypography.supporting)
                                .foregroundStyle(LuminousTheme.onPrimary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(LuminousTheme.onPrimary)
                    }
                    .padding(LuminousSpacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LuminousTheme.forest, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(viewModel?.isStatusKnown != true)
                .accessibilityLabel("前往快门页面")
            }
            .padding(.top, LuminousSpacing.medium)
        } else {
            HStack(alignment: .center, spacing: LuminousSpacing.medium) {
                Text(viewModel?.isStatusKnown == true ? (viewModel?.statusText ?? "") : "今日快门状态读取中")
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(LuminousTheme.ink)
                Spacer(minLength: LuminousSpacing.small)
                if viewModel?.shutterState == nil {
                    Button(action: onOpenCamera) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(isDarkroom ? LuminousTheme.forest : LuminousTheme.onPrimary)
                            .frame(width: 52, height: 52)
                            .background(isDarkroom ? LuminousTheme.surface : LuminousTheme.forest, in: Circle())
                            .overlay(
                                Circle().strokeBorder(
                                    isDarkroom ? LuminousTheme.forest : .clear,
                                    lineWidth: isDarkroom ? 1 : 0
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel?.isStatusKnown != true)
                    .accessibilityLabel("前往快门页面")
                } else {
                    Button(action: onOpenCamera) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(LuminousTheme.ink)
                            .frame(width: 44, height: 44, alignment: .trailing)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel?.isStatusKnown != true)
                    .accessibilityLabel("查看摄影日历")
                }
            }
            .padding(.top, LuminousSpacing.medium)
        }
    }

    @ViewBuilder
    private var compactThemeSwatch: some View {
        if viewModel?.mode != .freestyle,
           let theme = viewModel?.prompt,
           (theme.themeType == .color || theme.themeType == .colorPair),
           let colors = theme.visual?.colors, !colors.isEmpty {
            HStack(spacing: 3) {
                ForEach(Array(colors.prefix(2).enumerated()), id: \.offset) { _, hex in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(hex))
                        .frame(width: 14, height: 14)
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(LuminousTheme.divider, lineWidth: 0.5))
                }
            }
            .accessibilityHidden(true)
        }
    }

    @MainActor private var artworkTitle: String {
        if let ctx = viewModel?.todayCaptureContext, !ctx.promptTitle.isEmpty {
            return ctx.promptTitle
        }
        if viewModel?.mode == .freestyle {
            return "无题"
        }
        return viewModel?.prompt?.title ?? "今日作品"
    }

    @MainActor private var artworkAnnotation: String {
        let timeStr = (viewModel?.todayCapturedAt ?? viewModel?.todayDate)
            .map { $0.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)) }
        let typeLabel: String
        if let ctx = viewModel?.todayCaptureContext {
            if ctx.scope == "together" {
                let eng = ctx.englishTitle ?? ""
                typeLabel = eng.isEmpty ? "BETWEEN US" : "BETWEEN US / \(eng)"
            } else if ctx.inspirationMode == InspirationMode.freestyle.rawValue {
                typeLabel = "UNTITLED"
            } else if let type = viewModel?.prompt?.themeType {
                typeLabel = "\(type.chineseName) / \(type.englishName)"
            } else {
                typeLabel = viewModel?.mode.title ?? "随机灵感"
            }
        } else if viewModel?.mode == .freestyle {
            typeLabel = "UNTITLED"
        } else if let type = viewModel?.prompt?.themeType {
            typeLabel = "\(type.chineseName) / \(type.englishName)"
        } else {
            typeLabel = viewModel?.mode.title ?? "随机灵感"
        }
        if let timeStr {
            return "\(timeStr) · \(typeLabel)"
        }
        return typeLabel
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

struct DebugEasterEggTapTracker {
    static let triggerKeys: Set<String> = Set(TimeExceptionSpecialDate.all.map(\.dayKey))
    private(set) var count = 0
    private var lastKey: String?

    mutating func register(dayKey: String, isTriggerable: Bool? = nil) -> Bool {
        let allowed = isTriggerable ?? Self.triggerKeys.contains(dayKey)
        guard allowed else { reset(); return false }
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

struct CalendarGridMetrics: Equatable {
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let columnSpacing: CGFloat
    let dateHeaderHeight: CGFloat
    let thumbnailSize: CGFloat

    static func compute(
        containerWidth: CGFloat,
        horizontalPadding: CGFloat = LuminousSpacing.large * 2,
        columnSpacing: CGFloat = LuminousSpacing.unit
    ) -> CalendarGridMetrics {
        let availableWidth = max(containerWidth - horizontalPadding, 200)
        let totalSpacing = columnSpacing * 6
        let cellWidth = floor((availableWidth - totalSpacing) / 7.0)
        let dateHeaderHeight: CGFloat = 15
        let innerPadding: CGFloat = 3
        let cellHeight = max(56, floor(cellWidth * 1.28))
        let maxThumbW = max(20, cellWidth - innerPadding * 2)
        let maxThumbH = max(20, cellHeight - dateHeaderHeight - innerPadding * 2)
        let thumbnailSize = floor(min(maxThumbW, maxThumbH))
        return CalendarGridMetrics(
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            columnSpacing: columnSpacing,
            dateHeaderHeight: dateHeaderHeight,
            thumbnailSize: thumbnailSize
        )
    }
}

private extension InspirationScreen {
    private static let catalogByID: [String: PhotoPrompt] = Dictionary(
        uniqueKeysWithValues: ThemeCatalog.load().map { ($0.id, $0) }
    )

    static func resolvePhotoPrompt(from candidate: TogetherPromptCandidate) -> PhotoPrompt {
        if let hit = catalogByID[candidate.promptId] {
            return hit
        }
        let colors = [candidate.colorHexA, candidate.colorHexB].compactMap { $0 }.filter { !$0.isEmpty }
        let visual = colors.isEmpty ? nil : ThemeVisual(colors: colors)
        return PhotoPrompt(
            id: candidate.promptId,
            title: candidate.promptTitle,
            hint: candidate.hint ?? "",
            type: candidate.promptType,
            englishTitle: candidate.englishTitle,
            visual: visual
        )
    }

    @ViewBuilder
    private func togetherDualAssignmentRow(
        assignmentIndex: Int,
        firstText: String,
        secondText: String,
        firstColorHex: String?,
        secondColorHex: String?,
        isColorPair: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            togetherAssignmentColumn(
                slotLabel: assignmentIndex == 0 ? "01 / ME" : "01 / YOU",
                text: firstText,
                colorHex: isColorPair ? firstColorHex : nil,
                isMe: assignmentIndex == 0
            )
            togetherAssignmentColumn(
                slotLabel: assignmentIndex == 1 ? "02 / ME" : "02 / YOU",
                text: secondText,
                colorHex: isColorPair ? secondColorHex : nil,
                isMe: assignmentIndex == 1
            )
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func togetherAssignmentColumn(
        slotLabel: String,
        text: String,
        colorHex: String?,
        isMe: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let hex = colorHex, let swatch = Color.themeHex(hex) {
                    Circle()
                        .fill(swatch)
                        .frame(width: 11, height: 11)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isMe ? LuminousTheme.ink : LuminousTheme.divider,
                                    lineWidth: isMe ? 1.5 : 0.7
                                )
                        )
                }
                Text(slotLabel)
                    .font(LuminousTypography.eyebrow)
                    .foregroundStyle(isMe ? LuminousTheme.ink : LuminousTheme.muted)
            }
            if !text.isEmpty {
                Text(text)
                    .font(LuminousTypography.supporting)
                    .foregroundStyle(isMe ? LuminousTheme.ink : LuminousTheme.muted)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func resolvePairedPrompt(from candidate: TogetherPromptCandidate, format: TogetherCaptureMode) -> PairedPrompt? {
        guard let p1 = candidate.firstPrompt, !p1.isEmpty,
              let p2 = candidate.secondPrompt, !p2.isEmpty else {
            return nil
        }
        let targetFormat: CaptureFormat = (format == .doubleExposure) ? .doubleExposure : .halfFrame
        let fallbackFormat: CaptureFormat = (targetFormat == .doubleExposure) ? .halfFrame : .doubleExposure
        if let hit = PairedPromptRepository.shared.prompts(for: targetFormat).first(where: { $0.id == candidate.promptId })
            ?? PairedPromptRepository.shared.prompts(for: fallbackFormat).first(where: { $0.id == candidate.promptId }) {
            return hit
        }
        let colors = [candidate.colorHexA, candidate.colorHexB].compactMap { $0 }.filter { !$0.isEmpty }
        return PairedPrompt(
            id: candidate.promptId,
            format: targetFormat.rawValue,
            title: candidate.promptTitle,
            englishTitle: candidate.englishTitle ?? "BETWEEN US",
            firstPrompt: p1,
            secondPrompt: p2,
            visualType: candidate.promptType,
            visualVariant: "split",
            visualSeed: Int(candidate.visualSeed),
            colors: colors.isEmpty ? nil : colors
        )
    }
}

private struct CalendarScreen: View {
    var viewModel: LibraryViewModel?
    @Binding var navigation: CalendarMonthNavigation
    @Binding var showingDebugMenu: Bool
    var onTimeExceptionUnlocked: (TimeExceptionResolvedEntry) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPickerOpen = false
    @State private var isYearGridOpen = false
    @State private var debugTaps = DebugEasterEggTapTracker()
    @State private var shakeKey: String?
    @State private var shakeFeedback: TimeExceptionFeedback?
    @State private var shakeTrigger = 0
    @State private var soundSequence = 0
    @AppStorage("timelineChromaView") private var isChromaMode = false
    @State private var isYearChromaMode = false
    @State private var selectedYearDetailDayKey: String?
    private let pickerColumns = Array(repeating: GridItem(.flexible(), spacing: LuminousSpacing.small), count: 3)
    private var layout: MonthLayout { MonthLayout(containing: navigation.selectedDate, calendar: navigation.calendar) }

    var body: some View {
        GeometryReader { geometry in
            let metrics = CalendarGridMetrics.compute(containerWidth: geometry.size.width)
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

            if isChromaMode {
                HStack(spacing: 16) {
                    Button {
                        isYearChromaMode = false
                    } label: {
                        Text("月度")
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(!isYearChromaMode ? LuminousTheme.ink : LuminousTheme.muted)
                    }
                    .buttonStyle(.plain)
                    Button {
                        isYearChromaMode = true
                        Task { await viewModel?.loadYearChroma(year: navigation.selected.year) }
                    } label: {
                        Text("年度")
                            .font(LuminousTypography.eyebrow)
                            .foregroundStyle(isYearChromaMode ? LuminousTheme.ink : LuminousTheme.muted)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            }

            if isChromaMode && isYearChromaMode {
                YearlyChromaView(
                    year: navigation.selected.year,
                    entries: viewModel?.yearChromaEntries ?? [:],
                    yearlyChroma: viewModel?.yearlyRepresentativeChroma,
                    daysCount: viewModel?.yearlyColorDaysCount ?? 0,
                    todayKey: DayKeyProvider().key(for: navigation.now),
                    onSelectDayKey: { key in
                        selectedYearDetailDayKey = key
                    }
                )
                .padding(.top, 4)
            } else {
                ZStack(alignment: .top) {
                    calendarGrid(metrics: metrics)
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
                if isChromaMode, let monthlyChroma = viewModel?.monthlyRepresentativeChroma,
                   (viewModel?.monthlyColorDaysCount ?? 0) > 0 {
                    VStack(alignment: .leading, spacing: LuminousSpacing.small) {
                        Rectangle()
                            .fill(LuminousTheme.divider)
                            .frame(height: 0.8)
                            .padding(.top, 8)
                        Text("THE COLOR OF \(navigation.selectedDate.formatted(Date.FormatStyle().month(.wide).locale(Locale(identifier: "en_US"))).uppercased())")
                            .font(.system(size: 10.5, weight: .medium))
                            .tracking(1.3)
                            .foregroundStyle(LuminousTheme.muted)
                        ChromaArchiveCard(signature: monthlyChroma)
                        Text("\(viewModel?.monthlyColorDaysCount ?? 0) DAYS IN COLOR")
                            .font(.system(size: 10, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(LuminousTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let error = viewModel?.errorMessage { Text(error).foregroundStyle(.red) }
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, LuminousSpacing.small)
            .padding(.bottom, LuminousSpacing.extraLarge)
            .frame(maxWidth: .infinity)
            }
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
                HStack(spacing: 4) {
                    Button {
                        let action = {
                            isChromaMode.toggle()
                            if !isChromaMode { isYearChromaMode = false }
                        }
                        if reduceMotion {
                            action()
                        } else {
                            withAnimation(.easeInOut(duration: 0.35)) { action() }
                        }
                    } label: {
                        chromaToggleIcon
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isChromaMode ? "切换至照片视图" : "切换至色彩视图")

                    Button("今月") { goToCurrentMonth() }
                        .foregroundStyle(navigation.isCurrentMonth ? LuminousTheme.muted : LuminousTheme.forest)
                        .disabled(navigation.isCurrentMonth)
                        .accessibilityIdentifier("returnToCurrentMonth")
                        .accessibilityHint("返回系统当前年月")
                }
            }
        }
        .navigationDestination(item: $selectedYearDetailDayKey) { key in
            PhotoDetailView(dayKey: key, viewModel: viewModel) {
                PhotoEditorScreen(viewModel: viewModel)
            }
        }
        .task(id: navigation.selected) { await viewModel?.refresh(visibleMonth: navigation.selectedDate) }
        .task { await TimeExceptionSoundPlayer.shared.prepare() }
        .onChange(of: navigation.selected) { _, _ in debugTaps.reset(); clearTimeExceptionFeedback() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { clearTimeExceptionFeedback() }
        }
        .onChange(of: showingDebugMenu) { _, isShowing in
            if !isShowing { clearTimeExceptionFeedback() }
        }
        .onDisappear { clearTimeExceptionFeedback() }
    }

    @MainActor private func calendarGrid(metrics: CalendarGridMetrics) -> some View {
        VStack(spacing: LuminousSpacing.small) {
            HStack(spacing: metrics.columnSpacing) {
                ForEach(0..<7) { index in
                    Text(layout.weekdaySymbols[index])
                        .font(LuminousTypography.eyebrow)
                        .foregroundStyle(.secondary)
                        .frame(width: metrics.cellWidth)
                }
            }
            ForEach(0..<((layout.leadingBlankCount + layout.dayCount + 6) / 7), id: \.self) { week in
                HStack(spacing: metrics.columnSpacing) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = week * 7 + column - layout.leadingBlankCount + 1
                        if (1...layout.dayCount).contains(day) {
                            dayCell(day, metrics: metrics)
                        } else {
                            Color.clear.frame(width: metrics.cellWidth, height: metrics.cellHeight)
                        }
                    }
                }
            }
        }
    }

    @MainActor @ViewBuilder private func dayCell(_ day: Int, metrics: CalendarGridMetrics) -> some View {
        let date = layout.date(for: day)!
        let key = DayKeyProvider().key(for: date)
        let entry = viewModel?.entries[key]
        let cell = VStack(alignment: .leading, spacing: 2) {
            Text("\(day)")
                .font(LuminousTypography.eyebrow.monospacedDigit())
                .foregroundStyle(LuminousTheme.ink)
                .frame(height: metrics.dateHeaderHeight, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.top, 2)

            Group {
                if entry?.state == .revealed, (entry?.thumbnail != nil || entry?.chroma != nil) {
                    ZStack {
                        if let data = entry?.thumbnail, let image = UIImage(data: data) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: metrics.thumbnailSize, height: metrics.thumbnailSize)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                .blur(radius: isChromaMode && !reduceMotion ? 2 : 0)
                                .opacity(isChromaMode ? 0 : 1)
                        }
                        if let chroma = entry?.chroma {
                            Rectangle()
                                .fill(chroma.swiftUIColor)
                                .frame(width: metrics.thumbnailSize, height: metrics.thumbnailSize)
                                .opacity(isChromaMode ? 1 : 0)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isChromaMode)
                    .overlay(alignment: .topTrailing) {
                        if !isChromaMode && entry?.isUnfinishedAcrossTime == true {
                            Circle()
                                .fill(LuminousTheme.filmBrown)
                                .frame(width: 6, height: 6)
                                .padding(2)
                        }
                    }
                } else if entry?.state == .pendingReveal {
                    Image(systemName: "film")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(LuminousTheme.muted)
                } else if entry?.state == .deleted {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(LuminousTheme.muted)
                } else if entry?.state == .failedConsumed {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(LuminousTheme.muted)
                } else if entry == nil && navigation.calendar.isDate(date, inSameDayAs: navigation.now) {
                    Image(systemName: "camera")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(LuminousTheme.muted)
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.bottom, 2)
        }
        .frame(width: metrics.cellWidth, height: metrics.cellHeight)
        .background(RoundedRectangle(cornerRadius: 8).fill(LuminousTheme.moss))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        let together = TogetherCoordinator.shared
        let todayKey = DayKeyProvider().key(for: navigation.now)
        let currentUserId = TimeExceptionUsageStore.shared.resolvedUserId(
            authenticatedUserId: together.cachedUserId
        )
        if let entry = TimeExceptionDateResolver.shared.resolveEntry(
            calendarDayKey: key,
            todayKey: todayKey,
            userId: currentUserId,
            userProfile: together.userProfile,
            partnerProfile: together.partnerProfile,
            pairingId: together.pairingStatus?.pairingId,
            isPaired: together.isPaired
        ), TimeExceptionUsageStore.shared.canUse(
            entry: entry,
            dayKey: todayKey,
            userId: currentUserId
        ) {
            Button {
                registerTimeExceptionTap(dayKey: key, entry: entry)
            } label: {
                cell.modifier(TimeExceptionShake(
                    feedback: shakeKey == key ? shakeFeedback : nil,
                    trigger: shakeKey == key ? shakeTrigger : 0,
                    reduceMotion: reduceMotion
                ))
            }
                .buttonStyle(.plain)
                .frame(width: metrics.cellWidth, height: metrics.cellHeight)
                .contentShape(Rectangle())
                .accessibilityLabel(Text(verbatim: "\(navigation.calendar.component(.year, from: date))年\(navigation.calendar.component(.month, from: date))月\(day)日"))
                .accessibilityValue("已点击\(debugTaps.count)次")
        } else {
            NavigationLink {
                PhotoDetailView(dayKey: key, viewModel: viewModel) {
                    PhotoEditorScreen(viewModel: viewModel)
                }
            } label: { cell }
                .disabled(entry?.state != .revealed || date > navigation.now)
                .accessibilityLabel("\(day) 日，\(statusText(entry?.state))")
        }
    }

    @MainActor private func registerTimeExceptionTap(dayKey: String, entry: TimeExceptionResolvedEntry) {
        guard !showingDebugMenu else { return }
        let todayKey = DayKeyProvider().key(for: navigation.now)
        let userId = TimeExceptionUsageStore.shared.resolvedUserId(
            authenticatedUserId: TogetherCoordinator.shared.cachedUserId
        )
        guard TimeExceptionUsageStore.shared.canUse(entry: entry, dayKey: todayKey, userId: userId) else {
            debugTaps.reset()
            return
        }
        let unlocked = debugTaps.register(dayKey: dayKey, isTriggerable: true)
        let count = unlocked ? 10 : debugTaps.count
        guard let feedback = TimeExceptionFeedback.forTap(count) else { return }
        soundSequence += 1
        let sequence = soundSequence
        Task { await TimeExceptionSoundPlayer.shared.play(feedback.sound, sequence: sequence) }
        TimeExceptionHaptics.play(feedback.haptic)
        if unlocked {
            shakeKey = nil
            shakeFeedback = nil
            shakeTrigger += 1
            onTimeExceptionUnlocked(entry)
        } else if count >= 7 {
            shakeKey = dayKey
            shakeFeedback = feedback
            shakeTrigger += 1
        }
    }

    @MainActor private func clearTimeExceptionFeedback() {
        shakeKey = nil
        shakeFeedback = nil
        shakeTrigger += 1
        Task { await TimeExceptionSoundPlayer.shared.stop() }
    }

    @ViewBuilder
    private var chromaToggleIcon: some View {
        if isChromaMode {
            ZStack {
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(LuminousTheme.ink, lineWidth: 1.3)
                    .frame(width: 18, height: 15)
                Circle()
                    .strokeBorder(LuminousTheme.ink, lineWidth: 1.1)
                    .frame(width: 5, height: 5)
            }
        } else {
            VStack(spacing: 2.5) {
                HStack(spacing: 2.5) {
                    Rectangle().fill(LuminousTheme.ink.opacity(1.0)).frame(width: 7.5, height: 7.5)
                    Rectangle().fill(LuminousTheme.ink.opacity(0.6)).frame(width: 7.5, height: 7.5)
                }
                HStack(spacing: 2.5) {
                    Rectangle().fill(LuminousTheme.ink.opacity(0.4)).frame(width: 7.5, height: 7.5)
                    Rectangle().fill(LuminousTheme.ink.opacity(0.85)).frame(width: 7.5, height: 7.5)
                }
            }
        }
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

struct PhotoEditorScreen: View {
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

#Preview { ContentView(viewModel: nil, cameraViewModel: nil, libraryViewModel: nil, settingsViewModel: nil) }

#Preview("相机状态") { NavigationStack { CameraView(viewModel: nil, theme: nil) } }
#Preview("日历空状态") {
    NavigationStack { CalendarScreen(viewModel: nil, navigation: .constant(CalendarMonthNavigation()), showingDebugMenu: .constant(false)) }
}
