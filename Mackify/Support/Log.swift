//
//  Log.swift
//  Mackify
//

import OSLog

/// Shared loggers. View output in Console.app by filtering on the Mackify subsystem.
enum Log {
    nonisolated private static let subsystem = Bundle.main.bundleIdentifier ?? "Mackify"

    nonisolated static let app = Logger(subsystem: subsystem, category: "App")
    nonisolated static let sync = Logger(subsystem: subsystem, category: "Sync")
    nonisolated static let intents = Logger(subsystem: subsystem, category: "Intents")
    nonisolated static let notifications = Logger(subsystem: subsystem, category: "Notifications")
}
