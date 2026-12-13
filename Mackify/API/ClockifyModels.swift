//
//  ClockifyModels.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation

// MARK: - Date Parsing

enum ClockifyDate {
    nonisolated(unsafe) private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    nonisolated(unsafe) private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// Parses Clockify timestamps, with or without fractional seconds.
    nonisolated static func date(from string: String) -> Date? {
        formatter.date(from: string) ?? fractionalFormatter.date(from: string)
    }

    nonisolated static func string(from date: Date) -> String {
        formatter.string(from: date)
    }
}

// MARK: - User
struct ClockifyUser: Codable, Sendable {
    let id: String
    let email: String
    let name: String
    let activeWorkspace: String
    let defaultWorkspace: String?
}

// MARK: - Workspace
struct ClockifyWorkspace: Codable, Sendable, Identifiable {
    let id: String
    let name: String
}

// MARK: - Project
struct ClockifyProject: Codable, Sendable {
    let id: String
    let name: String
    let color: String
    let archived: Bool
}

// MARK: - Time Entry
struct ClockifyTimeEntry: Decodable, Sendable {
    let id: String
    let description: String
    let projectId: String?
    let billable: Bool
    let timeInterval: TimeInterval
    let workspaceId: String
    let userId: String

    struct TimeInterval: Decodable, Sendable {
        let start: String
        let end: String?
    }

    private enum CodingKeys: String, CodingKey {
        case id, description, projectId, billable, timeInterval, workspaceId, userId
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        // Clockify returns `null` for entries created without a description.
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        projectId = try container.decodeIfPresent(String.self, forKey: .projectId)
        billable = try container.decodeIfPresent(Bool.self, forKey: .billable) ?? false
        timeInterval = try container.decode(TimeInterval.self, forKey: .timeInterval)
        workspaceId = try container.decode(String.self, forKey: .workspaceId)
        userId = try container.decode(String.self, forKey: .userId)
    }

    var startDate: Date? {
        ClockifyDate.date(from: timeInterval.start)
    }

    var endDate: Date? {
        timeInterval.end.flatMap(ClockifyDate.date(from:))
    }
}

// MARK: - Request Models
struct StartTimeEntryRequest: Encodable, Sendable {
    let start: String
    let description: String
    let projectId: String?
    let billable: Bool

    init(description: String, projectId: String?, billable: Bool = false, start: Date = Date()) {
        self.start = ClockifyDate.string(from: start)
        self.description = description
        self.projectId = projectId
        self.billable = billable
    }
}

struct StopTimeEntryRequest: Encodable, Sendable {
    let end: String

    init(end: Date = Date()) {
        self.end = ClockifyDate.string(from: end)
    }
}
