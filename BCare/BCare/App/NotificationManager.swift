// NotificationManager.swift
// BatteryLens — Gestione delle notifiche locali (UNUserNotificationCenter)

import Foundation
import UserNotifications
import Combine

class NotificationManager {
    static let shared = NotificationManager()
    
    private var hasNotifiedLowBattery = false
    private var hasNotifiedFullCharge = false
    
    private init() {}
    
    func requestAuthorization() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if granted {
                print("Notifiche autorizzate")
            } else if let err = error {
                print("Errore autorizzazione notifiche: \(err)")
            }
        }
    }
    
    func checkAndNotifyIfNeeded(currentPercentage: Int, isCharging: Bool, threshold: Int, notifyLow: Bool, notifyFull: Bool) {
        
        // --- Low Battery Check ---
        if notifyLow, currentPercentage <= threshold, !isCharging {
            if !hasNotifiedLowBattery {
                sendNotification(
                    id: "low_battery",
                    title: "Batteria Scarica",
                    body: "La batteria è al \(currentPercentage)%. Collega l'alimentazione."
                )
                hasNotifiedLowBattery = true
            }
        } else if isCharging || currentPercentage > threshold {
            // Reset se è in carica o è sopra soglia
            hasNotifiedLowBattery = false
        }
        
        // --- Full Charge Check ---
        if notifyFull, currentPercentage == 100, isCharging {
            if !hasNotifiedFullCharge {
                sendNotification(
                    id: "full_charge",
                    title: "Carica Completa",
                    body: "La batteria è al 100%. Puoi scollegare l'alimentazione."
                )
                hasNotifiedFullCharge = true
            }
        } else if !isCharging || currentPercentage < 100 {
            // Reset se si scarica o non è in carica
            hasNotifiedFullCharge = false
        }
    }
    
    private func sendNotification(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request) { error in
            if let e = error {
                print("Errore invio notifica: \(e.localizedDescription)")
            }
        }
    }
}
