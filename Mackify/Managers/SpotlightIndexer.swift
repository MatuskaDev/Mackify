//
//  SpotlightIndexer.swift
//  Mackify
//

import Foundation
import AppIntents
import CoreSpotlight
import SwiftData

enum SpotlightIndexer {
    @MainActor
    static func indexRecentTimers(from context: ModelContext) async {
        guard let timers = try? context.fetch(FetchDescriptor<RecentTimer>()) else {
            return
        }

        let entities = timers.map { timer in
            RecentTimerEntity(
                id: timer.id,
                taskDescription: timer.taskDescription,
                projectName: timer.projectName,
                projectColor: timer.projectColor,
                projectID: timer.projectId,
                lastUsedAt: timer.lastUsedAt
            )
        }

        try? await CSSearchableIndex.default().indexAppEntities(entities)
    }
}
