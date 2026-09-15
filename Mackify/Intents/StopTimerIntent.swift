//
//  StopTimerIntent.swift
//  Mackify
//
//  Created by Lukáš Matuška on 18.02.2026.
//

import AppIntents

struct StopTimerIntent: AppIntent {
    
    static var title: LocalizedStringResource = "Stop Timer"
    static let description = IntentDescription("Stop currently running timer")
    static let openAppWhenRun: Bool = false
    
    @Dependency
    var appState: AppState
    
    func perform() async throws -> some IntentResult {
        try await appState.stopCurrentTimer()
        return .result()
    }
}
