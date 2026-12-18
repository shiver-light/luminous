//
//  LuminousApp.swift
//  Luminous
//
//  Created by raymond on 2026/12/8.
//

import SwiftUI
import SwiftData

@MainActor @main
struct LuminousApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var appearanceStore = AppearanceStore.shared
    @State private var prologueCoordinator = PrologueCoordinator.shared
    let sharedModelContainer: ModelContainer?
    let inspirationViewModel: InspirationViewModel?
    let cameraViewModel: CameraViewModel?
    let libraryViewModel: LibraryViewModel?
    let settingsViewModel: SettingsViewModel?

    init() {
        let schema = Schema([
            Item.self,
            DailyPrompt.self,
            ShutterRecord.self,
            Artwork.self,
            AcrossTimeWorkRecord.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            sharedModelContainer = container
            let storage = try? PhotoStorageService()
            let promptService = PromptService(context: container.mainContext)
            inspirationViewModel = InspirationViewModel(
                service: promptService,
                gate: ShutterGate(container: container),
                artworks: ArtworkRepository(context: container.mainContext), storage: storage
            )
            if let storage {
                MainActor.assumeIsolated {
                    TogetherCoordinator.shared.attachPersistence(container: container, storage: storage)
                }
                cameraViewModel = CameraViewModel(container: container, camera: CameraService(), storage: storage,
                                                  inspiration: promptService)
                libraryViewModel = LibraryViewModel(container: container, storage: storage, inspiration: promptService)
                settingsViewModel = SettingsViewModel(storage: storage, inspiration: promptService)
            } else {
                cameraViewModel = nil
                libraryViewModel = nil
                settingsViewModel = nil
            }
        } catch {
            sharedModelContainer = nil
            inspirationViewModel = nil
            cameraViewModel = nil
            libraryViewModel = nil
            settingsViewModel = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if ThemeScreenshotOptions.showsTimeExceptionGallery {
                #if DEBUG
                TimeExceptionGalleryScreen()
                    .environment(appearanceStore)
                #else
                EmptyView()
                #endif
            } else if ThemeScreenshotOptions.showsSpecial {
                ThemeScreenshotScreen(themeType: nil, special: true)
            } else if let themeType = ThemeScreenshotOptions.selectedType {
                ThemeScreenshotScreen(themeType: themeType)
            } else if ThemeScreenshotOptions.showsChoice {
                ThemeScreenshotScreen(themeType: nil)
            } else if let sharedModelContainer, let inspirationViewModel {
                ZStack {
                    ContentView(viewModel: inspirationViewModel, cameraViewModel: cameraViewModel,
                                libraryViewModel: libraryViewModel, settingsViewModel: settingsViewModel)
                        .modelContainer(sharedModelContainer)
                        .environment(appearanceStore)

                    PassthroughPartnerBannerHost(
                        coordinator: TogetherCoordinator.shared,
                        appearanceStore: appearanceStore
                    )
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)

                    if prologueCoordinator.state != .hidden {
                        PrologueView(appearance: appearanceStore.current) {
                            prologueCoordinator.markDismissed()
                        }
                        .zIndex(999)
                    }
                }
                .preferredColorScheme(appearanceStore.current.preferredColorScheme)
                .onAppear {
                    prologueCoordinator.evaluateOnLaunch(todayKey: DayKeyProvider().key(for: Date()))
                }
            } else {
                ContentUnavailableView("本地数据暂时无法读取", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("请保留 App 数据，稍后重试或联系支持。卸载 App 可能删除本机照片。"))
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await TogetherCoordinator.shared.refreshOnForeground() }
            }
        }
    }
}

private enum ThemeScreenshotOptions {
    static var showsTimeExceptionGallery: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-timeExceptionGallery")
        #else
        false
        #endif
    }

    static var selectedType: ThemeType? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-themePreviewType"), arguments.indices.contains(index + 1) else { return nil }
        return ThemeType(rawValue: arguments[index + 1])
        #else
        return nil
        #endif
    }

    static var showsChoice: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-themeChoicePreview")
        #else
        return false
        #endif
    }

    static var showsSpecial: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-themeSpecialPreview")
        #else
        return false
        #endif
    }
}
