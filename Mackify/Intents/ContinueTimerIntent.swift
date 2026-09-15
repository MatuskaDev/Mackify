//
//  OpenTimerIntent.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents
import SwiftData

/// This intent is triggered when tapping a timer in Spotlight
struct ContinueTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Continue timer"
    static var description = IntentDescription("Continue a recent timer")
    static var openAppWhenRun: Bool = false
    
    static var parameterSummary: some ParameterSummary {
        Summary("Continue \(\.$timer)")
    }

    @Parameter(title: "Timer")
    var timer: RecentTimerEntity
    
    @Dependency
    var appState: AppState

    func perform() async throws -> some IntentResult {
        try await appState.startTimer(description: timer.taskDescription, projectId: timer.projectID, billable: true)
        return .result()
    }
}
