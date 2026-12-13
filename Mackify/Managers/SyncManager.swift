//
//  SyncManager.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import OSLog
import Foundation
import SwiftData

final class SyncManager {
    private unowned let appState: AppState
    private let apiClient: ClockifyAPIClientProtocol
    private var syncTimer: Timer?
    private let syncInterval: TimeInterval = 300 // 5 minutes

    private(set) var isSyncing: Bool = false

    init(appState: AppState, apiClient: ClockifyAPIClientProtocol) {
        self.appState = appState
        self.apiClient = apiClient
    }

    // MARK: - Periodic Sync

    func startPeriodicSync() {
        stopPeriodicSync()

        Task {
            await sync()
        }

        syncTimer = Timer.scheduledTimer(withTimeInterval: syncInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.sync()
            }
        }
    }

    func stopPeriodicSync() {
        syncTimer?.invalidate()
        syncTimer = nil
    }

    // MARK: - Sync

    func sync() async {
        guard !isSyncing else { return }
        guard let workspaceId = appState.workspaceId,
              let userId = appState.userId,
              let context = appState.modelContext else {
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        do {
            // Projects go first: the other steps look up project names locally.
            try await syncProjects(workspaceId: workspaceId, context: context)
            try await syncCurrentTimer(workspaceId: workspaceId, userId: userId, context: context)
            try await syncRecentEntries(workspaceId: workspaceId, userId: userId, context: context)
            try updateRecentTimers(workspaceId: workspaceId, context: context)
            await SpotlightIndexer.indexRecentTimers(from: context)

            if appState.isOffline {
                appState.isOffline = false
                appState.errorMessage = nil
            }
        } catch {
            Log.sync.error("Sync failed: \(error.localizedDescription, privacy: .public)")
            appState.handle(error)
        }
    }

    // MARK: - Private Sync Methods

    private func localProject(withId id: String?, context: ModelContext) -> Project? {
        guard let id else { return nil }
        let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func syncCurrentTimer(workspaceId: String, userId: String, context: ModelContext) async throws {
        guard let currentEntry = try await apiClient.getCurrentTimer(workspaceId: workspaceId, userId: userId) else {
            // Nothing is running in Clockify (it may have been stopped elsewhere).
            if let timer = appState.currentTimer, timer.isRunning {
                timer.endTime = Date()
                try context.save()
            }
            appState.currentTimer = nil
            return
        }

        let entryId = currentEntry.id
        let descriptor = FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.id == entryId })
        let project = localProject(withId: currentEntry.projectId, context: context)

        let timeEntry: TimeEntry
        if let existing = try context.fetch(descriptor).first {
            existing.taskDescription = currentEntry.description
            existing.projectId = currentEntry.projectId
            existing.billable = currentEntry.billable
            existing.endTime = nil
            timeEntry = existing
        } else {
            timeEntry = TimeEntry(
                id: currentEntry.id,
                description: currentEntry.description,
                projectId: currentEntry.projectId,
                startTime: currentEntry.startDate ?? Date(),
                endTime: nil,
                billable: currentEntry.billable,
                workspaceId: workspaceId,
                userId: userId
            )
            context.insert(timeEntry)
        }
        timeEntry.projectName = project?.name
        timeEntry.projectColor = project?.color

        try context.save()
        if appState.currentTimer?.id != timeEntry.id {
            appState.currentTimer = timeEntry
        }
    }

    private func syncRecentEntries(workspaceId: String, userId: String, context: ModelContext) async throws {
        let entries = try await apiClient.getTimeEntries(
            workspaceId: workspaceId,
            userId: userId,
            pageSize: 200
        )

        for entry in entries {
            let project = localProject(withId: entry.projectId, context: context)
            let entryId = entry.id
            let descriptor = FetchDescriptor<TimeEntry>(predicate: #Predicate { $0.id == entryId })

            if let existing = try context.fetch(descriptor).first {
                existing.taskDescription = entry.description
                existing.projectId = entry.projectId
                existing.endTime = entry.endDate
                existing.billable = entry.billable
                existing.projectName = project?.name
                existing.projectColor = project?.color
            } else {
                context.insert(TimeEntry(
                    id: entry.id,
                    description: entry.description,
                    projectId: entry.projectId,
                    projectName: project?.name,
                    projectColor: project?.color,
                    startTime: entry.startDate ?? Date(),
                    endTime: entry.endDate,
                    billable: entry.billable,
                    workspaceId: workspaceId,
                    userId: userId
                ))
            }
        }

        try context.save()
    }

    private func syncProjects(workspaceId: String, context: ModelContext) async throws {
        let projects = try await apiClient.getProjects(workspaceId: workspaceId)

        for apiProject in projects {
            let projectId = apiProject.id
            let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.id == projectId })

            if let existing = try context.fetch(descriptor).first {
                existing.name = apiProject.name
                existing.color = apiProject.color
                existing.archived = apiProject.archived
                existing.workspaceId = workspaceId
            } else {
                context.insert(Project(
                    id: apiProject.id,
                    name: apiProject.name,
                    color: apiProject.color,
                    workspaceId: workspaceId,
                    archived: apiProject.archived
                ))
            }
        }

        try context.save()
    }

    /// Rebuilds the "recent timers" list from the last 180 days of time entries.
    private func updateRecentTimers(workspaceId: String, context: ModelContext) throws {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -180, to: Date()) ?? Date()
        let descriptor = FetchDescriptor<TimeEntry>(
            predicate: #Predicate { $0.startTime >= cutoffDate && $0.workspaceId == workspaceId },
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )

        let recentEntries = try context.fetch(descriptor)

        struct Group {
            let description: String
            let projectId: String?
            let projectName: String?
            let projectColor: String?
            var lastUsed: Date
            var count: Int
        }

        // Entries are sorted newest first, so the first one seen per key is the latest.
        var groups: [String: Group] = [:]
        for entry in recentEntries {
            let key = RecentTimer.makeID(description: entry.taskDescription, projectId: entry.projectId)
            if groups[key] != nil {
                groups[key]?.count += 1
            } else {
                groups[key] = Group(
                    description: entry.taskDescription,
                    projectId: entry.projectId,
                    projectName: entry.projectName,
                    projectColor: entry.projectColor,
                    lastUsed: entry.startTime,
                    count: 1
                )
            }
        }

        for (key, group) in groups {
            let descriptor = FetchDescriptor<RecentTimer>(predicate: #Predicate { $0.id == key })

            if let existing = try context.fetch(descriptor).first {
                existing.lastUsedAt = max(existing.lastUsedAt, group.lastUsed)
                existing.useCount = group.count
                existing.projectName = group.projectName
                existing.projectColor = group.projectColor
                existing.workspaceId = workspaceId
            } else {
                context.insert(RecentTimer(
                    id: key,
                    description: group.description,
                    projectId: group.projectId,
                    projectName: group.projectName,
                    projectColor: group.projectColor,
                    lastUsedAt: group.lastUsed,
                    useCount: group.count,
                    workspaceId: workspaceId
                ))
            }
        }

        try context.save()
    }
}
