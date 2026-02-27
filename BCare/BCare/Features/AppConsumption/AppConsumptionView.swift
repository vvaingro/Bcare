// AppConsumptionView.swift
// BatteryLens — View per mostrare consumi app in lista e torta (Swift Charts)

import SwiftUI
import Charts

struct AppConsumptionView: View {
    @ObservedObject var processMonitor: ProcessMonitor
    @StateObject private var viewModel: AppConsumptionViewModel
    
    @State private var selectedAngle: Double? = nil
    
    // Calcola quale app è sotto il cursore in base all'angolo del grafico
    private var selectedApp: AppEnergyTrend? {
        guard let angle = selectedAngle else { return nil }
        var cumulative = 0.0
        for app in viewModel.topApps {
            cumulative += app.averageEnergyImpact
            if angle <= cumulative {
                return app
            }
        }
        return nil
    }
    
    init(processMonitor: ProcessMonitor) {
        self.processMonitor = processMonitor
        _viewModel = StateObject(wrappedValue: AppConsumptionViewModel(processMonitor: processMonitor))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header: Titolo + Picker
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Consumo Energetico App")
                        .font(.title2.bold())
                    Text("Impact aggregato nel periodo selezionato")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                
                Picker("Periodo", selection: $viewModel.selectedPeriod) {
                    ForEach(AppConsumptionPeriod.allCases) { period in
                        Text(period.rawValue).tag(period)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
            
            Divider()
            
            if viewModel.topApps.isEmpty {
                NoDataView()
            } else {
                HStack(alignment: .top, spacing: 24) {
                    // Lista Scrollabile App
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(viewModel.topApps.enumerated()), id: \.element.id) { index, app in
                                AppRow(app: app, rank: index + 1)
                            }
                        }
                        .padding(.vertical, 16)
                        .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity)
                    
                    // Grafico a Torta
                    VStack {
                        Text("Ripartizione Consumi")
                            .font(.headline)
                            .padding(.top, 16)
                            
                        Chart(viewModel.topApps) { app in
                            SectorMark(
                                angle: .value("Impact", app.averageEnergyImpact),
                                innerRadius: .ratio(0.65),
                                angularInset: 1.5
                            )
                            .cornerRadius(4)
                            .foregroundStyle(by: .value("Name", app.appName))
                            .opacity(selectedApp == nil || selectedApp?.appName == app.appName ? 1.0 : 0.4)
                        }
                        .chartLegend(.hidden)
                        .chartAngleSelection(value: $selectedAngle)
                        .frame(width: 220, height: 220)
                        .animation(.spring(), value: selectedAngle)
                        .chartBackground { chartProxy in
                            GeometryReader { geometry in
                                let frame = geometry[chartProxy.plotFrame!]
                                VStack(spacing: 4) {
                                    if let hoveredApp = selectedApp {
                                        if let icon = hoveredApp.icon {
                                            Image(nsImage: icon)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 48, height: 48)
                                        } else {
                                            Image(systemName: "app.dashed")
                                                .font(.system(size: 40))
                                                .foregroundColor(.secondary)
                                        }
                                        Text(hoveredApp.appName)
                                            .font(.system(size: 13, weight: .semibold))
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                            .frame(maxWidth: 100)
                                        Text(String(format: "%.0f%%", hoveredApp.ratio * 100))
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .position(x: frame.midX, y: frame.midY)
                            }
                        }
                        
                        // Legenda personalizzata
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(viewModel.topApps.prefix(5), id: \.id) { app in
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(Color.primary.opacity(0.8)) // Swift Charts color array manuale omesso, uso generico
                                        .frame(width: 8, height: 8)
                                    Text(app.appName)
                                        .font(.system(size: 11))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(String(format: "%.1f%%", app.ratio * 100))
                                        .font(.system(size: 11, weight: .bold))
                                }
                            }
                        }
                        .padding(.top, 16)
                        .padding(.horizontal, 16)
                        
                        Spacer()
                    }
                    .frame(width: 280)
                    .background(Color(NSColor.controlBackgroundColor).opacity(0.4))
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            viewModel.loadData()
        }
    }
}

struct AppRow: View {
    let app: AppEnergyTrend
    let rank: Int
    
    var body: some View {
        HStack(spacing: 16) {
            // Posizione
            Text("\(rank)")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 20, alignment: .center)
            
            // Icona App (da NSImage)
            if let nsImage = app.icon {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.secondary.opacity(0.2))
                        .frame(width: 32, height: 32)
                    Image(systemName: "app.dashed")
                        .foregroundColor(.secondary)
                }
            }
            
            // Info Nome
            VStack(alignment: .leading, spacing: 2) {
                Text(app.appName)
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1)
                
                // Barra progresso sul totale
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.primary.opacity(0.1))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentBlue)
                            .frame(width: geo.size.width * CGFloat(app.ratio))
                    }
                }
                .frame(height: 4)
            }
            
            Spacer()
            
            // Impact val (%)
            Text(String(format: "%.1f%%", app.ratio * 100))
                .font(.system(size: 16, weight: .bold, design: .rounded))
        }
        .padding(12)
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
