//
//  ProjectEntity.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents

struct ProjectEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Project")
    static var defaultQuery = ProjectQuery()

    var id: String
    var name: String
    var color: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            image: .init(systemName: "folder.fill")
        )
    }
}
