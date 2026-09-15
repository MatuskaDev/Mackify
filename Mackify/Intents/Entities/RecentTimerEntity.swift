//
//  RecentTimerEntity.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents
import CoreSpotlight

struct RecentTimerEntity: IndexedEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Recent Timer")
    static var defaultQuery = RecentTimerQuery()

    var id: String
    var taskDescription: String
    var projectName: String?
    var projectColor: String?
    var projectID: String?

    var displayRepresentation: DisplayRepresentation {
        var subtitle: String?
        if let project = projectName {
            subtitle = "Project: \(project)"
        }

        return DisplayRepresentation(
            title: "\(taskDescription.isEmpty ? "No description" : taskDescription)",
            subtitle: subtitle.map { LocalizedStringResource(stringLiteral: $0) },
            image: .init(systemName: "hourglass.badge.plus")
        )
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributeSet = defaultAttributeSet
        var keywords = [taskDescription]
        if let projectName {
            keywords.append(projectName)
        }
        attributeSet.keywords = keywords
        return attributeSet
    }
}
