// MenuBarPopupView.swift
// BatteryLens — Popover dalla menu bar

import SwiftUI

struct MenuBarPopupView: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    let onOpenMainWindow: () -> Void
    @AppStorage("temperatureSource") private var temperatureSource: String = "battery"

    private var state: BatteryState { batteryMonitor.state }

    private var displayTemperature: Double {
        temperatureSource == "cpu" ? state.systemTemperatureCelsius : state.temperatureCelsius
    }

    var body: some View {
        VStack(spacing: 0) {
            // ── Header ──────────────────────────────────────────────
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(state.percentage)%")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundColor(batteryColor)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Image(systemName: state.isCharging ? "bolt.fill" : "battery.100")
                                .font(.system(size: 13))
                                .foregroundColor(batteryColor)
                            Text(state.isCharging ? "In carica" : "In uso")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        Text(rateText)
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }

                // Barra progresso batteria
                BatteryProgressBar(percentage: state.percentage)
                    .frame(height: 8)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider().opacity(0.4)

            // ── Info grid ───────────────────────────────────────────
            VStack(spacing: 0) {
                infoRow(
                    icon: "thermometer.medium",
                    label: "Temperatura",
                    value: String(format: "%.1f °C", displayTemperature)
                )
                infoRow(
                    icon: "arrow.clockwise",
                    label: "Cicli",
                    value: "\(state.cycleCount)"
                )
                infoRow(
                    icon: "heart.fill",
                    label: "Salute",
                    value: String(format: "%.0f%%", state.healthPercentage),
                    valueColor: healthColor
                )
                if let minutes = state.minutesForFivePercentChange {
                    infoRow(
                        icon: "clock",
                        label: state.isCharging ? "+5% in" : "-5% in",
                        value: formatMinutes(minutes)
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)

            Divider().opacity(0.4)

            // ── Footer buttons ───────────────────────────────────────
            HStack {
                Button {
                    onOpenMainWindow()
                } label: {
                    Label("Apri BatteryLens", systemImage: "chart.bar.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)

                Spacer()

                Button("Esci") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 280)
        .background(VisualEffectBlur(material: .popover, blendingMode: .behindWindow))
    }

    // MARK: - Helpers
    private var batteryColor: Color {
        Color.batteryColor(for: state.percentage)
    }

    private var healthColor: Color {
        switch state.healthPercentage {
        case 80...100: return .batteryGreen
        case 60...79:  return .batteryYellow
        default:       return .batteryRed
        }
    }

    private var formattedWatts: String? {
        guard state.voltage > 0 else { return nil }
        let sign = state.isCharging ? "+" : "-"
        return "\(sign)\(String(format: "%.1f", state.instantWatts)) W"
    }

    private var rateText: String {
        guard let minutes = state.minutesForFivePercentChange, minutes > 0 else {
            return "~stabile"
        }
        let sign = state.isCharging ? "+" : "-"
        if minutes < 60 { return "\(sign)5% / \(minutes)m" }
        let h = minutes / 60
        let m = minutes % 60
        return m > 0 ? "\(sign)5% / \(h)h\(m)m" : "\(sign)5% / \(h)h"
    }

    private func formatMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) min"
        } else {
            let h = minutes / 60
            let m = minutes % 60
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
    }

    @ViewBuilder
    private func infoRow(icon: String, label: String, value: String, valueColor: Color = .primary) -> some View {
        HStack {
            Label(label, systemImage: icon)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .labelStyle(.titleAndIcon)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(valueColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }
}


// MARK: - Nota: BatteryProgressBar è definita in DashboardView.swift (componente condiviso)

