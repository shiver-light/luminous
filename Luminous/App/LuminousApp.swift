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
    let sharedModelContainer: ModelContainer
    let inspirationViewModel: InspirationViewModel
    let cameraViewModel: CameraViewModel?
    let libraryViewModel: LibraryViewModel?
    let settingsViewModel: SettingsViewModel?

    init() {
        let schema = Schema([
            Item.self,
            DailyPrompt.self,
            ShutterRecord.self,
            Artwork.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            sharedModelContainer = container
            inspirationViewModel = InspirationViewModel(service: PromptService(context: container.mainContext), gate: ShutterGate(container: container))
            if let storage = try? PhotoStorageService() {
                cameraViewModel = CameraViewModel(container: container, camera: CameraService(), storage: storage)
                libraryViewModel = LibraryViewModel(container: container, storage: storage)
                settingsViewModel = SettingsViewModel(storage: storage)
            } else {
                cameraViewModel = nil
                libraryViewModel = nil
                settingsViewModel = nil
            }
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: inspirationViewModel, cameraViewModel: cameraViewModel,
                        libraryViewModel: libraryViewModel, settingsViewModel: settingsViewModel)
        }
        .modelContainer(sharedModelContainer)
    }
}
