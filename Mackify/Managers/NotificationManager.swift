//
//  NotificationManager.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import OSLog
import Foundation
import UserNotifications

final class NotificationManager: NSObject {
    static let shared = NotificationManager()

    nonisolated private static let reminderCategory = "TIMER_REMINDER"
    nonisolated private static let startTimerAction = "START_TIMER"

    private var reminderTimer: Timer?
    private weak var appState: AppState?

    private override init() {
        super.init()
    }

    /// Connects the manager to the app state and registers it as the notification delegate.
    func setUp(appState: AppState) {
        self.appState = appState

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let startAction = UNNotificationAction(
            identifier: Self.startTimerAction,
            title: "Start Timer",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.reminderCategory,
            actions: [startAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            Log.notifications.error("Authorization request failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func isAuthorized() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    private func deliver(_ content: UNMutableNotificationContent, prefix: String) async {
        guard await isAuthorized() else { return }
        let request = UNNotificationRequest(
            identifier: "\(prefix)-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            Log.notifications.error("Failed to deliver notification: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Timer Notifications

    func notifyTimerStarted(description: String, projectName: String?) {
        let content = UNMutableNotificationContent()
        content.title = "Timer Started"
        content.body = description.isEmpty ? "Working on a task" : description
        if let projectName {
            content.subtitle = projectName
        }

        Task { await deliver(content, prefix: "timer-started") }
    }

    func notifyTimerStopped(duration: TimeInterval, description: String) {
        let hours = Int(duration) / 3600
        let minutes = Int(duration) / 60 % 60
        let formattedDuration = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"

        let content = UNMutableNotificationContent()
        content.title = "Timer Stopped"
        content.body = "Tracked \(formattedDuration) on \(description.isEmpty ? "your task" : description)"

        Task { await deliver(content, prefix: "timer-stopped") }
    }

    // MARK: - Reminder Notifications

    /// Reminds the user to track time every `interval` seconds while no timer is running.
    func startPeriodicReminders(interval: TimeInterval, enabled: Bool) {
        stopPeriodicReminders()

        guard enabled, interval > 0 else { return }

        reminderTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            Task { @MainActor in
                NotificationManager.shared.sendReminderIfIdle()
            }
        }
    }

    func stopPeriodicReminders() {
        reminderTimer?.invalidate()
        reminderTimer = nil
    }

    private func sendReminderIfIdle() {
        guard let appState, appState.isConfigured, !appState.isTimerRunning else { return }

        let content = UNMutableNotificationContent()
        content.title = "Time Tracking Reminder"
        content.body = "No timer is running. Don't forget to track your time!"
        content.sound = .default
        content.categoryIdentifier = Self.reminderCategory

        Task { await deliver(content, prefix: "timer-reminder") }
    }

    fileprivate func handleStartTimerAction() async {
        do {
            try await appState?.startTimer(description: "")
        } catch {
            Log.notifications.error("Failed to start timer from notification: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension NotificationManager: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == Self.startTimerAction else { return }
        await handleStartTimerAction()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Show banners even while the menu bar popover is open.
        [.banner, .sound]
    }
}
