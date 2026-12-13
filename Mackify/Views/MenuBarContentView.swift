//
//  MenuBarContentView.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import AppKit
import SwiftUI
import SwiftData

struct MenuBarContentView: View {
    @Bindable var appState: AppState
    @Query(sort: \RecentTimer.lastUsedAt, order: .reverse) private var allRecentTimers: [RecentTimer]

    private var recentTimers: [RecentTimer] {
        allRecentTimers.filter { $0.workspaceId == appState.workspaceId }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = appState.errorMessage {
                ErrorBanner(message: error, isOffline: appState.isOffline)
            }

            if !appState.isConfigured {
                ConnectView()
            } else if appState.isTimerRunning, let timer = appState.currentTimer {
                CurrentTimerView(timer: timer, appState: appState)
            } else {
                RecentTimersView(recentTimers: recentTimers, appState: appState)
            }

            Divider()

            FooterView(appState: appState)
        }
        .frame(width: 350, height: 400)
        .task {
            // Pick up timers started or stopped elsewhere whenever the popover opens.
            await appState.syncManager?.sync()
        }
    }
}

// MARK: - Connect View
struct ConnectView: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "key.fill")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Connect to Clockify")
                .font(.headline)
            Text("Add your Clockify API key in Settings to start tracking time from the menu bar.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Error Banner
struct ErrorBanner: View {
    let message: String
    var isOffline: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isOffline ? "wifi.slash" : "exclamationmark.triangle.fill")
                .foregroundColor(isOffline ? .blue : .orange)
            Text(message)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(2)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background((isOffline ? Color.blue : Color.orange).opacity(0.1))
    }
}

// MARK: - Current Timer View
struct CurrentTimerView: View {
    let timer: TimeEntry
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 16) {
            Text("Timer Running")
                .font(.headline)

            Text(appState.formattedDuration)
                .font(.system(size: 48, weight: .bold, design: .monospaced))

            Text(timer.taskDescription.isEmpty ? "No description" : timer.taskDescription)
                .font(.body)
                .foregroundColor(.secondary)

            if let projectName = timer.projectName {
                HStack {
                    if let colorHex = timer.projectColor {
                        Circle()
                            .fill(Color(hex: colorHex) ?? .gray)
                            .frame(width: 12, height: 12)
                    }
                    Text(projectName)
                        .font(.subheadline)
                }
            }

            Button(action: {
                Task {
                    try? await appState.stopCurrentTimer()
                }
            }) {
                Text("Stop Timer")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .padding()
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Recent Timers View
struct RecentTimersView: View {
    let recentTimers: [RecentTimer]
    @Bindable var appState: AppState
    @Query private var settings: [AppSettings]
    @Query(sort: \Project.name) private var allProjects: [Project]

    @State private var newTimerDescription = ""
    @State private var selectedProjectId: String?

    private var currentSettings: AppSettings? {
        settings.first
    }

    private var projects: [Project] {
        allProjects.filter { $0.workspaceId == appState.workspaceId && !$0.archived }
    }

    private var defaultProject: Project? {
        guard let id = currentSettings?.defaultProjectId else { return nil }
        return projects.first { $0.id == id }
    }

    private func startNewTimer() {
        Task {
            do {
                try await appState.startTimer(description: newTimerDescription, projectId: selectedProjectId)
                newTimerDescription = ""
                selectedProjectId = nil
            } catch {
                // AppState surfaces the error in the banner.
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Start new timer section
            VStack(spacing: 8) {
                TextField("What are you working on?", text: $newTimerDescription)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(startNewTimer)

                // Project picker
                if !projects.isEmpty {
                    Picker("Project", selection: $selectedProjectId) {
                        if let defaultProject {
                            Text("Default (\(defaultProject.name))").tag(nil as String?)
                        } else {
                            Text("No Project").tag(nil as String?)
                        }
                        ForEach(projects, id: \.id) { project in
                            HStack {
                                Circle()
                                    .fill(Color(hex: project.color) ?? .gray)
                                    .frame(width: 8, height: 8)
                                Text(project.name)
                            }
                            .tag(project.id as String?)
                        }
                    }
                    .labelsHidden()
                }

                Button(action: startNewTimer) {
                    Label("Start Timer", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.isLoading)
            }
            .padding()

            Divider()

            // Recent timers list
            if recentTimers.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.badge.questionmark")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text("No recent timers")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(recentTimers.prefix(10)) { timer in
                            RecentTimerRow(timer: timer, appState: appState)
                            if timer.id != recentTimers.prefix(10).last?.id {
                                Divider()
                                    .padding(.leading, 16)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Recent Timer Row
struct RecentTimerRow: View {
    let timer: RecentTimer
    @Bindable var appState: AppState

    var body: some View {
        HStack(spacing: 12) {
            // Project color indicator
            if let colorHex = timer.projectColor {
                Circle()
                    .fill(Color(hex: colorHex) ?? .gray)
                    .frame(width: 12, height: 12)
            } else {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 12, height: 12)
            }

            // Timer info
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.taskDescription.isEmpty ? "No description" : timer.taskDescription)
                    .font(.body)

                if let projectName = timer.projectName {
                    Text(projectName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // Continue button
            Button(action: {
                Task {
                    try? await appState.continueTimer(timer)
                }
            }) {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(.accentColor)
            }
            .buttonStyle(.plain)
            .disabled(appState.isLoading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

// MARK: - Footer View
struct FooterView: View {
    @Bindable var appState: AppState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack {
            // Sync status
            if appState.isLoading {
                HStack(spacing: 4) {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Syncing…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else if appState.isOffline {
                HStack(spacing: 4) {
                    Image(systemName: "wifi.slash")
                        .foregroundColor(.blue)
                        .font(.caption)
                    Text("Offline")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.caption)
            }

            Spacer()
            
            Button {
                // Menu bar apps aren't active by default, so bring the Settings window to the front.
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: {
                Image(systemName: "gear")
            }
            .buttonStyle(.plain)
            .help("Settings")

            // Quit button
            Button(action: {
                NSApplication.shared.terminate(nil)
            }) {
                Image(systemName: "power")
            }
            .buttonStyle(.plain)
            .help("Quit")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Color Extension
extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0

        guard Scanner(string: hex).scanHexInt64(&int) else {
            return nil
        }

        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
