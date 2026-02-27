// AppDelegate.swift
// BatteryLens — Menu Bar + Window Management

import AppKit
import SwiftUI
import SwiftData

class AppDelegate: NSObject, NSApplicationDelegate {

    // MARK: - Properties
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var mainWindow: NSWindow?
    private var updateTimer: DispatchSourceTimer?
    private var snapshotTimer: DispatchSourceTimer?
    private var processTimer: DispatchSourceTimer?

    let batteryMonitor = BatteryMonitor()
    let dataStore = DataStore.shared
    let processMonitor = ProcessMonitor()

    // MARK: - Lifecycle
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Non mostrare nel Dock (backup, Info.plist è la fonte principale)
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        startUpdateTimer()
        startSnapshotTimer()
        startProcessTimer()  // ← mancava! avvia raccolta dati App
        // Richiedi permesso notifiche
        NotificationManager.shared.requestAuthorization()
        
        // Pulizia dati vecchi all'avvio
        dataStore.purgeOldData()
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateTimer?.cancel()
        snapshotTimer?.cancel()
        processTimer?.cancel()
    }

    // MARK: - Status Item Setup
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.action = #selector(togglePopover)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        updateStatusItemAppearance()
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopupView(
                batteryMonitor: batteryMonitor,
                onOpenMainWindow: { [weak self] in
                    self?.openMainWindow()
                    self?.closePopover()
                }
            )
        )
        popover.behavior = .transient
        popover.animates = true
    }

    // MARK: - Timers

    /// Timer dinamico: aggiorna IOKit e icona della menu bar.
    private func startUpdateTimer() {
        let queue = DispatchQueue(label: "com.bcare.statusbar.timer", qos: .utility)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        
        let interval = UserDefaults.standard.integer(forKey: "refreshIntervalIOKit")
        let realInterval = interval > 0 ? interval : 30
        
        timer.schedule(deadline: .now(), repeating: .seconds(realInterval))
        timer.setEventHandler { [weak self] in
            guard let self = self else { return }
            // BatteryMonitor è @MainActor: deve girare sul main thread
            Task { @MainActor in
                self.batteryMonitor.refresh()
                self.updateStatusItemAppearance()

                // Verifica Notifiche
                let notifyLow = UserDefaults.standard.bool(forKey: "notifyOnLowBattery")
                let notifyFull = UserDefaults.standard.bool(forKey: "notifyOnFullCharge")
                let threshold = UserDefaults.standard.integer(forKey: "lowBatteryThreshold")
                let safeThreshold = threshold > 0 ? threshold : 20

                NotificationManager.shared.checkAndNotifyIfNeeded(
                    currentPercentage: self.batteryMonitor.currentPercentage,
                    isCharging: self.batteryMonitor.isCharging,
                    threshold: safeThreshold,
                    notifyLow: notifyLow,
                    notifyFull: notifyFull
                )
            }
        }
        timer.resume()
        updateTimer = timer
    }

    /// Timer 5 min: persiste uno snapshot in SwiftData.
    private func startSnapshotTimer() {
        let queue = DispatchQueue(label: "com.bcare.snapshot.timer", qos: .background)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // Primo salvataggio dopo 5 secondi (per avere subito un dato), poi ogni 5 min
        timer.schedule(deadline: .now() + 5, repeating: .seconds(300))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let currentState = self.batteryMonitor.state
            DispatchQueue.main.async {
                self.dataStore.saveSnapshot(from: currentState)
            }
        }
        timer.resume()
        snapshotTimer = timer
    }

    /// Timer 2 min: esegue ProcessMonitor.refresh() per leggere l'energy impact.
    private func startProcessTimer() {
        let queue = DispatchQueue(label: "com.bcare.process.timer", qos: .utility)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // Partiamo dopo 2 secondi
        timer.schedule(deadline: .now() + 2, repeating: .seconds(120))
        timer.setEventHandler { [weak self] in
            Task {
                await self?.processMonitor.refresh()
            }
        }
        timer.resume()
        processTimer = timer
    }

    // MARK: - Status Bar Icon
    func updateStatusItemAppearance() {
        guard let button = statusItem.button else { return }
        let percentage = batteryMonitor.currentPercentage
        let isCharging = batteryMonitor.isCharging

        button.image = createBatteryIcon(percentage: percentage, isCharging: isCharging)
        button.imagePosition = .imageOnly
        button.attributedTitle = NSAttributedString(string: "")
    }

    private func createBatteryIcon(percentage: Int, isCharging: Bool) -> NSImage {
        let iconSize = NSSize(width: 32, height: 16)
        let image = NSImage(size: iconSize)
        image.lockFocus()
        
        let color: NSColor
        switch percentage {
        case 51...100: color = NSColor(red: 0.19, green: 0.82, blue: 0.35, alpha: 1) // Verde
        case 21...50:  color = NSColor(red: 1.00, green: 0.84, blue: 0.04, alpha: 1) // Giallo
        default:       color = NSColor(red: 1.00, green: 0.27, blue: 0.23, alpha: 1) // Rosso
        }
        
        // Disegna involucro esterno (corpo della batteria)
        let bodyRect = NSRect(x: 1, y: 1, width: 28, height: 14)
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 2, yRadius: 2)
        bodyPath.lineWidth = 1.0
        color.setStroke()
        bodyPath.stroke()
        
        // Terminale (bottoncino laterale)
        let terminalRect = NSRect(x: 29, y: 5, width: 2, height: 6)
        let terminalPath = NSBezierPath(roundedRect: terminalRect, xRadius: 1, yRadius: 1)
        color.setFill()
        terminalPath.fill()
        
        // Testo (% numerica) colorato all'interno
        let textStr = isCharging ? "⚡" : "\(percentage)"
        let pS = NSMutableParagraphStyle()
        pS.alignment = .center
        let fontSize: CGFloat = isCharging ? 8 : 10
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: color, 
            .paragraphStyle: pS
        ]
        
        // Centratura stringa (dipende dal font)
        let textRect = NSRect(x: 1, y: 0.5, width: 28, height: 14)
        let attrStr = NSAttributedString(string: textStr, attributes: attrs)
        attrStr.draw(in: textRect)
        
        image.unlockFocus()
        // Lasciamo isTemplate falso per mantenere intatti i colori Verde/Giallo/Rosso 
        // a prescindere dal Dark Mode macOS
        image.isTemplate = false
        return image
    }

    // MARK: - Popover
    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showContextMenu()
        } else {
            if popover.isShown {
                closePopover()
            } else {
                openPopover()
            }
        }
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        popover.performClose(nil)
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Apri BatteryLens", action: #selector(openMainWindowAction), keyEquivalent: "o"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Esci", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Main Window
    @objc private func openMainWindowAction() {
        openMainWindow()
    }

    func openMainWindow() {
        if let window = mainWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = MainWindowView(batteryMonitor: batteryMonitor, processMonitor: processMonitor)
            .modelContainer(dataStore.container)
        let controller = NSHostingController(rootView: contentView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "BatteryLens"
        window.contentViewController = controller
        window.setFrameAutosaveName("MainWindow")
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 700, height: 500)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        mainWindow = window
    }
}
