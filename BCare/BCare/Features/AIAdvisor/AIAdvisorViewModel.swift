// AIAdvisorViewModel.swift
// BatteryLens — Logica per la schermata dell'AI Advisor con gestione stato

import Foundation
import Combine

@MainActor
class AIAdvisorViewModel: ObservableObject {
    
    enum ScreenState {
        case idle
        case waitingForApiKey
        case loading
        case success(String) // Contiene la risposta dell'AI
        case error(String)
    }
    
    @Published var state: ScreenState = .idle
    @Published var settingsInputKey: String = "" // Per binding col campo testo temporaneo
    
    private var batteryMonitor: BatteryMonitor
    private var processMonitor: ProcessMonitor
    private var dataStore: DataStore
    
    init(batteryMonitor: BatteryMonitor, processMonitor: ProcessMonitor) {
        self.batteryMonitor = batteryMonitor
        self.processMonitor = processMonitor
        self.dataStore = DataStore.shared
        
        checkApiKey()
    }
    
    // MARK: - API Key Management
    
    func checkApiKey() {
        if let key = KeychainHelper.shared.readKey(), !key.isEmpty {
            state = .idle
            settingsInputKey = key
        } else {
            state = .waitingForApiKey
        }
    }
    
    func saveApiKey() {
        if settingsInputKey.trimmingCharacters(in: .whitespaces).isEmpty {
            KeychainHelper.shared.deleteKey()
            state = .waitingForApiKey
        } else {
            try? KeychainHelper.shared.saveKey(settingsInputKey)
            state = .idle
        }
    }
    
    // MARK: - Analysis Action
    
    func requestAnalysis() {
        // Se non c'è chiave, blocca
        guard let _ = KeychainHelper.shared.readKey() else {
            state = .waitingForApiKey
            return
        }
        
        state = .loading
        
        let currentState = batteryMonitor.state
        let topConsumers = processMonitor.currentTopConsumers.prefix(5)
        
        var appsDict: [String: Double] = [:]
        for app in topConsumers {
            appsDict[app.appName] = app.energyImpact
        }
        
        Task {
            do {
                let response = try await GeminiService.shared.analyzeBatteryData(
                    percentage: currentState.percentage,
                    cycles: currentState.cycleCount,
                    health: currentState.healthPercentage,
                    temperature: currentState.temperatureCelsius,
                    topApps: appsDict
                )
                
                self.state = .success(response)
                
            } catch let error as AIServiceError {
                if case .noApiKey = error {
                    self.state = .waitingForApiKey
                } else {
                    self.state = .error(error.localizedDescription)
                }
            } catch {
                self.state = .error(error.localizedDescription)
            }
        }
    }
}
