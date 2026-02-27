// ReportsViewModel.swift
// BatteryLens — Logica report storici e generazione export

import Foundation
import Combine
import AppKit
import UniformTypeIdentifiers

// MARK: - Periodo selezionabile

enum ReportPeriod: String, CaseIterable, Identifiable {
    case today      = "Oggi"
    case sevenDays  = "7 Giorni"
    case thirtyDays = "30 Giorni"

    var id: String { rawValue }

    var dateRange: (start: Date, end: Date) {
        let now = Date()
        let calendar = Calendar.current
        let endOfDay = calendar.startOfDay(for: now).addingTimeInterval(86400)
        switch self {
        case .today:
            return (calendar.startOfDay(for: now), endOfDay)
        case .sevenDays:
            return (calendar.date(byAdding: .day, value: -7, to: now)!, endOfDay)
        case .thirtyDays:
            return (calendar.date(byAdding: .day, value: -30, to: now)!, endOfDay)
        }
    }
}

// MARK: - Modelli dati per i grafici

struct DailyAutonomyPoint: Identifiable {
    var id: Date { date }
    let date: Date
    let averagePercentage: Double
    let averageWatts: Double
}

struct HeatmapCell: Identifiable {
    var id: String { "\(dayOfWeek)-\(hour)" }
    let dayOfWeek: Int   // 1=Lun .. 7=Dom
    let hour: Int        // 0..23
    let averageWatts: Double
}

// MARK: - ViewModel

@MainActor
class ReportsViewModel: ObservableObject {

    @Published var selectedPeriod: ReportPeriod = .sevenDays
    @Published var dailyPoints: [DailyAutonomyPoint] = []
    @Published var heatmapCells: [HeatmapCell] = []
    @Published var summaryText: String = ""
    @Published var isExporting = false

    private var dataStore: DataStore
    private var cancellables = Set<AnyCancellable>()

    init() {
        self.dataStore = DataStore.shared

        $selectedPeriod
            .sink { [weak self] period in
                self?.loadData(for: period)
            }
            .store(in: &cancellables)
    }

    // MARK: - Load

    func loadData(for period: ReportPeriod? = nil) {
        let p = period ?? selectedPeriod
        let range = p.dateRange
        let snapshots = dataStore.snapshots(from: range.start, to: range.end)

        buildDailyPoints(from: snapshots)
        buildHeatmap(from: snapshots)
        buildSummary(from: snapshots, period: p)
    }

    // MARK: - Daily Autonomy (grafico lineare)

    private func buildDailyPoints(from snapshots: [BatterySnapshot]) {
        let calendar = Calendar.current
        var grouped: [Date: [BatterySnapshot]] = [:]

        for snap in snapshots {
            let dayStart = calendar.startOfDay(for: snap.timestamp)
            grouped[dayStart, default: []].append(snap)
        }

        dailyPoints = grouped.map { (day, snaps) in
            let avgPct = Double(snaps.reduce(0) { $0 + $1.percentage }) / Double(snaps.count)
            let avgW = snaps.reduce(0.0) { $0 + $1.watts } / Double(snaps.count)
            return DailyAutonomyPoint(date: day, averagePercentage: avgPct, averageWatts: avgW)
        }
        .sorted { $0.date < $1.date }
    }

    // MARK: - Heatmap (giorno settimana × ora)

    private func buildHeatmap(from snapshots: [BatterySnapshot]) {
        let calendar = Calendar.current
        // Raggruppa per (giorno settimana, ora)
        var grouped: [String: (sum: Double, count: Int)] = [:]

        for snap in snapshots {
            let weekday = calendar.component(.weekday, from: snap.timestamp) // 1=Dom in locale US
            let hour = calendar.component(.hour, from: snap.timestamp)
            // Converti: 1=Dom → 7, 2=Lun → 1, ..., 7=Sab → 6
            let normalizedDay = weekday == 1 ? 7 : weekday - 1
            let key = "\(normalizedDay)-\(hour)"
            let existing = grouped[key] ?? (sum: 0, count: 0)
            grouped[key] = (sum: existing.sum + snap.watts, count: existing.count + 1)
        }

        heatmapCells = grouped.map { (key, val) in
            let parts = key.split(separator: "-")
            let day = Int(parts[0])!
            let hour = Int(parts[1])!
            return HeatmapCell(dayOfWeek: day, hour: hour, averageWatts: val.sum / Double(val.count))
        }
    }

    // MARK: - Riepilogo testuale

    private func buildSummary(from snapshots: [BatterySnapshot], period: ReportPeriod) {
        guard !snapshots.isEmpty else {
            summaryText = "Non ci sono dati sufficienti per il periodo selezionato."
            return
        }

        let avgPct = Double(snapshots.reduce(0) { $0 + $1.percentage }) / Double(snapshots.count)
        let avgW = snapshots.reduce(0.0) { $0 + $1.watts } / Double(snapshots.count)
        let minPct = snapshots.map(\.percentage).min() ?? 0
        let maxPct = snapshots.map(\.percentage).max() ?? 100

        let periodLabel: String
        switch period {
        case .today:      periodLabel = "oggi"
        case .sevenDays:  periodLabel = "questa settimana"
        case .thirtyDays: periodLabel = "questo mese"
        }

        summaryText = """
        La carica media \(periodLabel) è stata del \(Int(avgPct))%, \
        con un consumo medio di \(String(format: "%.1f", avgW)) W. \
        Il livello minimo registrato è \(minPct)%, il massimo \(maxPct)%.
        """
    }

