//
//  RecentTimer.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import SwiftData

@Model
final class RecentTimer {
    @Attribute(.unique) var id: String
    var taskDescription: String
    var projectId: String?
    var projectName: String?
    var projectColor: String?
    var lastUsedAt: Date
    var useCount: Int
    var workspaceId: String

    init(
        id: String,
        description: String,
        projectId: String? = nil,
        projectName: String? = nil,
        projectColor: String? = nil,
        lastUsedAt: Date,
        useCount: Int = 1,
        workspaceId: String
    ) {
        self.id = id
        self.taskDescription = description
        self.projectId = projectId
        self.projectName = projectName
        self.projectColor = projectColor
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
        self.workspaceId = workspaceId
    }

    /// Recent timers are keyed by description + project so repeated work collapses into one entry.
    static func makeID(description: String, projectId: String?) -> String {
        "\(description)-\(projectId ?? "no-project")"
    }
}
