//
//  AppSettings.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import SwiftData

@Model
final class AppSettings {
    var workspaceId: String?
    var userId: String?
    var defaultProjectId: String?
    var remindersEnabled: Bool
    var reminderInterval: TimeInterval
    var showDurationInMenuBar: Bool
    var launchAtLogin: Bool
    var globalHotkeysEnabled: Bool

    init(
        workspaceId: String? = nil,
        userId: String? = nil,
        defaultProjectId: String? = nil,
        remindersEnabled: Bool = true,
        reminderInterval: TimeInterval = 7200, // 2 hours
        showDurationInMenuBar: Bool = true,
        launchAtLogin: Bool = false,
        globalHotkeysEnabled: Bool = true
    ) {
        self.workspaceId = workspaceId
        self.userId = userId
        self.defaultProjectId = defaultProjectId
        self.remindersEnabled = remindersEnabled
        self.reminderInterval = reminderInterval
        self.showDurationInMenuBar = showDurationInMenuBar
        self.launchAtLogin = launchAtLogin
        self.globalHotkeysEnabled = globalHotkeysEnabled
    }
}
