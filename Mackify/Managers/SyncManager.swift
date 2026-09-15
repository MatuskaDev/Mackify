//
//  SyncManager.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import SwiftData

final class SyncManager {
    private let appState: AppState
    private let apiClient: ClockifyAPIClientProtocol
    private var syncTimer: Timer?
    private let syncInterval: TimeInterval = 300 // 5 minutes

    var isSyncing: Bool = false

    init(appState: AppState, apiClient: ClockifyAPIClientProtocol) {
        self.appState = appState
        self.apiClient = apiClient
    }

    // MARK: - Periodic Sync

    func startPeriodicSync() {
        stopPeriodicSync()

        // Sync immediately
        Task {
            await sync()
        }

        // Schedule periodic sync
        syncTimer = Timer.scheduledTimer(withTimeInterval: syncInterval, repeats: true) { [weak self] _ in
            Task {
                await self?.sync()
            }
        }
    }

    func stopPeriodicSync() {
        syncTimer?.invalidate()
        syncTimer = nil
    }

    // MARK: - Sync

    @MainActor
    func sync() async {
        guard !isSyncing else { return }
        guard let workspaceId = appState.workspaceId,
              let userId = appState.userId,
              let context = appState.modelContext else {
            return
        }

        isSyncing = true

        do {
            // 1. Fetch and update current timer
            await syncCurrentTimer(workspaceId: workspaceId, userId: userId, context: context)

            // 2. Fetch and update projects (must run before recent entries, which look up project names locally)
            await syncProjects(workspaceId: workspaceId, context: context)

            // 3. Fetch and update recent time entries
            await syncRecentEntries(workspaceId: workspaceId, userId: userId, context: context)

            // 4. Update recent timers from time entries
            await updateRecentTimers(workspaceId: workspaceId, context: context)

            // 5. Update Spotlight index
            await SpotlightIndexer.indexRecentTimers(from: context)

        } catch {
            print("Sync error: \(error.localizedDescription)")
        }

        isSyncing = false
    }

    // MARK: - Private Sync Methods

    private func syncCurrentTimer(workspaceId: String, userId: String, context: ModelContext) async {
        do {
            if let currentEntry = try await apiClient.getCurrentTimer(
                workspaceId: workspaceId,
                userId: userId
            ) {
                // Check if we already have this timer locally
                let descriptor = FetchDescriptor<TimeEntry>(
                    predicate: #Predicate { $0.id == currentEntry.id }
                )

                if let existing = try? context.fetch(descriptor).first {
                    // Update existing
                    existing.taskDescription = currentEntry.description
                    existing.billable = currentEntry.billable
                    appState.currentTimer = existing
                } else {
                    // Create new local entry
                    let timeEntry = TimeEntry(
                        id: currentEntry.id,
                        description: currentEntry.description,
                        projectId: currentEntry.projectId,
                        startTime: currentEntry.startDate ?? Date(),
                        endTime: nil,
                        billable: currentEntry.billable,
                        workspaceId: workspaceId,
                        userId: userId
                    )

                    // Get project details
                    if let projectId = currentEntry.projectId {
                        let projectDescriptor = FetchDescriptor<Project>(
                            predicate: #Predicate { $0.id == projectId }
                        )
                        if let project = try? context.fetch(projectDescriptor).first {
                            timeEntry.projectName = project.name
                            timeEntry.projectColor = project.color
                        }
                    }

                    context.insert(timeEntry)
                    appState.currentTimer = timeEntry
                }

                try context.save()
            } else {
                // No timer running
                if appState.currentTimer?.isRunning == true {
                    appState.currentTimer = nil
                }
            }
        } catch {
            print("Error syncing current timer: \(error.localizedDescription)")
        }
    }

