// DashboardViewModel.swift
// BatteryLens — Dashboard: logica, binding e query storiche

import Foundation
import Combine
import SwiftData

// MARK: - Periodo grafico selezionabile

enum ChartPeriod: String, CaseIterable, Identifiable {
    case twoHours    = "2h"
    case sixHours    = "6h"
    case twentyFourHours = "24h"

    var id: String { rawValue }

    var hours: Int {
        switch self {
        case .twoHours:       return 2
        case .sixHours:       return 6
        case .twentyFourHours: return 24
        }
    }
}

// MARK: - ViewModel

@MainActor
class DashboardViewModel: ObservableObject {

    // MARK: Published
    @Published var state: BatteryState = BatteryState()
    @Published var selectedPeriod: ChartPeriod = .sixHours
    @Published var chartSnapshots: [BatterySnapshot] = []

    // MARK: Private
    private var batteryMonitor: BatteryMonitor
    private var dataStore: DataStore
    private var cancellables = Set<AnyCancellable>()

    // MARK: Init
    init(batteryMonitor: BatteryMonitor) {
        self.batteryMonitor = batteryMonitor
        self.dataStore = DataStore.shared

        // Osserva i cambiamenti del monitor
        batteryMonitor.$state
            .receive(on: DispatchQueue.main)
            .assign(to: &$state)

        // Ricarica il grafico quando cambia il periodo
        $selectedPeriod
            .sink { [weak self] period in
                self?.reloadChartData(period: period)
            }
            .store(in: &cancellables)
    }

    // MARK: - Chart Data
    func reloadChartData(period: ChartPeriod? = nil) {
        let p = period ?? selectedPeriod
        chartSnapshots = dataStore.snapshots(lastHours: p.hours)
    }

    // MARK: - Formatted strings

    var healthDescription: String {
        switch state.healthPercentage {
        case 90...100: return "Eccellente"
        case 80..<90:  return "Buona"
        case 65..<80:  return "Discreta"
        default:       return "Da sostituire"
        }
    }

    var formattedWatts: String {
        guard state.voltage > 0 else { return "— W" }
        let sign = state.isCharging ? "+" : "-"
        return "\(sign)\(String(format: "%.2f", state.instantWatts)) W"
    }

    /// Tasso di variazione: es. "-5% / 14m" o "+5% / 8m" o "~stabile"
    var rateOfChangeText: String {
        guard let minutes = state.minutesForFivePercentChange, minutes > 0 else {
            return "~stabile"
        }
        let sign = state.isCharging ? "+" : "-"
        if minutes < 60 {
            return "\(sign)5% / \(minutes)m"
        } else {
            let h = minutes / 60
            let m = minutes % 60
            return m > 0 ? "\(sign)5% / \(h)h\(m)m" : "\(sign)5% / \(h)h"
        }
    }

    var timeToNext5PercentText: String {
        guard let minutes = state.minutesForFivePercentChange else {
            return "Calcolo in corso…"
        }
        let dirLabel = state.isCharging ? "+5% tra" : "-5% tra"
        if minutes < 60 { return "\(minutes) min \(dirLabel)" }
        let h = minutes / 60
        let m = minutes % 60
        return m > 0 ? "\(h)h \(m)m \(dirLabel)" : "\(h)h \(dirLabel)"
    }

    var capacityText: String {
        "\(state.currentCapacity) / \(state.maxCapacity) mAh"
    }

    var healthColor: String {
        switch state.healthPercentage {
        case 80...100: return "green"
        case 60...79:  return "yellow"
        default:       return "red"
        }
    }

    // MARK: - Chart helpers

    /// Valore medio % nel periodo selezionato, per l'annotazione sul grafico.
    var averagePercentageInPeriod: Double? {
        guard !chartSnapshots.isEmpty else { return nil }
        let sum = chartSnapshots.reduce(0) { $0 + $1.percentage }
        return Double(sum) / Double(chartSnapshots.count)
    }

    /// Indica se ci sono dati storici sufficienti da visualizzare.
    var hasChartData: Bool { chartSnapshots.count >= 2 }
}
