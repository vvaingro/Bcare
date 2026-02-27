// DashboardView.swift
// BatteryLens — Dashboard con Swift Charts

import SwiftUI
import Charts

struct DashboardView: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    @StateObject private var viewModel: DashboardViewModel

    init(batteryMonitor: BatteryMonitor) {
        self.batteryMonitor = batteryMonitor
        _viewModel = StateObject(wrappedValue: DashboardViewModel(batteryMonitor: batteryMonitor))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HeroCard(viewModel: viewModel)
                BatteryChartCard(viewModel: viewModel)
                InfoCardsRow(viewModel: viewModel)
            }
            .padding(20)
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { viewModel.reloadChartData() }
    }
}

// MARK: - Hero Card

struct HeroCard: View {
    @ObservedObject var viewModel: DashboardViewModel

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            // Cerchio animato
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 12)
                    .frame(width: 130, height: 130)

                Circle()
                    .trim(from: 0, to: CGFloat(viewModel.state.percentage) / 100)
                    .stroke(
                        LinearGradient(
                            colors: [batteryColor.opacity(0.7), batteryColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .frame(width: 130, height: 130)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.8), value: viewModel.state.percentage)

                VStack(spacing: 2) {
                    Text("\(viewModel.state.percentage)")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(batteryColor)
                    Text("%")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }

            // Info destra
            VStack(alignment: .leading, spacing: 10) {
                // Stato (In uso / In carica)
                HStack(spacing: 6) {
                    Image(systemName: statusIcon)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 16)
                        .foregroundColor(batteryColor)
                    Text(statusText)
                        .font(.system(size: 13, weight: .semibold))
                }

                // Tasso di variazione (-5% / 15m)
                HStack(spacing: 6) {
                    Image(systemName: "chart.line.downtrend.xyaxis")
                        .font(.system(size: 13))
                        .frame(width: 16)
                        .foregroundColor(.secondary)
                    Text(viewModel.rateOfChangeText)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                // Tempo stimato al prossimo 5%
                if viewModel.state.minutesForFivePercentChange != nil {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .font(.system(size: 13))
                            .frame(width: 16)
                            .foregroundColor(.secondary)
                        Text(viewModel.timeToNext5PercentText)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }

                BatteryProgressBar(percentage: viewModel.state.percentage)
                    .frame(width: 180, height: 8)
            }

            Spacer()
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(NSColor.controlBackgroundColor))
                .shadow(color: batteryColor.opacity(0.12), radius: 12, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(batteryColor.opacity(0.2), lineWidth: 1)
        )
    }

    private var batteryColor: Color { Color.batteryColor(for: viewModel.state.percentage) }

    private var statusIcon: String {
        if viewModel.state.isFullyCharged { return "battery.100.bolt" }
        if viewModel.state.isCharging     { return "bolt.fill" }
        return "battery.75"
    }

    private var statusText: String {
        if viewModel.state.isFullyCharged { return "Carica completa" }
        if viewModel.state.isCharging     { return "In carica…" }
        return "In uso"
    }
}

// MARK: - Battery Chart Card

