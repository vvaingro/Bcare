// SettingsView.swift
// BatteryLens — Impostazioni con Appearance, Notifiche, Campionamento, AI

import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @StateObject private var viewModel = SettingsViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {

                // MARK: - Sezione Aspetto
                SettingsSection(title: "Aspetto", icon: "paintbrush.fill", iconColor: .brandIndigo) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Tema dell'interfaccia")
                            .font(.subheadline.bold())

                        HStack(spacing: 10) {
                            ForEach([("system", "Automatico", "circle.lefthalf.filled"),
                                     ("light",  "Chiaro",     "sun.max.fill"),
                                     ("dark",   "Scuro",      "moon.fill")], id: \.0) { value, label, icon in
                                ThemeChip(
                                    label: label,
                                    icon: icon,
                                    isSelected: viewModel.appColorScheme == value
                                ) {
                                    viewModel.appColorScheme = value
                                }
                            }
                        }

                        // Palette preview
                        HStack(spacing: 6) {
                            ForEach([Color.brandBlack, .brandIndigo, .brandGreen, .brandBlush, .brandPeach], id: \.self) { color in
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(color)
                                    .frame(height: 20)
                            }
                        }
                        .padding(.top, 4)

                        Text("La palette \"BatteryLens\" è applicata a tutti i componenti.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                // MARK: - Temperatura
                SettingsSection(title: "Temperatura", icon: "thermometer.medium", iconColor: .orange) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Sensore visualizzato")
                            .font(.subheadline.bold())

                        Picker("", selection: $viewModel.temperatureSource) {
                            Label("Batteria (cella)", systemImage: "battery.100").tag("battery")
                            Label("Sistema (CPU)",    systemImage: "cpu").tag("cpu")
                        }
                        .pickerStyle(.segmented)

                        Group {
                            if viewModel.temperatureSource == "battery" {
                                Text("🔋 Mostra la temperatura reale della cella Li-Ion (~25-40\u{00B0}C).")
                            } else {
                                Text("🖥 Mostra la temperatura CPU proximity via SMC (~40-90\u{00B0}C), come Hot o iStat.")
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                }

                // MARK: - Avvio e Sistema
                SettingsSection(title: "Avvio e Sistema", icon: "power.circle.fill", iconColor: .brandGreen) {
                    Toggle("Avvia BatteryLens al login", isOn: Binding(
                        get: { viewModel.isLaunchAtLoginEnabled },
                        set: { _ in viewModel.toggleLaunchAtLogin() }
                    ))
                }

                // MARK: - Notifiche
                SettingsSection(title: "Notifiche", icon: "bell.fill", iconColor: .brandBlush) {
                    Toggle("Avvisa quando la batteria è sotto la soglia", isOn: $viewModel.notifyOnLowBattery)

                    HStack {
                        Text("Soglia allerta (%):")
                        Spacer()
                        Stepper(value: $viewModel.lowBatteryThreshold, in: 5...50, step: 5) {
                            Text("\(viewModel.lowBatteryThreshold)%")
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    .disabled(!viewModel.notifyOnLowBattery)

                    Toggle("Avvisa a carica completa (100%)", isOn: $viewModel.notifyOnFullCharge)
                }

                // MARK: - Campionamento
                SettingsSection(title: "Campionamento (Avanzato)", icon: "waveform.path.ecg", iconColor: .brandPeach) {

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Dati Live (IOKit):")
                            Spacer()
                            Text("\(viewModel.refreshIntervalIOKit) secondi")
                                .foregroundColor(.secondary)
                        }
                        Slider(value: Binding(
                            get: { Double(viewModel.refreshIntervalIOKit) },
                            set: { viewModel.refreshIntervalIOKit = Int($0) }
                        ), in: 10...120, step: 10)
                        .tint(.brandGreen)
                        Text("Meno secondi = più fluido. Più secondi = meno CPU.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)

                    Divider().opacity(0.4)

                    HStack {
                        Text("Dati Processi App:")
                        Spacer()
                        Text("\(viewModel.refreshIntervalProcess / 60) min")
                            .foregroundColor(.secondary)
                        Stepper("", value: Binding(
                            get: { viewModel.refreshIntervalProcess },
                            set: { viewModel.refreshIntervalProcess = $0 }
                        ), in: 60...600, step: 60)
                        .labelsHidden()
                    }

                    HStack {
                        Text("Snapshot (Grafici):")
                        Spacer()
                        Text("\(viewModel.refreshIntervalSnapshot / 60) min")
                            .foregroundColor(.secondary)
                        Stepper("", value: Binding(
                            get: { viewModel.refreshIntervalSnapshot },
                            set: { viewModel.refreshIntervalSnapshot = $0 }
                        ), in: 60...900, step: 60)
                        .labelsHidden()
                    }

                    Text("⚠️ Alcune modifiche richiedono il riavvio dell'app.")
                        .font(.caption).foregroundColor(.orange)
                }

            }
            .padding(24)
        }
        .background(Color(NSColor.windowBackgroundColor))
    }
}

// MARK: - SettingsSection Card
struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    let iconColor: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(iconColor)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.brandIndigo.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Theme Chip
struct ThemeChip: View {
    let label: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color.brandIndigo : Color(NSColor.controlBackgroundColor).opacity(0.6))
            )
            .foregroundColor(isSelected ? .white : .secondary)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.brandIndigo : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
