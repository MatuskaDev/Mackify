//
//  ClockifyAppShortcuts.swift
//  Mackify
//
//  Created by Lukáš Matuška on 14.02.2026.
//


import Foundation
import AppIntents

struct ClockifyAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartTimerIntent(),
            phrases: [
                "Start timer in \(.applicationName)",
                "Begin tracking in \(.applicationName)",
                "Track time in \(.applicationName)"
            ],
            shortTitle: "Start Timer",
            systemImageName: "play.fill"
        )
        
        AppShortcut(
            intent: ContinueTimerIntent(),
            phrases: ["Continue timer in \(.applicationName)",],
            shortTitle: "Continue timer",
            systemImageName: "clock.fill"
        )
    }
}
