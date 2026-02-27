// BatteryMonitor.swift
// BatteryLens — Lettura dati batteria via IOKit

import Foundation
import IOKit
import Combine

/// Modello che rappresenta un singolo snapshot dello stato della batteria.
struct BatteryState {
    var percentage: Int = 0
    var currentCapacity: Int = 0      // mAh
    var maxCapacity: Int = 0          // mAh
    var designCapacity: Int = 0       // mAh
    var instantWatts: Double = 0.0    // Watt (positivo = scarica, negativo = carica)
    var voltage: Double = 0.0         // Volt
    var amperage: Double = 0.0        // Ampere
    var temperatureCelsius: Double = 0.0        // Temperatura cella batteria
    var systemTemperatureCelsius: Double = 0.0  // Temperatura CPU proximity (via SMC)
    var cycleCount: Int = 0
    var isCharging: Bool = false
    var isExternalConnected: Bool = false
    var isFullyCharged: Bool = false
    var healthPercentage: Double = 0.0  // currentMax / designCapacity * 100

    /// Stima del tempo (in minuti) prima di perdere (o guadagnare) il 5% di carica.
    var minutesForFivePercentChange: Int? = nil
}

@MainActor
class BatteryMonitor: ObservableObject {

    // MARK: - Published State
    @Published var state = BatteryState()

    // MARK: - Convenience accessors (for AppDelegate / status bar)
    var currentPercentage: Int { state.percentage }
    var isCharging: Bool { state.isCharging }

    // MARK: - Private
    /// Storico dei campionamenti per calcolare la media della scarica negli ultimi 10 campioni.
    private var percentageHistory: [(date: Date, percentage: Int)] = []
    private let historyWindowCount = 10

    // MARK: - Init
    init() {
        refresh()
    }

    // MARK: - Public
    /// Legge tutti i valori dalla batteria tramite IOKit. Thread-safe tramite @MainActor.
    func refresh() {
        guard let info = readIOKitBatteryInfo() else { return }

        var newState = BatteryState()

        // Capacità raw reali in mAh (se presenti) per una Salute accurata
        let rawCurrent = info["AppleRawCurrentCapacity"] as? Int
        let rawMax = info["AppleRawMaxCapacity"] as? Int
        
        newState.currentCapacity = rawCurrent ?? info["CurrentCapacity"] as? Int ?? 0
        newState.maxCapacity     = rawMax ?? info["MaxCapacity"] as? Int ?? 0
        newState.designCapacity  = info["DesignCapacity"] as? Int ?? 0

        if newState.maxCapacity > 0 {
            if rawMax != nil {
                newState.percentage = Int(
                    Double(newState.currentCapacity) / Double(newState.maxCapacity) * 100
                ).clamped(to: 0...100)
            } else {
                newState.percentage = info["CurrentCapacity"] as? Int ?? 0
            }
        }

        // Salute batteria (Health)
        // DesignCapacity di norma è attorno ai 4000-8000. Se sono entrambi in mAh validi, calcolimo la percentuale reale:
        if newState.designCapacity > 1000 && newState.maxCapacity > 1000 {
            newState.healthPercentage = Double(newState.maxCapacity) / Double(newState.designCapacity) * 100
        } else {
            // Se AppleHw non è mAh o mancano dati coerenti, assumi 100% come ripiego sensato.
            newState.healthPercentage = 100.0
        }

        // Tensione (mV → V)
        let voltageRaw = info["Voltage"] as? Int ?? 0
        newState.voltage = Double(voltageRaw) / 1000.0

        // Ampere: InstantAmperage è un UInt (in raw) che rappresenta valore con segno
        // I valori negativi indicano scarica, positivi ricarica (convenzione Apple)
        let amperageRaw = info["InstantAmperage"] as? Int ?? 0
        newState.amperage = Double(amperageRaw) / 1000.0

        // Watt istantanei: positivo = consumo, negativo = carica (invertito per display intuitivo)
        newState.instantWatts = newState.voltage * abs(newState.amperage)
        if newState.isCharging { newState.instantWatts = -newState.instantWatts }

        // Temperatura batteria: Apple espone il valore in centesimi di Celsius
        if let tempRaw = info["Temperature"] as? Int {
            newState.temperatureCelsius = Double(tempRaw) / 100.0
        }

        // Temperatura sistema (CPU proximity) via IOHIDEventSystemClient — stesso metodo di Hot/iStat
        newState.systemTemperatureCelsius = readIOHIDTemperature() ?? newState.temperatureCelsius

        // Cicli
        newState.cycleCount = info["CycleCount"] as? Int ?? 0

        // Stato carica
        newState.isCharging         = info["IsCharging"] as? Bool ?? false
        newState.isExternalConnected = info["ExternalConnected"] as? Bool ?? false
        newState.isFullyCharged     = info["FullyCharged"] as? Bool ?? false

        // Calcola la stima del tempo per il 5% di cambiamento
        newState.minutesForFivePercentChange = calculateMinutesForNextDrop(currentPercentage: newState.percentage)

        state = newState
    }

    // MARK: - Private: IOKit
    private func readIOKitBatteryInfo() -> [String: Any]? {
        let serviceName = "AppleSmartBattery"

        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching(serviceName)
        )

