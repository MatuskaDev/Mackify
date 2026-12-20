//
//  MenuBarItemView.swift
//  Mackify
//
//  Created by Lukáš Matuška on 18.02.2026.
//

import SwiftUI

struct MenuBarItemView: View {
    @Bindable var appState: AppState

    var body: some View {
        if appState.isTimerRunning, let timer = appState.currentTimer {
            if appState.showDurationInMenuBar {
                Text(label(for: timer))
            } else {
                Image(systemName: "timer.circle.fill")
            }
        } else {
            Image(systemName: "timer")
        }
    }

    private func label(for timer: TimeEntry) -> String {
        let description = timer.taskDescription.shortened(to: 20)
        return description.isEmpty ? appState.formattedDuration : "\(appState.formattedDuration) · \(description)"
    }
}

extension String {
    func shortened(to length: Int) -> String {
        count > length ? String(prefix(length)) + "…" : self
    }
}
