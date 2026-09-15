//
//  SettingsView.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        TabView {
            GeneralSettingsView(appState: appState)
                .tabItem {
                    Label("General", systemImage: "gear")
                }

            PreferencesSettingsView(appState: appState)
                .tabItem {
                    Label("Preferences", systemImage: "slider.horizontal.3")
                }

            AboutSettingsView()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 550, height: 450)
    }
}

// MARK: - General Settings
struct GeneralSettingsView: View {
    @Bindable var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    @Query private var projects: [Project]

    @State private var apiKey: String = ""
    @State private var isTestingConnection = false
    @State private var connectionStatus: String?
    @State private var workspaces: [ClockifyWorkspace] = []
    @State private var selectedWorkspaceId: String?
    @State private var selectedProjectId: String?

    private var currentSettings: AppSettings? {
        settings.first
    }

    var body: some View {
        Form {
            Section("API Configuration") {
                SecureField("API Key", text: $apiKey)
                    .onAppear {
                        apiKey = KeychainManager.shared.getAPIKey() ?? ""
                    }

                HStack {
                    Button("Save & Connect") {
                        Task {
                            await saveAndConnect()
                        }
                    }
                    .disabled(apiKey.isEmpty)

                    Button("Test Connection") {
                        Task {
                            await testConnection()
                        }
                    }
                    .disabled(apiKey.isEmpty || isTestingConnection)

                    if isTestingConnection {
                        ProgressView()
                            .scaleEffect(0.7)
                    }
                }

                if let status = connectionStatus {
                    HStack {
                        Image(systemName: status.contains("Error") || status.contains("Failed") ? "xmark.circle.fill" : "checkmark.circle.fill")
                            .foregroundColor(status.contains("Error") || status.contains("Failed") ? .red : .green)
                        Text(status)
                            .font(.caption)
                    }
                }
            }

            if !workspaces.isEmpty {
                Section("Workspace") {
                    Picker("Active Workspace", selection: $selectedWorkspaceId) {
                        ForEach(workspaces, id: \.id) { workspace in
                            Text(workspace.name).tag(workspace.id as String?)
                        }
                    }
                    .onChange(of: selectedWorkspaceId) { oldValue, newValue in
                        if let settings = currentSettings, let workspaceId = newValue {
                            settings.workspaceId = workspaceId
                            appState.workspaceId = workspaceId
                            try? modelContext.save()

                            // Refresh projects for this workspace
                            Task {
                                await loadProjects(workspaceId: workspaceId)
                            }
                        }
                    }

                    if !projects.isEmpty {
                        Picker("Default Project", selection: $selectedProjectId) {
                            Text("None").tag(nil as String?)
                            ForEach(projects.filter { !$0.archived }, id: \.id) { project in
                                HStack {
                                    Circle()
                                        .fill(Color(hex: project.color) ?? .gray)
                                        .frame(width: 8, height: 8)
                                    Text(project.name)
                                }
                                .tag(project.id as String?)
                            }
                        }
                        .onChange(of: selectedProjectId) { oldValue, newValue in
                            if let settings = currentSettings {
                                settings.defaultProjectId = newValue
                                try? modelContext.save()
                                print("💾 Saved default project: \(newValue ?? "nil")")
                            } else {
                                print("⚠️ No settings to save default project to")
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            selectedWorkspaceId = currentSettings?.workspaceId
            selectedProjectId = currentSettings?.defaultProjectId
        }
    }

    private func saveAndConnect() async {
        do {
            try KeychainManager.shared.saveAPIKey(apiKey)
            connectionStatus = "Connecting..."

            try await appState.loadUserSettings()

            // Load workspaces
            workspaces = try await appState.apiClient.getWorkspaces()
            selectedWorkspaceId = appState.workspaceId

            // Load projects
            if let workspaceId = appState.workspaceId {
                await loadProjects(workspaceId: workspaceId)
            }

            try await appState.refresh()

            if let user = appState.userId {
                connectionStatus = "Connected successfully!"
            }
        } catch {
            connectionStatus = "Error: \(error.localizedDescription)"
        }
    }

    private func testConnection() async {
        isTestingConnection = true
        connectionStatus = "Testing connection..."

        do {
            let user = try await appState.apiClient.getCurrentUser()
            connectionStatus = "✓ Connected as \(user.name) (\(user.email))"
        } catch {
            connectionStatus = "Error: \(error.localizedDescription)"
        }

        isTestingConnection = false
    }

    private func loadProjects(workspaceId: String) async {
        do {
            let apiProjects = try await appState.apiClient.getProjects(workspaceId: workspaceId)

            for apiProject in apiProjects {
                let descriptor = FetchDescriptor<Project>(
                    predicate: #Predicate { $0.id == apiProject.id }
                )

                if let existing = try? modelContext.fetch(descriptor).first {
                    existing.name = apiProject.name
                    existing.color = apiProject.color
                    existing.archived = apiProject.archived
                } else {
                    let project = Project(
                        id: apiProject.id,
                        name: apiProject.name,
                        color: apiProject.color,
                        workspaceId: workspaceId,
                        archived: apiProject.archived
                    )
                    modelContext.insert(project)
                }
            }

            try modelContext.save()
        } catch {
            print("Error loading projects: \(error)")
        }
    }
}

// MARK: - Preferences Settings
struct PreferencesSettingsView: View {
    @Bindable var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]

    private var currentSettings: AppSettings? {
        settings.first
    }

    var body: some View {
        Form {
            Section("General") {

                Toggle("Show duration in menu bar", isOn: Binding(
                    get: { currentSettings?.showDurationInMenuBar ?? true },
                    set: { newValue in
                        if let settings = currentSettings {
                            settings.showDurationInMenuBar = newValue
                            try? modelContext.save()
                        }
                    }
                ))
            }

            Section("Notifications") {
                Toggle("Enable reminders", isOn: Binding(
                    get: { currentSettings?.remindersEnabled ?? true },
                    set: { newValue in
                        if let settings = currentSettings {
                            settings.remindersEnabled = newValue
                            try? modelContext.save()
                        }
                    }
                ))

                Picker("Reminder interval", selection: Binding(
                    get: { currentSettings?.reminderInterval ?? 7200.0 },
                    set: { newValue in
                        if let settings = currentSettings {
                            settings.reminderInterval = newValue
                            try? modelContext.save()
                        }
                    }
                )) {
                    Text("1 hour").tag(3600.0)
                    Text("2 hours").tag(7200.0)
                    Text("4 hours").tag(14400.0)
                    Text("Disabled").tag(0.0)
                }
                .disabled(!(currentSettings?.remindersEnabled ?? true))
            }

            Section("Shortcuts") {
                Toggle("Enable global hotkeys", isOn: Binding(
                    get: { currentSettings?.globalHotkeysEnabled ?? true },
                    set: { newValue in
                        if let settings = currentSettings {
                            settings.globalHotkeysEnabled = newValue
                            try? modelContext.save()
                        }
                    }
                ))

                VStack(alignment: .leading, spacing: 4) {
                    Text("⌃⌘T - Toggle timer")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("⌃⌘N - Start new timer")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - About Settings
struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "clock.fill")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)

            Text("Clockify Menu Bar")
                .font(.title)

            Text("Version 1.0.0")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Text("A native macOS menu bar app for Clockify time tracking with Spotlight integration")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Divider()
                .padding(.horizontal, 40)

            VStack(spacing: 8) {
                Text("Features")
                    .font(.headline)

                VStack(alignment: .leading, spacing: 4) {
                    Label("Menu bar timer control", systemImage: "clock")
                    Label("Spotlight search integration", systemImage: "magnifyingglass")
                    Label("Global keyboard shortcuts", systemImage: "keyboard")
                    Label("Smart timer suggestions", systemImage: "sparkles")
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Spacer()

            VStack(spacing: 8) {
                Link("Get your Clockify API key", destination: URL(string: "https://app.clockify.me/user/settings")!)
                    .font(.footnote)

                Link("Report an issue", destination: URL(string: "https://github.com")!)
                    .font(.footnote)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
