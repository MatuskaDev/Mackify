//
//  AppState.swift
//  Mackify
//
//  Created by Lukáš Matuška on 14.02.2026.
//

import OSLog
import Foundation
import SwiftData
import Observation

@Observable
final class AppState: Sendable {
    var currentTimer: TimeEntry? {
        didSet {
            if currentTimer?.isRunning == true {
                startDurationTimer()
            } else {
                stopDurationTimer()
            }
        }
    }
    var isLoading: Bool = false
    var errorMessage: String?
    var currentDuration: TimeInterval = 0
    var isOffline: Bool = false
    var showDurationInMenuBar: Bool = true

    let apiClient: ClockifyAPIClientProtocol
    var modelContext: ModelContext?
    var syncManager: SyncManager?

    /// The Clockify workspace and user that Mackify is connected to.
    var workspaceId: String?
    var userId: String?

    var isConfigured: Bool {
        workspaceId != nil && userId != nil
    }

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

    @ObservationIgnored private var durationTimer: Timer?

    init(apiClient: ClockifyAPIClientProtocol = ClockifyAPIClient()) {
        self.apiClient = apiClient
        self.syncManager = SyncManager(appState: self, apiClient: apiClient)
    }

    // MARK: - Launch

    /// Called once at launch, after the model context has been attached.
    func start() async {
        NotificationManager.shared.setUp(appState: self)
        _ = await NotificationManager.shared.requestAuthorization()
        applyPreferences()

        guard KeychainManager.shared.getAPIKey() != nil else {
            Log.app.info("No API key saved yet; waiting for the user to connect in Settings")
            return
        }

        do {
            try await connect()
        } catch {
            handle(error)
        }
    }

    // MARK: - Settings

    /// Returns the single settings record, creating it on first use.
    func settings() -> AppSettings? {
        guard let modelContext else { return nil }

        if let existing = try? modelContext.fetch(FetchDescriptor<AppSettings>()).first {
            return existing
        }

        let settings = AppSettings()
        modelContext.insert(settings)
        try? modelContext.save()
        return settings
    }

    /// Re-reads preferences that affect running services (menu bar label, reminders).
    func applyPreferences() {
        guard let settings = settings() else { return }
        showDurationInMenuBar = settings.showDurationInMenuBar
        NotificationManager.shared.startPeriodicReminders(
            interval: settings.reminderInterval,
            enabled: settings.remindersEnabled
        )
    }

    // MARK: - Connection

    /// Loads the Clockify user for the saved API key, picks a workspace and starts syncing.
    @discardableResult
    func connect() async throws -> ClockifyUser {
        let user = try await apiClient.getCurrentUser()
        userId = user.id

        if let settings = settings() {
            if settings.workspaceId == nil {
                settings.workspaceId = user.activeWorkspace
            }
            settings.userId = user.id
            try modelContext?.save()
            workspaceId = settings.workspaceId
        } else {
            workspaceId = user.activeWorkspace
        }

        isOffline = false
        errorMessage = nil
        syncManager?.startPeriodicSync()
        return user
    }

    /// Switches to another workspace and resyncs its projects and timers.
    func selectWorkspace(_ newWorkspaceId: String) async {
        guard newWorkspaceId != workspaceId else { return }

        if let settings = settings() {
            settings.workspaceId = newWorkspaceId
            // A default project only makes sense inside its own workspace.
            settings.defaultProjectId = nil
            try? modelContext?.save()
        }

        workspaceId = newWorkspaceId
        currentTimer = nil
        await syncManager?.sync()
    }

    /// Forgets the API key and stops talking to Clockify.
    func disconnect() {
        try? KeychainManager.shared.deleteAPIKey()
        syncManager?.stopPeriodicSync()
        currentTimer = nil
        userId = nil
        workspaceId = nil
        errorMessage = nil
        isOffline = false
    }

    // MARK: - Timer Management