    // MARK: - Export CSV

    func exportCSV() {
        let range = selectedPeriod.dateRange
        let snapshots = dataStore.snapshots(from: range.start, to: range.end)

        let formatter = ISO8601DateFormatter()
        var csv = "Timestamp,Percentuale,Watt,Temperatura,InCarica,Cicli\n"
        for snap in snapshots {
            csv += "\(formatter.string(from: snap.timestamp)),"
            csv += "\(snap.percentage),"
            csv += "\(String(format: "%.2f", snap.watts)),"
            csv += "\(String(format: "%.1f", snap.temperatureCelsius)),"
            csv += "\(snap.isCharging),"
            csv += "\(snap.cycleCount)\n"
        }

        saveFile(content: csv, defaultName: "BatteryLens_Report.csv", fileType: "csv")
    }

    // MARK: - Export PDF (semplice via HTML → PDFDocument)

    func exportPDF() {
        let range = selectedPeriod.dateRange
        let snapshots = dataStore.snapshots(from: range.start, to: range.end)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let avgPct = snapshots.isEmpty ? 0 : snapshots.reduce(0) { $0 + $1.percentage } / snapshots.count
        let avgW = snapshots.isEmpty ? 0.0 : snapshots.reduce(0.0) { $0 + $1.watts } / Double(snapshots.count)

        let html = """
        <html><head><style>
        body { font-family: -apple-system, Helvetica Neue; padding: 40px; color: #222; }
        h1 { color: #30D158; }
        table { border-collapse: collapse; width: 100%; margin-top: 20px; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; font-size: 12px; }
        th { background: #f5f5f7; }
        .summary { background: #f5f5f7; padding: 16px; border-radius: 8px; margin: 16px 0; }
        </style></head><body>
        <h1>🔋 BatteryLens Report</h1>
        <p>Periodo: \(selectedPeriod.rawValue)</p>
        <div class="summary">
            <p><strong>Carica media:</strong> \(avgPct)%</p>
            <p><strong>Consumo medio:</strong> \(String(format: "%.1f", avgW)) W</p>
            <p><strong>Campioni:</strong> \(snapshots.count)</p>
        </div>
        <table>
        <tr><th>Data</th><th>%</th><th>Watt</th><th>°C</th><th>Carica</th></tr>
        \(snapshots.prefix(200).map { snap in
            "<tr><td>\(formatter.string(from: snap.timestamp))</td><td>\(snap.percentage)%</td><td>\(String(format: "%.1f", snap.watts))</td><td>\(String(format: "%.1f", snap.temperatureCelsius))</td><td>\(snap.isCharging ? "Sì" : "No")</td></tr>"
        }.joined())
        </table>
        </body></html>
        """

        // Genera PDF da HTML
        let printInfo = NSPrintInfo.shared
        printInfo.topMargin = 20
        printInfo.bottomMargin = 20
        printInfo.leftMargin = 20
        printInfo.rightMargin = 20

        if let webView = createWebViewForPDF(html: html) {
            // Salva HTML come PDF usando NSPrintOperation workaround
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("report.html")
            try? html.write(to: tempURL, atomically: true, encoding: .utf8)

            // Apri il save panel
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.pdf]
            panel.nameFieldStringValue = "BatteryLens_Report.pdf"
            panel.begin { result in
                if result == .OK, let url = panel.url {
                    // Fallback: salva l'HTML e suggerisci di stampare come PDF
                    try? html.write(to: url.deletingPathExtension().appendingPathExtension("html"), atomically: true, encoding: .utf8)

                    // Usa cupsfilter se disponibile per conversione
                    let pdfTask = Process()
                    pdfTask.executableURL = URL(fileURLWithPath: "/usr/sbin/cupsfilter")
                    pdfTask.arguments = [tempURL.path]
                    let pdfPipe = Pipe()
                    pdfTask.standardOutput = pdfPipe
                    pdfTask.standardError = FileHandle.nullDevice

                    do {
                        try pdfTask.run()
                        pdfTask.waitUntilExit()
                        let pdfData = pdfPipe.fileHandleForReading.readDataToEndOfFile()
                        if !pdfData.isEmpty {
                            try pdfData.write(to: url)
                        }
                    } catch {
                        // Se cupsfilter non funziona, salva come HTML
                        try? html.write(to: url, atomically: true, encoding: .utf8)
                    }
                }
            }
            _ = webView // tenuto in vita
        }
    }

    private func createWebViewForPDF(html: String) -> AnyObject? {
        // Placeholder — in una versione futura si potrebbe usare WKWebView
        return nil
    }

    // MARK: - File Save Helper

    private func saveFile(content: String, defaultName: String, fileType: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        if fileType == "csv" {
            panel.allowedContentTypes = [.commaSeparatedText]
        }
        panel.begin { result in
            if result == .OK, let url = panel.url {
                try? content.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
}
