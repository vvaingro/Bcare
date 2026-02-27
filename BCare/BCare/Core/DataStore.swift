// DataStore.swift
// BatteryLens — SwiftData: modelli e operazioni CRUD

import Foundation
import SwiftData
import Combine

// MARK: - Modelli SwiftData

/// Snapshot dello stato della batteria salvato ogni 5 minuti.
@Model
final class BatterySnapshot {
    var timestamp: Date
    var percentage: Int
    var watts: Double
    var temperatureCelsius: Double
    var isCharging: Bool
    var cycleCount: Int
    var maxCapacity: Int
    var designCapacity: Int

    init(
        timestamp: Date = Date(),
        percentage: Int,
        watts: Double,
        temperatureCelsius: Double,
        isCharging: Bool,
        cycleCount: Int,
        maxCapacity: Int,
        designCapacity: Int
    ) {
        self.timestamp = timestamp
        self.percentage = percentage
        self.watts = watts
        self.temperatureCelsius = temperatureCelsius
        self.isCharging = isCharging
        self.cycleCount = cycleCount
        self.maxCapacity = maxCapacity
        self.designCapacity = designCapacity
    }
}

/// Record del consumo energetico di una singola app in un dato momento.
@Model
final class AppEnergyRecord {
    var timestamp: Date
    var appName: String
    var pid: Int
    var energyImpact: Double

    init(timestamp: Date = Date(), appName: String, pid: Int, energyImpact: Double) {
        self.timestamp = timestamp
        self.appName = appName
        self.pid = pid
        self.energyImpact = energyImpact
    }
}

/// Report giornaliero riassuntivo (generato a fine giornata).
@Model
final class DailyReport {
    var date: Date
    var averageAutonomyMinutes: Int   // autonomia media della giornata
    var totalCycles: Int
    var topConsumerAppName: String
    var averagePercentage: Double
    var minPercentage: Int
    var maxPercentage: Int

    init(
        date: Date,
        averageAutonomyMinutes: Int,
        totalCycles: Int,
        topConsumerAppName: String,
        averagePercentage: Double,
        minPercentage: Int,
        maxPercentage: Int
    ) {
        self.date = date
        self.averageAutonomyMinutes = averageAutonomyMinutes
        self.totalCycles = totalCycles
        self.topConsumerAppName = topConsumerAppName
        self.averagePercentage = averagePercentage
        self.minPercentage = minPercentage
        self.maxPercentage = maxPercentage
    }
}

// MARK: - DataStore

/// Gestore centralizzato del database SwiftData.
/// Tutte le operazioni avvengono sull'actor principale per sicurezza con SwiftData.
@MainActor
class DataStore: ObservableObject {

    static let shared = DataStore()

    let container: ModelContainer

    private init() {
        let schema = Schema([
            BatterySnapshot.self,
            AppEnergyRecord.self,
            DailyReport.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            container = try ModelContainer(for: schema, configurations: config)
        } catch {
            fatalError("Impossibile creare ModelContainer: \(error)")
        }
    }

    private var context: ModelContext { container.mainContext }

    // MARK: - Insert

    func saveSnapshot(from state: BatteryState) {
        let snapshot = BatterySnapshot(
            percentage: state.percentage,
            watts: state.instantWatts,
            temperatureCelsius: state.temperatureCelsius,
            isCharging: state.isCharging,
            cycleCount: state.cycleCount,
            maxCapacity: state.maxCapacity,
            designCapacity: state.designCapacity
        )
        context.insert(snapshot)
        try? context.save()
    }

    func saveAppEnergyRecords(_ records: [(appName: String, pid: Int, energyImpact: Double)]) {
        let now = Date()
        for record in records {
            let entry = AppEnergyRecord(
                timestamp: now,
                appName: record.appName,
                pid: record.pid,
                energyImpact: record.energyImpact
            )
            context.insert(entry)
        }
        try? context.save()
    }

    // MARK: - Query: BatterySnapshot

    /// Snapshot nelle ultime N ore, ordinati per timestamp.
    func snapshots(lastHours hours: Int) -> [BatterySnapshot] {
        let cutoff = Date().addingTimeInterval(-Double(hours) * 3600)
        let descriptor = FetchDescriptor<BatterySnapshot>(
            predicate: #Predicate { $0.timestamp >= cutoff },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Snapshot per un range personalizzato.
    func snapshots(from start: Date, to end: Date) -> [BatterySnapshot] {
        let descriptor = FetchDescriptor<BatterySnapshot>(
            predicate: #Predicate { $0.timestamp >= start && $0.timestamp <= end },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Query: AppEnergyRecord

    func appEnergyRecords(lastHours hours: Int) -> [AppEnergyRecord] {
        let cutoff = Date().addingTimeInterval(-Double(hours) * 3600)
        let descriptor = FetchDescriptor<AppEnergyRecord>(
            predicate: #Predicate { $0.timestamp >= cutoff },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Pulizia dati >90 giorni

    func purgeOldData() {
        let cutoff = Date().addingTimeInterval(-90 * 24 * 3600)

        let snapshotDesc = FetchDescriptor<BatterySnapshot>(
            predicate: #Predicate { $0.timestamp < cutoff }
        )
        if let old = try? context.fetch(snapshotDesc) {
            old.forEach { context.delete($0) }
        }

        let appDesc = FetchDescriptor<AppEnergyRecord>(
            predicate: #Predicate { $0.timestamp < cutoff }
        )
        if let old = try? context.fetch(appDesc) {
            old.forEach { context.delete($0) }
        }

        let reportDesc = FetchDescriptor<DailyReport>(
            predicate: #Predicate { $0.date < cutoff }
        )
        if let old = try? context.fetch(reportDesc) {
            old.forEach { context.delete($0) }
        }

        try? context.save()
    }
}
