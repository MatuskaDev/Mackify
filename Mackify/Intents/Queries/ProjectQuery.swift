//
//  ProjectQuery.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents
import SwiftData
import OSLog

struct ProjectQuery: EntityStringQuery {
    
    @Dependency
    var appState: AppState
    
    func entities(for identifiers: [String]) async throws -> [ProjectEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[ProjectQuery] Fetching suggested entities")
        
        return try await appState.fetchProjects()
            .filter { identifiers.contains($0.id) }
            .map { project in
                ProjectEntity(
                    id: project.id,
                    name: project.name,
                    color: project.color
                )
            }
    }

    func suggestedEntities() async throws -> [ProjectEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[ProjectQuery] Fetching suggested entities")
        return try await appState.fetchProjects()
            .map { project in
                ProjectEntity(
                    id: project.id,
                    name: project.name,
                    color: project.color
                )
            }
    }

    func entities(matching string: String) async throws -> [ProjectEntity] {
        Logger(subsystem: Bundle.main.bundleIdentifier!, category: "Entity Query").debug("[ProjectQuery] Fetching suggested entities")

        let searchString = string.lowercased()
        
        return try await appState.fetchProjects()
            .filter { $0.name.lowercased().contains(searchString) }
            .map { project in
                ProjectEntity(
                    id: project.id,
                    name: project.name,
                    color: project.color
                )
            }
    }
}