    private func syncRecentEntries(workspaceId: String, userId: String, context: ModelContext) async {
        do {
            let entries = try await apiClient.getTimeEntries(
                workspaceId: workspaceId,
                userId: userId,
                pageSize: 200
            )

            for entry in entries {
                // Get project details
                var projectName: String?
                var projectColor: String?
                if let projectId = entry.projectId {
                    let projectDescriptor = FetchDescriptor<Project>(
                        predicate: #Predicate { $0.id == projectId }
                    )
                    if let project = try? context.fetch(projectDescriptor).first {
                        projectName = project.name
                        projectColor = project.color
                    }
                }

                let descriptor = FetchDescriptor<TimeEntry>(
                    predicate: #Predicate { $0.id == entry.id }
                )

                if let existing = try? context.fetch(descriptor).first {
                    // Update existing entry
                    existing.taskDescription = entry.description
                    existing.endTime = entry.endDate
                    existing.billable = entry.billable
                    existing.projectName = projectName
                    existing.projectColor = projectColor
                } else {
                    // Create new entry
                    let timeEntry = TimeEntry(
                        id: entry.id,
                        description: entry.description,
                        projectId: entry.projectId,
                        projectName: projectName,
                        projectColor: projectColor,
                        startTime: entry.startDate ?? Date(),
                        endTime: entry.endDate,
                        billable: entry.billable,
                        workspaceId: workspaceId,
                        userId: userId
                    )

                    context.insert(timeEntry)
                }
            }

            try context.save()
        } catch {
            print("Error syncing recent entries: \(error.localizedDescription)")
        }
    }

    private func syncProjects(workspaceId: String, context: ModelContext) async {
        do {
            let projects = try await apiClient.getProjects(workspaceId: workspaceId)

            for apiProject in projects {
                let descriptor = FetchDescriptor<Project>(
                    predicate: #Predicate { $0.id == apiProject.id }
                )

                if let existing = try? context.fetch(descriptor).first {
                    // Update existing project
                    existing.name = apiProject.name
                    existing.color = apiProject.color
                    existing.archived = apiProject.archived
                } else {
                    // Create new project
                    let project = Project(
                        id: apiProject.id,
                        name: apiProject.name,
                        color: apiProject.color,
                        workspaceId: workspaceId,
                        archived: apiProject.archived
                    )
                    context.insert(project)
                }
            }

            try context.save()
        } catch {
            print("Error syncing projects: \(error.localizedDescription)")
        }
    }

    private func updateRecentTimers(workspaceId: String, context: ModelContext) async {
        do {
            // Get time entries from the last 180 days
            let cutoffDate = Calendar.current.date(byAdding: .day, value: -180, to: Date()) ?? Date()
            let descriptor = FetchDescriptor<TimeEntry>(
                predicate: #Predicate { $0.startTime >= cutoffDate && $0.workspaceId == workspaceId },
                sortBy: [SortDescriptor(\.startTime, order: .reverse)]
            )

            let recentEntries = try context.fetch(descriptor)

            // Group by description + project to create recent timers
            var timerGroups: [String: (description: String, projectId: String?, projectName: String?, projectColor: String?, lastUsed: Date, count: Int)] = [:]

            for entry in recentEntries {
                let key = "\(entry.taskDescription)-\(entry.projectId ?? "no-project")"

                if var existing = timerGroups[key] {
                    existing.count += 1
                    if entry.startTime > existing.lastUsed {
                        existing.lastUsed = entry.startTime
                    }
                    timerGroups[key] = existing
                } else {
                    timerGroups[key] = (
                        description: entry.taskDescription,
                        projectId: entry.projectId,
                        projectName: entry.projectName,
                        projectColor: entry.projectColor,
                        lastUsed: entry.startTime,
                        count: 1
                    )
                }
            }

            // Update or create recent timers
            for (key, group) in timerGroups {
                let descriptor = FetchDescriptor<RecentTimer>(
                    predicate: #Predicate { $0.id == key }
                )

                if let existing = try? context.fetch(descriptor).first {
                    existing.lastUsedAt = group.lastUsed
                    existing.useCount = group.count
                    existing.projectName = group.projectName
                    existing.projectColor = group.projectColor
                } else {
                    let recentTimer = RecentTimer(
                        id: key,
                        description: group.description,
                        projectId: group.projectId,
                        projectName: group.projectName,
                        projectColor: group.projectColor,
                        lastUsedAt: group.lastUsed,
                        useCount: group.count,
                        workspaceId: workspaceId
                    )
                    context.insert(recentTimer)
                }
            }

            try context.save()
        } catch {
            print("Error updating recent timers: \(error.localizedDescription)")
        }
    }

    deinit {
        stopPeriodicSync()
    }
}
