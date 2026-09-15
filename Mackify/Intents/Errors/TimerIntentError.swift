//
//  TimerIntentError.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation
import AppIntents

/// Custom error type for timer-related App Intents
struct TimerIntentError: Error, CustomLocalizedStringResourceConvertible {
    let message: String

    var localizedStringResource: LocalizedStringResource {
        LocalizedStringResource(stringLiteral: message)
    }
}
