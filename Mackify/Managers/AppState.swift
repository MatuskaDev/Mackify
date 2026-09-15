//
//  AppState.swift
//  Mackify
//
//  Created by Lukáš Matuška on 14.02.2026.
//

import Foundation
import SwiftData
import Observation

@Observable
final class AppState: Sendable {
    var currentTimer: TimeEntry? {
        didSet {
            if currentTimer == nil {
                stopDurationTimer()
            } else {
                startDurationTimer()
            }
        }
    }
    var isLoading: Bool = false
    var errorMessage: String?
    var currentDuration: TimeInterval = 0
    var isOffline: Bool = false

    let apiClient: ClockifyAPIClientProtocol
    var modelContext: ModelContext?
    var syncManager: SyncManager?

    // Computed from settings
    var workspaceId: String?
    var userId: String?

    var isTimerRunning: Bool {
        currentTimer?.isRunning ?? false
    }

    var formattedDuration: String {
        let hours = Int(currentDuration) / 3600
        let minutes = Int(currentDuration) / 60 % 60
        let seconds = Int(currentDuration) % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }

    private var durationTimer: Timer?

    init(apiClient: ClockifyAPIClientProtocol = ClockifyAPIClient()) {
        self.apiClient = apiClient
        self.syncManager = SyncManager(appState: self, apiClient: apiClient)
        
        Task {
            try? await loadUserSettings()
        }
    }

    // MARK: - Timer Management

    func startTimer(description: String, projectId: String? = nil, billable: Bool = false) async throws {
        guard let workspaceId = workspaceId, let userId = userId else {
            throw ClockifyAPIError.noAPIKey
        }

        isLoading = true
        errorMessage = nil

            // Get default project if no project specified
            var finalProjectId = projectId
            if finalProjectId == nil, let context = modelContext {
                let descriptor = FetchDescriptor<AppSettings>()
                if let settings = try? context.fetch(descriptor).first {
                    finalProjectId = settings.defaultProjectId
                    print("📌 Using default project from settings: \(finalProjectId ?? "nil")")
                } else {
                    print("⚠️ No settings found in database")
                }
            }

            // Check if project is still nil - show better error
            if finalProjectId == nil {
                print("❌ No project provided and no default project set")
                errorMessage = "Project required. Please select a project or set a default project in Settings."
                isLoading = false
                throw ClockifyAPIError.serverError(statusCode: 400, message: "Project is required for this workspace")
            }

            print("✅ Starting timer with project: \(finalProjectId!)")

            // Check for conflicting timers
            if let existingTimer = try? await apiClient.getCurrentTimer(workspaceId: workspaceId, userId: userId) {
                // Stop existing timer first
                _ = try await apiClient.stopTimeEntry(
                    workspaceId: workspaceId,
                    userId: userId,
                    timeEntryId: existingTimer.id
                )
            }

            // Start new timer via API
            let entry = try await apiClient.startTimeEntry(
                workspaceId: workspaceId,
                userId: userId,
                description: description,
                projectId: finalProjectId,
                billable: billable
            )

            isOffline = false

            // Get project details if needed
            var projectName: String?
            var projectColor: String?

            if let projectId = projectId, let context = modelContext {
                let descriptor = FetchDescriptor<Project>(
                    predicate: #Predicate { $0.id == projectId }
                )
                if let project = try? context.fetch(descriptor).first {
                    projectName = project.name
                    projectColor = project.color
                }
            }

            // Create local time entry
            let timeEntry = TimeEntry(
                id: entry.id,
                description: description,
                projectId: projectId,
                projectName: projectName,
                projectColor: projectColor,
                startTime: entry.startDate ?? Date(),
                endTime: nil,
                billable: billable,
                workspaceId: workspaceId,
                userId: userId
            )

            modelContext?.insert(timeEntry)
            try modelContext?.save()

            currentTimer = timeEntry
            startDurationTimer()

            // Update or create recent timer
            await updateRecentTimer(description: description, projectId: projectId, projectName: projectName, projectColor: projectColor)

            // Send notification
            NotificationManager.shared.notifyTimerStarted(description: description, projectName: projectName)

        

        isLoading = false
    }