struct BatteryChartCard: View {
    @ObservedObject var viewModel: DashboardViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header con picker
            HStack {
                Label("Andamento batteria", systemImage: "chart.xyaxis.line")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                Picker("Periodo", selection: $viewModel.selectedPeriod) {
                    ForEach(ChartPeriod.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }

            // Grafico o placeholder
            if viewModel.hasChartData {
                BatteryLineChart(
                    snapshots: viewModel.chartSnapshots,
                    averagePercentage: viewModel.averagePercentageInPeriod
                )
                .frame(height: 180)
            } else {
                NoDataView()
                    .frame(height: 180)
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

// MARK: - Line Chart

struct BatteryLineChart: View {
    let snapshots: [BatterySnapshot]
    let averagePercentage: Double?

    private var gradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Color.batteryGreen.opacity(0.3), location: 0),
                .init(color: Color.batteryGreen.opacity(0.0), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        Chart {
            // Area sotto la curva
            ForEach(snapshots, id: \.timestamp) { snap in
                AreaMark(
                    x: .value("Ora", snap.timestamp),
                    y: .value("Percentuale", snap.percentage)
                )
                .foregroundStyle(gradient)
                .interpolationMethod(.catmullRom)
            }

            // Linea principale
            ForEach(snapshots, id: \.timestamp) { snap in
                LineMark(
                    x: .value("Ora", snap.timestamp),
                    y: .value("Percentuale", snap.percentage)
                )
                .foregroundStyle(lineColor(for: snap.percentage))
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.catmullRom)
            }

            // Punti evidenziati: min e max
            if let minSnap = snapshots.min(by: { $0.percentage < $1.percentage }) {
                PointMark(
                    x: .value("Ora", minSnap.timestamp),
                    y: .value("Percentuale", minSnap.percentage)
                )
                .foregroundStyle(Color.batteryRed)
                .symbolSize(40)
                .annotation(position: .bottom) {
                    Text("\(minSnap.percentage)%")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.batteryRed)
                }
            }

            if let maxSnap = snapshots.max(by: { $0.percentage < $1.percentage }) {
                PointMark(
                    x: .value("Ora", maxSnap.timestamp),
                    y: .value("Percentuale", maxSnap.percentage)
                )
                .foregroundStyle(Color.batteryGreen)
                .symbolSize(40)
                .annotation(position: .top) {
                    Text("\(maxSnap.percentage)%")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.batteryGreen)
                }
            }

            // Linea media
            if let avg = averagePercentage {
                RuleMark(y: .value("Media", avg))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .annotation(position: .trailing) {
                        Text("med. \(Int(avg))%")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
            }
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(values: [0, 20, 50, 80, 100]) { value in
                AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                AxisValueLabel {
                    if let v = value.as(Int.self) {
                        Text("\(v)%")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine().foregroundStyle(Color.primary.opacity(0.04))
                AxisValueLabel(format: .dateTime.hour().minute())
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
            }
        }
        .chartBackground { _ in
            Color.clear
        }
    }

    private func lineColor(for percentage: Int) -> Color {
        Color.batteryColor(for: percentage)
    }
}

// MARK: - No Data Placeholder

struct NoDataView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.badge.questionmark")
                .font(.system(size: 28))
                .foregroundColor(.secondary.opacity(0.4))
            Text("Dati in raccolta…")
                .font(.system(size: 13))
                .foregroundColor(.secondary.opacity(0.6))
            Text("Disponibili dopo alcuni minuti")
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(0.03))
        )
    }
}

// MARK: - Info Cards Row

struct InfoCardsRow: View {
    @ObservedObject var viewModel: DashboardViewModel
    @AppStorage("temperatureSource") private var temperatureSource: String = "battery"

    private var displayTemperature: Double {
        temperatureSource == "cpu"
            ? viewModel.state.systemTemperatureCelsius
            : viewModel.state.temperatureCelsius
    }

    private var temperatureSubtitle: String {
        temperatureSource == "cpu" ? "CPU (SMC)" : "Batteria (cella)"
    }

    private var healthIconColor: Color {
        switch viewModel.state.healthPercentage {
        case 80...100: return .batteryGreen
        case 60...79:  return .batteryYellow
        default:       return .batteryRed
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            InfoCard(
                icon: "thermometer.medium",
                iconColor: .orange,
                title: "Temperatura",
                value: String(format: "%.1f \u{00B0}C", displayTemperature),
                subtitle: temperatureSubtitle
            )
            InfoCard(
                icon: "arrow.clockwise",
                iconColor: .accentBlue,
                title: "Cicli",
                value: "\(viewModel.state.cycleCount)"
            )
            InfoCard(
                icon: "heart.fill",
                iconColor: healthIconColor,
                title: "Salute",
                value: String(format: "%.0f%%", viewModel.state.healthPercentage),
                subtitle: viewModel.healthDescription
            )
            InfoCard(
                icon: "memorychip",
                iconColor: .purple,
                title: "Capacità",
                value: viewModel.capacityText
            )
        }
    }
}

// MARK: - Info Card (componente riusabile)

struct InfoCard: View {
    let icon: String
    let iconColor: Color
    let title: String
    let value: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(iconColor)
                    .frame(width: 18, height: 18)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
            }
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

// MARK: - Battery Progress Bar (componente riusabile)

struct BatteryProgressBar: View {
    let percentage: Int

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.primary.opacity(0.1))
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(
                        colors: [
                            Color.batteryColor(for: percentage).opacity(0.8),
                            Color.batteryColor(for: percentage)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .frame(width: geo.size.width * CGFloat(percentage) / 100)
                    .animation(.easeInOut(duration: 0.6), value: percentage)
            }
        }
    }
}
