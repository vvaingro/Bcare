// MainWindowView.swift
// BatteryLens — Finestra principale con sidebar NavigationSplitView

import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case dashboard   = "Dashboard"
    case apps        = "App"
    case reports     = "Report"
    case settings    = "Impostazioni"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.67percent"
        case .apps:      return "square.3.layers.3d.down.forward"
        case .reports:   return "chart.xyaxis.line"
        case .settings:  return "gearshape"
        }
    }
}

struct MainWindowView: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    @ObservedObject var processMonitor: ProcessMonitor
    @State private var selectedSection: SidebarSection = .dashboard
    @AppStorage("appColorScheme") private var appColorScheme: String = "system"

    private var resolvedScheme: ColorScheme? {
        switch appColorScheme {
        case "light": return .light
        case "dark":  return .dark
        default:      return nil
        }
    }

    var body: some View {
        NavigationSplitView(
            sidebar: {
                SidebarView(selectedSection: $selectedSection, batteryMonitor: batteryMonitor)
            },
            detail: {
                detailView
            }
        )
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 700, minHeight: 500)
        .background(VisualEffectBlur(material: .underWindowBackground, blendingMode: .behindWindow))
        .preferredColorScheme(resolvedScheme)
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedSection {
        case .dashboard:
            DashboardView(batteryMonitor: batteryMonitor)
        case .apps:
            AppConsumptionView(processMonitor: processMonitor)
        case .reports:
            ReportsView()
        case .settings:
            SettingsView()
        }
    }
}

// MARK: - Sidebar
struct SidebarView: View {
    @Binding var selectedSection: SidebarSection
    @ObservedObject var batteryMonitor: BatteryMonitor
    @AppStorage("temperatureSource") private var temperatureSource: String = "battery"

    private var state: BatteryState { batteryMonitor.state }

    private var displayTemp: Double {
        temperatureSource == "cpu" ? state.systemTemperatureCelsius : state.temperatureCelsius
    }

    var body: some View {
        VStack(spacing: 0) {
            // Mini battery status header
            VStack(spacing: 6) {
                Text("\(state.percentage)%")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(Color.batteryColor(for: state.percentage))

                BatteryProgressBar(percentage: state.percentage)
                    .frame(height: 6)

                HStack(spacing: 4) {
                    if state.isCharging {
                        Label("In carica", systemImage: "bolt.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.batteryGreen)
                    } else if let min = state.minutesForFivePercentChange, min > 0 {
                        Text("-5% / \(min)m")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    } else {
                        Text(String(format: "%.0f°C", displayTemp))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            // Navigation items
            List(SidebarSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.icon)
                    .tag(section)
            }
            .listStyle(.sidebar)
            
            Spacer()
            
            Text("BatteryLens v1.0")
                .font(.system(size: 10))
                .foregroundColor(.secondary.opacity(0.6))
                .padding(.bottom, 8)
        }
        .frame(minWidth: 180, idealWidth: 200, maxWidth: 220)
        .background(VisualEffectBlur(material: .sidebar, blendingMode: .behindWindow))
    }
}

// MARK: - Placeholder per le sezioni future
struct PlaceholderView: View {
    let section: SidebarSection

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: section.icon)
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.4))
            Text(section.rawValue)
                .font(.title2)
                .foregroundColor(.secondary)
            Text("In arrivo nelle prossime fasi di sviluppo")
                .font(.subheadline)
                .foregroundColor(.secondary.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
