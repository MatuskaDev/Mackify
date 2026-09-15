//
//  NotificationManager.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import UserNotifications

final class NotificationManager: NSObject {
    static let shared = NotificationManager()

    private var reminderTimer: Timer?
    private weak var appState: AppState?

    private override init() {
        super.init()
    }

    func setUp(appState: AppState) {
        self.appState = appState
    }

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()

        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted
        } catch {
            print("Error requesting notification authorization: \(error)")
            return false
        }
    }

    func checkAuthorizationStatus() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    // MARK: - Timer Notifications

    func notifyTimerStarted(description: String, projectName: String?) {
        Task {
            guard await checkAuthorizationStatus() else { return }

            let content = UNMutableNotificationContent()
            content.title = "Timer Started"
            content.body = description.isEmpty ? "Working on a task" : description

            if let project = projectName {
                content.subtitle = project
            }

            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "timer-started-\(UUID().uuidString)",
                content: content,
                trigger: nil // Immediate
            )

            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    func notifyTimerStopped(duration: TimeInterval, description: String) {
        Task {
            guard await checkAuthorizationStatus() else { return }

            let content = UNMutableNotificationContent()
            content.title = "Timer Stopped"

            let hours = Int(duration) / 3600
            let minutes = Int(duration) / 60 % 60
            let formattedDuration: String

            if hours > 0 {
                formattedDuration = String(format: "%dh %dm", hours, minutes)
            } else {
                formattedDuration = String(format: "%dm", minutes)
            }

            content.body = "Tracked \(formattedDuration) on \(description.isEmpty ? "your task" : description)"
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: "timer-stopped-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )

            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    // MARK: - Reminder Notifications

    func startPeriodicReminders(interval: TimeInterval, enabled: Bool) {
        stopPeriodicReminders()

        guard enabled, interval > 0 else { return }

        reminderTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.checkAndSendReminder()
        }
    }

    func stopPeriodicReminders() {
        reminderTimer?.invalidate()
        reminderTimer = nil
    }

    private func checkAndSendReminder() {
        guard let appState = appState else { return }

        // Only send reminder if no timer is running
        if !appState.isTimerRunning {
            Task {
                await sendReminder()
            }
        }
    }

    private func sendReminder() async {
        guard await checkAuthorizationStatus() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Time Tracking Reminder"
        content.body = "Don't forget to track your time!"
        content.sound = .default
        content.categoryIdentifier = "TIMER_REMINDER"

        // Add action to start timer directly from notification
        let startAction = UNNotificationAction(
            identifier: "START_TIMER",
            title: "Start Timer",
            options: .foreground
        )

        let category = UNNotificationCategory(
            identifier: "TIMER_REMINDER",
            actions: [startAction],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([category])

        let request = UNNotificationRequest(
            identifier: "timer-reminder-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        try? await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Schedule Specific Reminder

    func scheduleTimerReminder(after interval: TimeInterval) {
        Task {
            guard await checkAuthorizationStatus() else { return }

            let content = UNMutableNotificationContent()
            content.title = "Check Your Timer"
            content.body = "Your timer has been running for a while. Everything ok?"
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)

            let request = UNNotificationRequest(
                identifier: "timer-check-\(UUID().uuidString)",
                content: content,
                trigger: trigger
            )

            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    func cancelAllScheduledNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    deinit {
        stopPeriodicReminders()
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension NotificationManager: UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == "START_TIMER" {
            // Start a new timer
            Task {
                try? await appState?.startTimer(description: "")
            }
        }

        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show notification even when app is in foreground
        completionHandler([.banner, .sound])
    }
}
