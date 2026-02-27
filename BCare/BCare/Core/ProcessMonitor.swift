// ProcessMonitor.swift
// BatteryLens — Monitoraggio consumi app via `top` e NSRunningApplication

import Foundation
import AppKit
import Combine

/// Rappresenta il consumo energetico di un'app in un dato istante
struct AppEnergySnapshot: Identifiable, Equatable {
    let id = UUID()
    let appName: String
    let bundleIdentifier: String?
    let pid: Int
    let energyImpact: Double
    var icon: NSImage?
}

@MainActor
class ProcessMonitor: ObservableObject {
    
    @Published var currentTopConsumers: [AppEnergySnapshot] = []
    
    init() {}
    
    /// Esegue il comando `top` per estrarre le statistiche di energy impact.
    func refresh() async {
        let task = Process()
        let pipe = Pipe()
        
        task.standardOutput = pipe
        task.standardError = pipe
        task.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        // -l 2: prendi DUE sample (il primo su Apple Silicon è tutto 0% CPU, il secondo ha i dati reali)
        // -s 1: aspetta 1 secondo tra il sample 1 e il 2
        // -o cpu: ordina per cpu
        // -n 15: prendi i primi 15 processi
        // -stats pid,command,cpu: estrai solo le colonne necessarie
        task.arguments = ["-l", "2", "-s", "1", "-o", "cpu", "-n", "15", "-stats", "pid,command,cpu"]
        
        do {
            try task.run()
            task.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let output = String(data: data, encoding: .utf8) {
                let parsed = parseTopOutput(output)
                
                // Salva nel DataStore
                let recordsToSave = parsed.map { 
                    (appName: $0.appName, pid: $0.pid, energyImpact: $0.energyImpact) 
                }
                DataStore.shared.saveAppEnergyRecords(recordsToSave)
                
                self.currentTopConsumers = parsed
            }
        } catch {
            print("Errore esecuzione top: \(error)")
        }
    }
    
    private func parseTopOutput(_ output: String) -> [AppEnergySnapshot] {
        var results: [AppEnergySnapshot] = []
        let lines = output.components(separatedBy: .newlines)
        
        // Otteniamo tutte le app vere e proprie aperte dall'utente
        let runningApps = NSWorkspace.shared.runningApplications
        
        // Cerca la riga di header per capire da dove iniziano i dati
        var pidHeaderCount = 0
        var isDataSection = false
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                isDataSection = false // Resetta sezione dati alla fine del blocco
                continue
            }
            
            if trimmed.starts(with: "PID") {
                pidHeaderCount += 1
                // Siccome eseguiamo top -l 2, ignoriamo il primo blocco (pidHeaderCount == 1)
                // e processiamo solo il secondo (pidHeaderCount == 2), che ha i veri dati %CPU
                if pidHeaderCount == 2 {
                    isDataSection = true
                }
                continue
            }
            
