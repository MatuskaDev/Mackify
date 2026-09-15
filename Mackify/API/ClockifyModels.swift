//
//  ClockifyModels.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation

// MARK: - User
struct ClockifyUser: Codable {
    let id: String
    let email: String
    let name: String
    let activeWorkspace: String
    let defaultWorkspace: String
    let settings: UserSettings?
    let status: String

    struct UserSettings: Codable {
        let timeZone: String?
    }
}

// MARK: - Workspace
struct ClockifyWorkspace: Codable {
    let id: String
    let name: String
    let imageUrl: String?
}

// MARK: - Project
struct ClockifyProject: Codable {
    let id: String
    let name: String
    let color: String
    let archived: Bool
    let clientId: String?
    let clientName: String?
}

// MARK: - Time Entry
struct ClockifyTimeEntry: Codable {
    let id: String
    let description: String
    let projectId: String?
    let billable: Bool
    let timeInterval: TimeInterval
    let workspaceId: String
    let userId: String

    struct TimeInterval: Codable {
        let start: String
        let end: String?
        let duration: String?
    }

    var startDate: Date? {
        ISO8601DateFormatter().date(from: timeInterval.start)
    }

    var endDate: Date? {
        guard let end = timeInterval.end else { return nil }
        return ISO8601DateFormatter().date(from: end)
    }
}

// MARK: - Request Models
struct StartTimeEntryRequest: Codable {
    let start: String
    let description: String
    let projectId: String?
    let billable: Bool

    init(description: String, projectId: String?, billable: Bool = false) {
        self.start = ISO8601DateFormatter().string(from: Date())
        self.description = description
        self.projectId = projectId
        self.billable = billable
    }
}

struct StopTimeEntryRequest: Codable {
    let end: String

    init() {
        self.end = ISO8601DateFormatter().string(from: Date())
    }
}

struct UpdateTimeEntryRequest: Codable {
    let start: String
    let description: String
    let projectId: String?
    let billable: Bool
}
