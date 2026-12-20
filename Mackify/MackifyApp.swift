//
//  MackifyApp.swift
//  Mackify
//
//  Created by Lukáš Matuška on 14.02.2026.
//

import SwiftUI
import SwiftData
import AppIntents

@main
struct MackifyApp: App {
    
    @State private var appState: AppState

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            TimeEntry.self,
            Project.self,
            RecentTimer.self,
            AppSettings.self,
        ])
        
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    init() {
        let appState = AppState()
        appState.modelContext = sharedModelContainer.mainContext
        _appState = State(initialValue: appState)
        AppDependencyManager.shared.add(dependency: appState)

        Task {
            await appState.start()
        }
    }
    
    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(appState: appState)
                .modelContainer(sharedModelContainer)
        } label: {
            MenuBarItemView(appState: appState)
        }
        .menuBarExtraStyle(.window)
        
        Settings {
            SettingsView(appState: appState)
                .modelContainer(sharedModelContainer)
        }
    }
}
