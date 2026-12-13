//
//  ProjectQuery.swift
//  Mackify
//

import Foundation
import AppIntents

struct ProjectQuery: EntityStringQuery {

    @Dependency
    var appState: AppState

    func entities(for identifiers: [String]) async throws -> [ProjectEntity] {
        try await projectEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [ProjectEntity] {
        try await projectEntities()
    }

    func entities(matching string: String) async throws -> [ProjectEntity] {
        let projects = try await projectEntities()
        guard !string.isEmpty else { return projects }
        return projects.filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    @MainActor
    private func projectEntities() throws -> [ProjectEntity] {
        try appState.fetchProjects().map { project in
            ProjectEntity(id: project.id, name: project.name, color: project.color)
        }
    }
}
