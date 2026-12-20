//
//  SettingsView.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import AppKit
import SwiftUI
import SwiftData

struct SettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        TabView {
            AccountSettingsView(appState: appState)
                .tabItem {
                    Label("Account", systemImage: "person.crop.circle")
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

// MARK: - Account Settings
struct AccountSettingsView: View {
    @Bindable var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    @Query(sort: \Project.name) private var allProjects: [Project]

    @State private var apiKey: String = ""
    @State private var isConnecting = false
    @State private var status: ConnectionStatus?
    @State private var workspaces: [ClockifyWorkspace] = []

    private enum ConnectionStatus {
        case success(String)
        case failure(String)
    }

    private var currentSettings: AppSettings? {
        settings.first
    }

    private var projects: [Project] {
        allProjects.filter { $0.workspaceId == appState.workspaceId && !$0.archived }
    }

    var body: some View {
        Form {
            Section {
                SecureField("API Key", text: $apiKey)

                HStack {
                    Button(appState.isConfigured ? "Update Key" : "Connect") {
                        Task { await connect() }
                    }
                    .disabled(apiKey.isEmpty || isConnecting)

                    if appState.isConfigured {
                        Button("Disconnect", role: .destructive) {
                            appState.disconnect()
                            apiKey = ""
                            workspaces = []
                            status = nil
                        }
                    }

                    if isConnecting {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                if let status {
                    switch status {
                    case .success(let message):
                        Label(message, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    case .failure(let message):
                        Label(message, systemImage: "xmark.circle.fill")
                            .foregroundStyle(.red)
                            .font(.caption)
                    }
                }
            } header: {
                Text("Clockify")
            } footer: {
                Link("Get an API key from Clockify › Preferences › Advanced",
                     destination: URL(string: "https://clockify.me/help/troubleshooting/api-key-and-authentication/where-to-generate-api-key-for-account")!)
                    .font(.caption)
            }

            if appState.isConfigured && !workspaces.isEmpty {
                Section("Workspace") {
                    Picker("Active Workspace", selection: Binding(
                        get: { appState.workspaceId },
                        set: { newValue in
                            guard let newValue else { return }
                            Task { await appState.selectWorkspace(newValue) }
                        }
                    )) {
                        ForEach(workspaces) { workspace in
                            Text(workspace.name).tag(workspace.id as String?)
                        }
                    }

                    Picker("Default Project", selection: Binding(
                        get: { currentSettings?.defaultProjectId },
                        set: { newValue in
                            currentSettings?.defaultProjectId = newValue
                            try? modelContext.save()
                        }
                    )) {
                        Text("None").tag(nil as String?)
                        ForEach(projects, id: \.id) { project in
                            Text(project.name).tag(project.id as String?)
                        }
                    }
                    .disabled(projects.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .task {
            apiKey = KeychainManager.shared.getAPIKey() ?? ""
            await loadWorkspaces()
        }
    }

    private func connect() async {
        isConnecting = true
        defer { isConnecting = false }

        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            // Validate the key before saving it so a typo doesn't replace a working key.
            let user = try await appState.apiClient.getCurrentUser(apiKey: key)
            try KeychainManager.shared.saveAPIKey(key)
            try await appState.connect()
            await loadWorkspaces()
            await appState.syncManager?.sync()
            status = .success("Connected as \(user.name) (\(user.email))")
        } catch {
            status = .failure(error.localizedDescription)
        }
    }

    private func loadWorkspaces() async {
        guard appState.isConfigured else { return }
        do {
            workspaces = try await appState.apiClient.getWorkspaces()
        } catch {
            status = .failure(error.localizedDescription)
        }
    }
}

// MARK: - Preferences Settings
struct PreferencesSettingsView: View {
    @Bindable var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]

    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchAtLoginError: String?

    private var currentSettings: AppSettings? {
        settings.first
    }

    private func update(_ change: (AppSettings) -> Void) {
        guard let settings = currentSettings ?? appState.settings() else { return }
        change(settings)
        try? modelContext.save()
        appState.applyPreferences()
    }

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        do {
                            try LaunchAtLogin.setEnabled(newValue)
                            launchAtLoginError = nil
                        } catch {
                            launchAtLoginError = error.localizedDescription
                        }
                        launchAtLogin = LaunchAtLogin.isEnabled
                    }
                ))

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Toggle("Show timer in menu bar", isOn: Binding(
                    get: { currentSettings?.showDurationInMenuBar ?? true },
                    set: { newValue in update { $0.showDurationInMenuBar = newValue } }
                ))
            }

            Section {
                Toggle("Remind me when no timer is running", isOn: Binding(
                    get: { currentSettings?.remindersEnabled ?? true },
                    set: { newValue in update { $0.remindersEnabled = newValue } }
                ))

                Picker("Remind every", selection: Binding(
                    get: { currentSettings?.reminderInterval ?? 7200 },
                    set: { newValue in update { $0.reminderInterval = newValue } }
                )) {
                    Text("30 minutes").tag(1800.0)
                    Text("1 hour").tag(3600.0)
                    Text("2 hours").tag(7200.0)
                    Text("4 hours").tag(14400.0)
                }
                .disabled(!(currentSettings?.remindersEnabled ?? true))
            } header: {
                Text("Reminders")
            } footer: {
                Text("Reminders are sent as notifications. You can manage them in System Settings › Notifications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
        .onAppear {
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}

// MARK: - About Settings
struct AboutSettingsView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)

            Text("Mackify")
                .font(.title)

            Text(version)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("A native macOS menu bar app for Clockify time tracking, with Spotlight and Shortcuts integration.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Spacer()

            HStack(spacing: 16) {
                Link("Source code", destination: URL(string: "https://github.com/MatuskaDev/Mackify")!)
                Link("Report an issue", destination: URL(string: "https://github.com/MatuskaDev/Mackify/issues")!)
            }
            .font(.footnote)

            Text("Mackify is an independent project and is not affiliated with Clockify or CAKE.com.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
