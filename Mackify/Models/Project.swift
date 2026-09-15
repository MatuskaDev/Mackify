//
//  Project.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import SwiftData

@Model
final class Project {
    @Attribute(.unique) var id: String
    var name: String
    var color: String
    var workspaceId: String
    var archived: Bool

    init(
        id: String,
        name: String,
        color: String,
        workspaceId: String,
        archived: Bool = false
    ) {
        self.id = id
        self.name = name
        self.color = color
        self.workspaceId = workspaceId
        self.archived = archived
    }
}
