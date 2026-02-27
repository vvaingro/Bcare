// AppConsumptionViewModel.swift
// BatteryLens — ViewModel per la visualizzazione dell'energy impact delle app

import Foundation
import Combine
import SwiftData
import AppKit

enum AppConsumptionPeriod: String, CaseIterable, Identifiable {
    case oneHour = "Ultima Ora"
    case sixHours = "Ultime 6 Ore"
    
    var id: String { rawValue }
    
    var hours: Int {
        switch self {
        case .oneHour: return 1
        case .sixHours: return 6
        }
    }
}

struct AppEnergyTrend: Identifiable {
    var id: String { appName }
    let appName: String
    let averageEnergyImpact: Double
    let icon: NSImage?
    let ratio: Double // Percentuale sul totale
}

@MainActor
class AppConsumptionViewModel: ObservableObject {
    
    @Published var selectedPeriod: AppConsumptionPeriod = .oneHour
    @Published var topApps: [AppEnergyTrend] = []
    
    private var dataStore: DataStore
    private var processMonitor: ProcessMonitor
    private var cancellables = Set<AnyCancellable>()
    
    init(processMonitor: ProcessMonitor) {
        self.dataStore = DataStore.shared
        self.processMonitor = processMonitor
        
        $selectedPeriod
            .sink { [weak self] period in
                self?.loadData(for: period)
            }
            .store(in: &cancellables)
            
        // Ricarica i dati anche quando il ProcessMonitor aggiorna l'attuale
        processMonitor.$currentTopConsumers
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.loadData(for: self.selectedPeriod)
            }
            .store(in: &cancellables)
    }
    
    func loadData(for period: AppConsumptionPeriod? = nil) {
        let p = period ?? selectedPeriod
        let records = dataStore.appEnergyRecords(lastHours: p.hours)
        
        guard !records.isEmpty else {
            topApps = []
            return
        }
        
        // Raggruppa per app e calcola media
        var groupSums: [String: Double] = [:]
        var groupCounts: [String: Int] = [:]
        
        for record in records {
            let name = record.appName
            groupSums[name, default: 0] += record.energyImpact
            groupCounts[name, default: 0] += 1
        }
        
        var averages: [(name: String, avg: Double)] = groupSums.compactMap { dict in
            guard let count = groupCounts[dict.key], count > 0 else { return nil }
            return (name: dict.key, avg: dict.value / Double(count))
        }
        
        // Ordina descrescente
        averages.sort { $0.avg > $1.avg }
        
        // Prendi top N
        let topN = Array(averages.prefix(10))
        let totalImpact = topN.reduce(0) { $0 + $1.avg }
        
        if totalImpact == 0 {
            topApps = []
            return
        }
        
        topApps = topN.map { item in
            let ratio = item.avg / totalImpact
            
            // Cerca l'icona nell'attuale state del processMonitor (che ha estratto le NSImage)
            let icon = processMonitor.currentTopConsumers.first(where: { $0.appName == item.name })?.icon
            
            return AppEnergyTrend(
                appName: item.name,
                averageEnergyImpact: item.avg,
                icon: icon,
                ratio: ratio
            )
        }
    }
}
