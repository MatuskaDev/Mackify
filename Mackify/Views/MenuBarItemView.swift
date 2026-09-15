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
            Text(appState.formattedDuration + " - \(timer.taskDescription.shortened(to: 20))")
        } else {
            Text("Mackify")
        }
    }
}

extension String {
    func shortened(to length: Int) -> String {
        if self.count > length {
            String(self.prefix(length)) + "…"
        } else {
            self
        }
    }
}