    func startTimer(description: String, projectId: String? = nil, billable: Bool = false) async throws {
        guard let workspaceId, let userId else {
            throw ClockifyAPIError.notConfigured
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let finalProjectId = projectId ?? settings()?.defaultProjectId

        do {
            // Stop whatever is running first so we never end up with two timers.
            if try await apiClient.getCurrentTimer(workspaceId: workspaceId, userId: userId) != nil {
                _ = try await apiClient.stopRunningTimeEntry(workspaceId: workspaceId, userId: userId)
            }
            if let previous = currentTimer, previous.isRunning {
                previous.endTime = Date()
            }

            let entry = try await apiClient.startTimeEntry(
                workspaceId: workspaceId,
                userId: userId,
                description: description,
                projectId: finalProjectId,
                billable: billable
            )

            let project = finalProjectId.flatMap(localProject(withId:))

            let timeEntry = TimeEntry(
                id: entry.id,
                description: description,
                projectId: finalProjectId,
                projectName: project?.name,
                projectColor: project?.color,
                startTime: entry.startDate ?? Date(),
                endTime: nil,
                billable: billable,
                workspaceId: workspaceId,
                userId: userId
            )

            modelContext?.insert(timeEntry)
            try modelContext?.save()

            currentTimer = timeEntry
            isOffline = false

            await updateRecentTimer(
                description: description,
                projectId: finalProjectId,
                projectName: project?.name,
                projectColor: project?.color
            )

            NotificationManager.shared.notifyTimerStarted(description: description, projectName: project?.name)
        } catch {
            handle(error)
            throw error
        }
    }

    func stopCurrentTimer() async throws {
        guard let workspaceId, let userId else {
            throw ClockifyAPIError.notConfigured
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            // Always ask Clockify to stop, so this also works when the timer
            // was started elsewhere and hasn't been synced yet.
            let stoppedEntry: ClockifyTimeEntry?
            do {
                stoppedEntry = try await apiClient.stopRunningTimeEntry(workspaceId: workspaceId, userId: userId)
            } catch ClockifyAPIError.notFound {
                stoppedEntry = nil
            }

            if let timer = currentTimer, timer.isRunning {
                timer.endTime = stoppedEntry?.endDate ?? Date()
                try modelContext?.save()
                NotificationManager.shared.notifyTimerStopped(
                    duration: timer.duration,
                    description: timer.taskDescription
                )
            }

            currentTimer = nil
            isOffline = false
        } catch {
            handle(error)
            throw error
        }
    }

    func continueTimer(_ timer: RecentTimer) async throws {
        try await startTimer(description: timer.taskDescription, projectId: timer.projectId)
    }

    // MARK: - Queries

    /// Active projects in the current workspace, sorted by name.
    func fetchProjects() throws -> [Project] {
        guard let modelContext, let workspaceId else { return [] }
        let descriptor = FetchDescriptor<Project>(
            predicate: #Predicate { $0.workspaceId == workspaceId && !$0.archived },
            sortBy: [SortDescriptor(\.name)]
        )
        return try modelContext.fetch(descriptor)
    }

    private func localProject(withId id: String) -> Project? {
        let descriptor = FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })
        return try? modelContext?.fetch(descriptor).first
    }

    // MARK: - Errors

    /// Records an error for display in the menu bar popover.
    func handle(_ error: Error) {
        Log.app.error("\(error.localizedDescription, privacy: .public)")

        guard let apiError = error as? ClockifyAPIError else {
            isOffline = false
            errorMessage = error.localizedDescription
            return
        }

        isOffline = apiError.isConnectivityError
        switch apiError {
        case .networkError:
            errorMessage = "Can't reach Clockify. Check your internet connection."
        case .serverError(400, let message?) where message.localizedCaseInsensitiveContains("project"):
            errorMessage = "This workspace requires a project. Pick one, or set a default project in Settings."
        default:
            errorMessage = apiError.errorDescription
        }
    }

    // MARK: - Recent Timers

    private func updateRecentTimer(
        description: String,
        projectId: String?,
        projectName: String?,
        projectColor: String?
    ) async {
        guard let context = modelContext, let workspaceId else {
            return
        }

        let timerId = RecentTimer.makeID(description: description, projectId: projectId)
        let descriptor = FetchDescriptor<RecentTimer>(
            predicate: #Predicate { $0.id == timerId }
        )

        if let existing = try? context.fetch(descriptor).first {
            existing.lastUsedAt = Date()
            existing.useCount += 1
            existing.projectName = projectName
            existing.projectColor = projectColor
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
            guard let self, let timer = self.currentTimer else {
                return
            }
            self.currentDuration = timer.duration
        }

        if let timer = currentTimer {
            currentDuration = timer.duration
        }
    }

    private func stopDurationTimer() {
        durationTimer?.invalidate()
        durationTimer = nil
        currentDuration = 0
    }
}
