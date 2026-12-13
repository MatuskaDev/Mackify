//
//  RecentTimerQuery.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents
import SwiftData
import OSLog

struct RecentTimerQuery: EntityStringQuery {
    
    @Dependency
    var appState: AppState
    
    func entities(for identifiers: [String]) async throws -> [RecentTimerEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[RecentTimerQuery] Fetching entities with identifiers \(identifiers)")
        // Fetch specific timers by ID
        return try await fetchRecentTimers().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [RecentTimerEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[RecentTimerQuery] Fetching suggested entities")
        // Return all recent timers, most recently used first
        return try await fetchRecentTimers()
    }

    func entities(matching string: String) async throws -> [RecentTimerEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[RecentTimerQuery] Fetching entities matching \(string)")
        // Search timers by description or project name
        let allTimers = try await fetchRecentTimers()

        if string.isEmpty {
            return allTimers
        }

        return allTimers.filter { timer in
            timer.taskDescription.localizedCaseInsensitiveContains(string) ||
            (timer.projectName?.localizedCaseInsensitiveContains(string) ?? false)
        }
    }

    // MARK: - Helper

    @MainActor
    private func fetchRecentTimers() async throws -> [RecentTimerEntity] {
        // Access the shared model container
        guard let context = appState.modelContext else {
            return []
        }

        let descriptor = FetchDescriptor<RecentTimer>(
            sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]
        )

        let timers = try context.fetch(descriptor)

        return timers.map { timer in
            RecentTimerEntity(
                id: timer.id,
                taskDescription: timer.taskDescription,
                projectName: timer.projectName,
                projectColor: timer.projectColor,
                projectID: timer.projectId,
                lastUsedAt: timer.lastUsedAt
            )
        }
    }
}
