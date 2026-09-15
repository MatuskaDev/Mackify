//
//  TimeEntry.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import SwiftData

@Model
final class TimeEntry {
    @Attribute(.unique) var id: String
    var taskDescription: String
    var projectId: String?
    var projectName: String?
    var projectColor: String?
    var startTime: Date
    var endTime: Date?
    var billable: Bool
    var workspaceId: String
    var userId: String

    var isRunning: Bool {
        endTime == nil
    }

    var duration: TimeInterval {
        let end = endTime ?? Date()
        return end.timeIntervalSince(startTime)
    }

    init(
        id: String,
        description: String,
        projectId: String? = nil,
        projectName: String? = nil,
        projectColor: String? = nil,
        startTime: Date,
        endTime: Date? = nil,
        billable: Bool = false,
        workspaceId: String,
        userId: String
    ) {
        self.id = id
        self.taskDescription = description
        self.projectId = projectId
        self.projectName = projectName
        self.projectColor = projectColor
        self.startTime = startTime
        self.endTime = endTime
        self.billable = billable
        self.workspaceId = workspaceId
        self.userId = userId
    }
}