            if isDataSection {
                // Esempio output:
                // 12345 WindowServer      12.5
                // 6789  Google Chrome He  5.2
                
                // Siccome COMMAND può contenere spazi, splittiamo cercando il numero PID a sinistra e il numero CPU a destra
                let pattern = #"^(\d+)\s+(.+?)\s+([\d\.]+)$"#
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                
                let range = NSRange(location: 0, length: trimmed.utf16.count)
                if let match = regex.firstMatch(in: trimmed, options: [], range: range) {
                    if let pidRange = Range(match.range(at: 1), in: trimmed),
                       let commandRange = Range(match.range(at: 2), in: trimmed),
                       let cpuRange = Range(match.range(at: 3), in: trimmed) {
                        
                        let pidStr = String(trimmed[pidRange])
                        let commandStr = String(trimmed[commandRange]).trimmingCharacters(in: .whitespaces)
                        let cpuStr = String(trimmed[cpuRange])
                        
                        // Considera solo processi che usano più dello 0.1% di CPU
                        if let pid = Int(pidStr), let cpu = Double(cpuStr), cpu > 0.1 {
                            let (appName, bundleId, icon) = mapProcessToApp(pid: pid, command: commandStr, runningApps: runningApps)
                            
                            results.append(AppEnergySnapshot(
                                appName: appName,
                                bundleIdentifier: bundleId,
                                pid: pid,
                                energyImpact: cpu,
                                icon: icon
                            ))
                        }
                    }
                }
            }
        }
        
        // Raggruppa i processi per appName e somma l'energy impact (utile per Helper, WebContent, ecc.)
        var grouped: [String: AppEnergySnapshot] = [:]
        for snapshot in results {
            if let existing = grouped[snapshot.appName] {
                grouped[snapshot.appName] = AppEnergySnapshot(
                    appName: existing.appName,
                    bundleIdentifier: existing.bundleIdentifier,
                    pid: existing.pid, // Tiene il pid originale
                    energyImpact: existing.energyImpact + snapshot.energyImpact,
                    icon: existing.icon
                )
            } else {
                grouped[snapshot.appName] = snapshot
            }
        }
        
        // Ordina e restituisci
        return grouped.values.sorted { $0.energyImpact > $1.energyImpact }
    }
    
    private func mapProcessToApp(pid: Int, command: String, runningApps: [NSRunningApplication]) -> (String, String?, NSImage?) {

        // FASE 1: prova l'accesso diretto via PID (funziona per app GUI principale)
        if let app = NSRunningApplication(processIdentifier: pid_t(pid)),
           let name = app.localizedName,
           let icon = app.icon {
            return (name, app.bundleIdentifier, icon)
        }

        // FASE 2: recupera il percorso completo dell'eseguibile tramite `ps`
        if let execPath = resolveExecPath(pid: pid) {
            // Risali il percorso cercando un bundle .app
            if let appBundle = findAppBundle(from: execPath) {
                let bundleName = Bundle(url: appBundle)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? Bundle(url: appBundle)?.object(forInfoDictionaryKey: "CFBundleName") as? String
                    ?? appBundle.deletingLastPathComponent().lastPathComponent
                let icon = NSWorkspace.shared.icon(forFile: appBundle.path)
                // Cerca il bundleId
                let bundleId = Bundle(url: appBundle)?.bundleIdentifier
                return (bundleName, bundleId, icon)
            }
        }

        // FASE 3: puliamo il nome grezzo e tentiamo fuzzy match con le app GUI aperte
        var cleanCommand = command
            .replacingOccurrences(of: " Helper", with: "")
            .replacingOccurrences(of: " WebContent", with: "")
            .replacingOccurrences(of: " Networking", with: "")
            .replacingOccurrences(of: " GPU", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // top tronca i nomi con "(" interrotta (es. "Spotify ("). Rimuoviamolo.
        if let parenIndex = cleanCommand.firstIndex(of: "(") {
            cleanCommand = String(cleanCommand[..<parenIndex]).trimmingCharacters(in: .whitespaces)
        }

        if !cleanCommand.isEmpty && cleanCommand.count >= 3 && cleanCommand != "top" {
            for app in runningApps {
                guard let appName = app.localizedName else { continue }
                if appName.localizedCaseInsensitiveContains(cleanCommand) || cleanCommand.localizedCaseInsensitiveContains(appName) {
                    return (appName, app.bundleIdentifier, app.icon)
                }
            }
        }

        // FASE 4: Dizionario manuale per processi di sistema noti
        let systemMap: [String: (String, String)] = [
            "WindowServer":    ("WindowServer (UI di sistema)", "network"),
            "kernel_task":     ("Kernel Task (Sistema)",        "memorychip"),
            "fseventsd":       ("File System Events",           "folder.badge.gearshape"),
            "mds":             ("Spotlight",                    "magnifyingglass"),
            "mds_stores":      ("Spotlight Index",              "externaldrive.badge.magnifyingglass"),
            "coreaudiod":      ("Core Audio",                   "speaker.wave.3"),
            "runningboardd":   ("Running Board",                "square.3.layers.3d"),
            "contactsd":       ("Contacts Daemon",             "person.crop.circle"),
            "CallHistorySyncH":("Chiamate (Sincronizzazione)",  "phone.arrow.up.right"),
            "AddressBookManag":("Contatti (Storage)",           "person.2"),
            "MailStorageManag":("Mail Storage",                 "envelope"),
            "cloudd":          ("iCloud Daemon",                "icloud"),
            "nsurlsessiond":   ("Rete (URLSession)",            "network"),
            "deleted":         ("Files Eliminati",              "trash"),
            "bird":            ("iCloud Drive",                 "icloud.and.arrow.up"),
            "rapportd":        ("Continuità Apple",             "iphone.and.arrow.forward"),
        ]
        for (key, (name, sfSymbol)) in systemMap {
            if cleanCommand.lowercased().contains(key.lowercased()) {
                return (name, nil, NSImage(systemSymbolName: sfSymbol, accessibilityDescription: nil))
            }
        }

        return (cleanCommand.isEmpty ? command : cleanCommand, nil, nil)
    }

    /// Esegue `ps -p PID -o comm=` e restituisce il percorso completo dell'eseguibile.
    private func resolveExecPath(pid: Int) -> URL? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-p", "\(pid)", "-o", "comm="]
        task.standardOutput = pipe
        task.standardError = Pipe()
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !path.isEmpty {
                return URL(fileURLWithPath: path)
            }
        } catch {}
        return nil
    }

    /// Risale la gerarchia del percorso cercando un bundle `.app`.
    private func findAppBundle(from url: URL) -> URL? {
        var current = url
        while current.path != "/" {
            if current.pathExtension == "app" {
                return current
            }
            current = current.deletingLastPathComponent()
        }
        return nil
    }
}