    func stopCurrentTimer() async throws {
        guard let timer = currentTimer, timer.isRunning else {
            return
        }

        guard let workspaceId = workspaceId, let userId = userId else {
            throw ClockifyAPIError.noAPIKey
        }

        isLoading = true
        errorMessage = nil
        let duration = timer.duration

            let stoppedEntry = try await apiClient.stopTimeEntry(
                workspaceId: workspaceId,
                userId: userId,
                timeEntryId: timer.id
            )

            timer.endTime = stoppedEntry.endDate ?? Date()
            try modelContext?.save()

            currentTimer = nil
            stopDurationTimer()
            isOffline = false

            // Send notification
            NotificationManager.shared.notifyTimerStopped(
                duration: duration,
                description: timer.taskDescription
            )



        isLoading = false
    }

    func continueTimer(_ timer: RecentTimer) async throws {
        try await startTimer(
            description: timer.taskDescription,
            projectId: timer.projectId,
            billable: false
        )
    }

    // MARK: - Data Refresh

    func refresh() async throws {
        guard let workspaceId = workspaceId, let userId = userId else {
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            // Fetch current timer
            if let currentEntry = try await apiClient.getCurrentTimer(
                workspaceId: workspaceId,
                userId: userId
            ) {
                // Check if we already have this timer locally
                if let context = modelContext {
                    let descriptor = FetchDescriptor<TimeEntry>(
                        predicate: #Predicate { $0.id == currentEntry.id }
                    )

                    if let existing = try? context.fetch(descriptor).first {
                        currentTimer = existing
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
                        context.insert(timeEntry)
                        try context.save()
                        currentTimer = timeEntry
                    }

                    if currentTimer != nil {
                        startDurationTimer()
                    }
                }
            } else {
                currentTimer = nil
                stopDurationTimer()
            }

            isOffline = false

        } catch {
            if let apiError = error as? ClockifyAPIError,
               case .networkError = apiError {
                isOffline = true
                errorMessage = "Offline - working with cached data"
            } else {
                errorMessage = (error as? ClockifyAPIError)?.errorDescription ?? error.localizedDescription
            }
            throw error
        }

        isLoading = false
    }

    func loadUserSettings() async throws {
        // Fetch user info
        let user = try await apiClient.getCurrentUser()
        userId = user.id

        // Load workspace from settings or use default
        if let context = modelContext {
            let descriptor = FetchDescriptor<AppSettings>()
            if let settings = try? context.fetch(descriptor).first {
                workspaceId = settings.workspaceId ?? user.activeWorkspace
            } else {
                // Create default settings
                let settings = AppSettings(
                    workspaceId: user.activeWorkspace,
                    userId: user.id
                )
                context.insert(settings)
                try context.save()
                workspaceId = user.activeWorkspace
            }
        }

        // Start periodic sync after loading settings
        syncManager?.startPeriodicSync()
    }
    
    func fetchProjects() throws -> [Project] {
        guard let modelContext else {
            fatalError("Expected to have a model context")
        }
        return try modelContext.fetch(FetchDescriptor<Project>())
    }

    // MARK: - Recent Timers

    private func updateRecentTimer(
        description: String,
        projectId: String?,
        projectName: String?,
        projectColor: String?
    ) async {
        guard let context = modelContext, let workspaceId = workspaceId else {
            return
        }

        // Generate a consistent ID based on description and project
        let timerId = "\(description)-\(projectId ?? "no-project")"

        let descriptor = FetchDescriptor<RecentTimer>(
            predicate: #Predicate { $0.id == timerId }
        )

        if let existing = try? context.fetch(descriptor).first {
            existing.lastUsedAt = Date()
            existing.useCount += 1
        } else {
            let recentTimer = RecentTimer(
                id: timerId,
                description: description,
                projectId: projectId,
                projectName: projectName,
                projectColor: projectColor,
                lastUsedAt: Date(),
                useCount: 1,
                workspaceId: workspaceId
            )
            context.insert(recentTimer)
        }

        try? context.save()

        await SpotlightIndexer.indexRecentTimers(from: context)
    }

    // MARK: - Duration Timer

    private func startDurationTimer() {
        stopDurationTimer()

        durationTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, let timer = self.currentTimer else {
                return
            }
            self.currentDuration = timer.duration
        }

        // Update immediately
        if let timer = currentTimer {
            currentDuration = timer.duration
        }
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
        currentDuration = 0
    }

    // MARK: - Cleanup

    deinit {
        stopDurationTimer()
    }
}
