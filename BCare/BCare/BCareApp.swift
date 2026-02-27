// BCareApp.swift
// BatteryLens — Entry point

import SwiftUI

@main
struct BCareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // La finestra principale è gestita da AppDelegate tramite NSWindow.
        // Definiamo uno Settings scene vuoto per evitare la finestra default.
        Settings {
            EmptyView()
        }
    }
}
