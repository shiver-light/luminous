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

    init() {
        let schema = Schema([
            Item.self,
            DailyPrompt.self,
            ShutterRecord.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            sharedModelContainer = container
            inspirationViewModel = InspirationViewModel(service: PromptService(context: container.mainContext))
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: inspirationViewModel)
        }
        .modelContainer(sharedModelContainer)
    }
}
