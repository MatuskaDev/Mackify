//
//  StartTimerIntent.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents
import SwiftData

struct StartTimerIntent: AppIntent {
    
    static var title: LocalizedStringResource = "Start Timer"
    static var description = IntentDescription("Start tracking time on a new task")
    static var openAppWhenRun: Bool = false
    
    static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$taskDescription) in project \(\.$project)")
    }

    @Parameter(title: "Description", description: "What are you working on?")
    var taskDescription: String

    @Parameter(title: "Project", description: "Select a project")
    var project: ProjectEntity
    
    @Dependency
    var appState: AppState

    func perform() async throws -> some IntentResult {
        try await appState.startTimer(description: taskDescription, projectId: project.id, billable: true)
        return .result()
    }
}
