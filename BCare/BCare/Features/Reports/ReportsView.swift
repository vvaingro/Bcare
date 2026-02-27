// ReportsView.swift
// BatteryLens — Schermata Report con grafici storici, heatmap e export

import SwiftUI
import Charts

struct ReportsView: View {
    @StateObject private var viewModel = ReportsViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Report")
                            .font(.title.bold())
                        Text("Analisi storica del consumo batteria")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()

                    // Periodo
                    Picker("Periodo", selection: $viewModel.selectedPeriod) {
                        ForEach(ReportPeriod.allCases) { period in
                            Text(period.rawValue).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }

                // Riepilogo testuale
                SummaryCard(text: viewModel.summaryText)

                // Grafico autonomia giornaliera
                DailyChartCard(points: viewModel.dailyPoints)

                // Heatmap
                HeatmapCard(cells: viewModel.heatmapCells)

                // Bottoni export
                ExportBar(viewModel: viewModel)
            }
            .padding(24)
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { viewModel.loadData() }
    }
}

// MARK: - Summary Card

struct SummaryCard: View {
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "text.quote")
                .font(.system(size: 20))
                .foregroundColor(.accentBlue)
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(.primary)
                .lineLimit(3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.accentBlue.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Daily Chart Card

struct DailyChartCard: View {
    let points: [DailyAutonomyPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Carica media giornaliera", systemImage: "chart.line.uptrend.xyaxis")
                .font(.system(size: 13, weight: .semibold))

            if points.count >= 2 {
                Chart(points) { point in
                    // Area
                    AreaMark(
                        x: .value("Giorno", point.date, unit: .day),
                        y: .value("% Media", point.averagePercentage)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.batteryGreen.opacity(0.25), Color.batteryGreen.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    // Linea
                    LineMark(
                        x: .value("Giorno", point.date, unit: .day),
                        y: .value("% Media", point.averagePercentage)
                    )
                    .foregroundStyle(Color.batteryGreen)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)

                    // Punto
                    PointMark(
                        x: .value("Giorno", point.date, unit: .day),
                        y: .value("% Media", point.averagePercentage)
                    )
                    .foregroundStyle(Color.batteryGreen)
                    .symbolSize(30)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                        AxisValueLabel {
                            if let v = value.as(Int.self) {
                                Text("\(v)%").font(.system(size: 10)).foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.04))
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            .font(.system(size: 10))
                    }
                }
                .frame(height: 200)
            } else {
                NoChartDataView()
                    .frame(height: 200)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

// MARK: - Heatmap Card

struct HeatmapCard: View {
    let cells: [HeatmapCell]

    private let dayLabels = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"]
    private let hourRange = stride(from: 0, to: 24, by: 2).map { $0 }

    private var maxWatts: Double {
        cells.map(\.averageWatts).max() ?? 1.0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Pattern di consumo", systemImage: "square.grid.3x3.fill")
                .font(.system(size: 13, weight: .semibold))

            Text("Media watt per ora del giorno e giorno della settimana")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if cells.isEmpty {
                NoChartDataView()
                    .frame(height: 160)
            } else {
                // Griglia heatmap
                VStack(spacing: 2) {
                    // Header ore
                    HStack(spacing: 2) {
                        Text("")
                            .frame(width: 30)
                        ForEach(hourRange, id: \.self) { hour in
                            Text("\(hour)")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }

                    // Righe: un giorno ciascuna
                    ForEach(1...7, id: \.self) { day in
                        HStack(spacing: 2) {
                            Text(dayLabels[day - 1])
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(width: 30, alignment: .trailing)

                            ForEach(hourRange, id: \.self) { hour in
                                let cell = cells.first { $0.dayOfWeek == day && ($0.hour == hour || $0.hour == hour + 1) }
                                let intensity = cell.map { $0.averageWatts / maxWatts } ?? 0
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(heatColor(intensity: intensity))
                                    .frame(height: 18)
                                    .help(cell.map { String(format: "%.1f W", $0.averageWatts) } ?? "N/D")
                            }
                        }
                    }
                }

                // Legenda
                HStack(spacing: 6) {
                    Spacer()
                    Text("Basso").font(.system(size: 9)).foregroundColor(.secondary)
                    ForEach(0..<5, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(heatColor(intensity: Double(i) / 4.0))
                            .frame(width: 14, height: 10)
                    }
                    Text("Alto").font(.system(size: 9)).foregroundColor(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private func heatColor(intensity: Double) -> Color {
        if intensity <= 0 {
            return Color.primary.opacity(0.04)
        }
        // Da verde chiaro (basso) a rosso (alto)
        let clamped = min(max(intensity, 0), 1)
        return Color(
            red: clamped * 0.95,
            green: (1 - clamped) * 0.7 + 0.15,
            blue: 0.15
        ).opacity(0.5 + clamped * 0.5)
    }
}

// MARK: - Export Bar

struct ExportBar: View {
    @ObservedObject var viewModel: ReportsViewModel

    var body: some View {
        HStack(spacing: 16) {
            Spacer()

            Button {
                viewModel.exportCSV()
            } label: {
                Label("Esporta CSV", systemImage: "tablecells")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)

            Button {
                viewModel.exportPDF()
            } label: {
                Label("Esporta PDF", systemImage: "doc.richtext")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .tint(.accentBlue)
        }
        .padding(.top, 4)
    }
}

// MARK: - No Data Placeholder

struct NoChartDataView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.downtrend.xyaxis")
                .font(.system(size: 24))
                .foregroundColor(.secondary.opacity(0.3))
            Text("Dati insufficienti")
                .font(.system(size: 12))
                .foregroundColor(.secondary.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(0.02))
        )
    }
}