        guard service != IO_OBJECT_NULL else {
            // Su Mac con Apple Silicon potrebbe essere sotto un altro nome
            return readAppleSiliconBattery()
        }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0)

        guard result == KERN_SUCCESS,
              let dict = properties?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return dict
    }

    private func readAppleSiliconBattery() -> [String: Any]? {
        // Fallback per Mac senza AppleSmartBattery (raro ma gestito)
        let service = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("IOPMPowerSource")
        )
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }

        var properties: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0)

        guard result == KERN_SUCCESS,
              let dict = properties?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        return dict
    }

    // MARK: - Private: Stima tempo al 5%
    private func calculateMinutesForNextDrop(currentPercentage: Int) -> Int? {
        let now = Date()
        percentageHistory.append((date: now, percentage: currentPercentage))

        // Mantieni solo gli ultimi N campioni (Default in init è 10, quindi copre circa 5 minuti continui a 30s)
        if percentageHistory.count > historyWindowCount {
            percentageHistory.removeSubrange(0..<(percentageHistory.count - historyWindowCount))
        }

        // Recuperiamo il campione più vecchio e quello attuale
        guard let oldest = percentageHistory.first, let newest = percentageHistory.last else { return nil }

        let deltaPercentage = oldest.percentage - newest.percentage
        let deltaTime = newest.date.timeIntervalSince(oldest.date) / 60.0 // in minuti

        // 1. Assicurati che sia passato abbastanza tempo per avere una stima reale
        // (Almeno 2.5 minuti di dati storici raccolti)
        guard deltaTime >= 2.5 else { return nil }

        // 2. Filtra le variazioni non significative (rumore di sensore o assenza variazione)
        // Se in X minuti è scesa/salita in modo non misurabile, considerala stabile
        guard abs(deltaPercentage) > 0 else { return nil }

        // Tasso: % per minuto
        let ratePerMinute = Double(abs(deltaPercentage)) / deltaTime
        
        // Evita divisioni per valori minuscoli che darebbero "5% in 900 ore"
        guard ratePerMinute > 0.001 else { return nil }

        let percentageToTarget = 5.0
        return Int(percentageToTarget / ratePerMinute)
    }

    // MARK: - Private: Lettura temperatura CPU via IOHIDEventSystemClient
    /// Legge i sensori termici tramite IOHIDEventSystemClient, identico a Hot/iStat Menus.
    /// Non richiede privilegi di root e funziona su Intel e Apple Silicon.
    private func readIOHIDTemperature() -> Double? {
        // Carichiamo IOKit.framework per accedere a IOHIDEventSystemClient
        guard let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        defer { dlclose(handle) }

        typealias CreateFn = @convention(c) (CFAllocator?) -> CFTypeRef
        typealias SetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
        typealias CopyServicesFn = @convention(c) (CFTypeRef) -> CFArray
        typealias ServiceGetEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> CFTypeRef?
        typealias EventGetFloatFn = @convention(c) (CFTypeRef, Int64) -> Double
        typealias EventGetTypeFn = @convention(c) (CFTypeRef) -> Int32

        guard
            let createPtr = dlsym(handle, "IOHIDEventSystemClientCreate"),
            let setMatchPtr = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
            let copyServPtr = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
            let svcEventPtr = dlsym(handle, "IOHIDServiceClientCopyEvent"),
            let evtFloatPtr = dlsym(handle, "IOHIDEventGetFloatValue"),
            let evtTypePtr = dlsym(handle, "IOHIDEventGetType")
        else { return nil }

        let clientCreate    = unsafeBitCast(createPtr,    to: CreateFn.self)
        let clientSetMatch  = unsafeBitCast(setMatchPtr,  to: SetMatchingFn.self)
        let clientCopyServs = unsafeBitCast(copyServPtr,  to: CopyServicesFn.self)
        let serviceGetEvent = unsafeBitCast(svcEventPtr,  to: ServiceGetEventFn.self)
        let eventGetFloat   = unsafeBitCast(evtFloatPtr,  to: EventGetFloatFn.self)
        let eventGetType    = unsafeBitCast(evtTypePtr,   to: EventGetTypeFn.self)

        // kIOHIDEventTypeTemperature = 15
        let kTemperatureType: Int32 = 15
        
        // Match base per sensori (Apple Silicon / SMC-like devices)
        let matchDict: [String: Any] = ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 0x0005]

        let client = clientCreate(kCFAllocatorDefault)
        clientSetMatch(client, matchDict as CFDictionary)
        let services = clientCopyServs(client)
        let count = CFArrayGetCount(services)

        var temps: [Double] = []
        for i in 0..<count {
            let service = CFArrayGetValueAtIndex(services, i)
            let rawSvc = unsafeBitCast(service, to: CFTypeRef.self)
            
            // Int64(15) è il required event type
            if let event = serviceGetEvent(rawSvc, Int64(kTemperatureType), 0, 0) {
                // Safeguard: controlliamo che l'evento sia effettivamente una temperature prima di estrarre float
                if eventGetType(event) == kTemperatureType {
                    let field: Int64 = (Int64(kTemperatureType) << 16) | 0
                    let temp = eventGetFloat(event, field)
                    // Finiamo per ignorare record fittizzi (ci sono a volte dei -1 per il thermal state)
                    if temp > 20.0 && temp < 120.0 {
                        temps.append(temp)
                    }
                }
            }
        }

        guard !temps.isEmpty else { return nil }
        // Restituisce la media di tutti i sensori termici trovati
        return temps.reduce(0, +) / Double(temps.count)
    }
}

// MARK: - Comparable clamp helper
private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        return min(max(self, range.lowerBound), range.upperBound)
    }
}


