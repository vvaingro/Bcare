// AIAdvisorView.swift
// BatteryLens — Interfaccia per i consigli AI basati su Gemini

import SwiftUI

struct AIAdvisorView: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    @ObservedObject var processMonitor: ProcessMonitor
    @StateObject private var viewModel: AIAdvisorViewModel
    
    init(batteryMonitor: BatteryMonitor, processMonitor: ProcessMonitor) {
        self.batteryMonitor = batteryMonitor
        self.processMonitor = processMonitor
        _viewModel = StateObject(wrappedValue: AIAdvisorViewModel(batteryMonitor: batteryMonitor, processMonitor: processMonitor))
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("AI Advisor")
                            .font(.title.bold())
                        Text("Analisi intelligente con Google Gemini")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.system(size: 28))
                        .foregroundColor(.accentColor)
                }
                
                // Contenuto principale gestito dallo State
                switch viewModel.state {
                case .idle:
                    idleView
                case .waitingForApiKey:
                    apiKeySetupView
                case .loading:
                    loadingView
                case .success(let response):
                    successView(text: response)
                case .error(let msg):
                    errorViewTemplate(msg: msg)
                }
            }
            .padding(24)
        }
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            viewModel.checkApiKey()
        }
    }
    
    // MARK: - State Views
    
    private var idleView: some View {
        VStack(spacing: 16) {
            Image(systemName: "magicmac")
                .font(.system(size: 48))
                .foregroundColor(.accentColor.opacity(0.8))
                .padding(.top, 40)
            
            Text("Pronto per l'analisi")
                .font(.title3.bold())
            
            Text("L'AI esaminerà lo stato della tua batteria, l'efficienza di carica e l'impatto delle app aperte, fornendoti consigli personalizzati per estenderne la vita utile.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)
            
            Button {
                viewModel.requestAnalysis()
            } label: {
                Label("Genera Report AI", systemImage: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.accentColor)
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
    
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .padding(.top, 40)
            
            Text("Analisi in corso...")
                .font(.headline)
            Text("Gemini sta elaborando i dati telemetrici.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
    
    @ViewBuilder
    private func errorViewTemplate(msg: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Ops, qualcosa è andato storto")
                .font(.title3.bold())
            
            Text(msg)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
            
            Button("Riprova") {
                viewModel.requestAnalysis()
            }
            .buttonStyle(.bordered)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
    
    
    @ViewBuilder
    private func successView(text: String) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            // Risultato Formattato Markdown
            VStack(alignment: .leading, spacing: 0) {
                // Sostituiamo Markdown parsing complesso con text semplificato se ci sono i bullet
                // Per un'app nativa robusta bisognerebbe usare MarkdownView o Text(try! AttributedString(markdown: text))
                Text(try! AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                    .font(.body)
                    .lineSpacing(6)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
            
            HStack {
                Spacer()
                Button {
                    viewModel.state = .idle
                } label: {
                    Label("Nuova Analisi", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }
        }
    }
    
    // MARK: - Setup API Key
    
    private var apiKeySetupView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "key.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 24))
                Text("Configurazione Google Gemini")
                    .font(.title3.bold())
            }
            
            Text("Per utilizzare l'AI Advisor hai bisogno di una chiave gratuita per l'API di Google Gemini.")
                .foregroundColor(.secondary)
            
            Link("Ottieni la chiave gratuita su Google AI Studio →", destination: URL(string: "https://aistudio.google.com/apikey")!)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.accentColor)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Inserisci la tua API Key:")
                    .font(.subheadline.bold())
                
                SecureField("AIzaSy...", text: $viewModel.settingsInputKey)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 400)
                
                HStack {
                    Button("Salva") {
                        viewModel.saveApiKey()
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.settingsInputKey.count < 10)
                    
                    if !viewModel.settingsInputKey.isEmpty {
                        Button("Annulla") {
                            viewModel.settingsInputKey = KeychainHelper.shared.readKey() ?? ""
                        }
                    }
                }
            }
            .padding(.top, 12)
            
            Text("La tua chiave viene salvata localmente nel Portachiavi (Keychain) di macOS in modo sicuro.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 16)
            
        }
        .padding(24)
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
