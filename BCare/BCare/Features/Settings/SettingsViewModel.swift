// SettingsViewModel.swift
// BatteryLens — Store delle preferenze utente (UserDefaults)

import Foundation
import Combine
import SwiftUI
import ServiceManagement

@MainActor
class SettingsViewModel: ObservableObject {
    
    // MARK: - App Storage Keys
    @AppStorage("refreshIntervalIOKit") var refreshIntervalIOKit: Int = 30 // Secondi
    @AppStorage("refreshIntervalSnapshot") var refreshIntervalSnapshot: Int = 300 // Secondi (5 min)
    @AppStorage("refreshIntervalProcess") var refreshIntervalProcess: Int = 120 // Secondi (2 min)
    
    @AppStorage("lowBatteryThreshold") var lowBatteryThreshold: Int = 20 // Percentuale
    @AppStorage("notifyOnLowBattery") var notifyOnLowBattery: Bool = true
    @AppStorage("notifyOnFullCharge") var notifyOnFullCharge: Bool = true
    
    /// "system", "light", "dark"
    @AppStorage("appColorScheme") var appColorScheme: String = "system"

    /// "battery" | "cpu"
    @AppStorage("temperatureSource") var temperatureSource: String = "battery"

    var resolvedColorScheme: ColorScheme? {
        switch appColorScheme {
        case "light": return .light
        case "dark":  return .dark
        default:      return nil
        }
    }
    
    // MARK: - Published Properties
    @Published var isLaunchAtLoginEnabled: Bool = false
    
    init() {
        checkLaunchAtLogin()
    }

    
    // MARK: - Launch at Login (SMAppService - macOS 13+)
    func checkLaunchAtLogin() {
        isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    }
    
    func toggleLaunchAtLogin() {
        do {
            if isLaunchAtLoginEnabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            checkLaunchAtLogin()
        } catch {
            print("Errore SMAppService: \(error.localizedDescription)")
            // Ripristina lo stato UI
            checkLaunchAtLogin()
        }
    }
}
