// AppColors.swift
// BatteryLens — Sistema di colori e tema custom

import SwiftUI

// MARK: - Hex Color Helper
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(.sRGB,
                  red:   Double(r) / 255,
                  green: Double(g) / 255,
                  blue:  Double(b) / 255,
                  opacity: Double(a) / 255)
    }
}

// MARK: - Brand Palette
extension Color {
    // Brand tokens
    static let brandBlack  = Color(hex: "343434")  // Graphite
    static let brandIndigo = Color(hex: "2F3061")  // Twilight Indigo
    static let brandGreen  = Color(hex: "37FF8B")  // Spring Green
    static let brandBlush  = Color(hex: "FF4365")  // Hot Fuchsia
    static let brandPeach  = Color(hex: "F9C784")  // Apricot Cream

    // Battery semantic colors
    static let batteryGreen  = Color(hex: "37FF8B")  // Spring Green
    static let batteryYellow = Color(hex: "F9C784")  // Apricot Cream (avviso)
    static let batteryRed    = Color(hex: "FF4365")  // Hot Fuchsia (critico)
    static let accentBlue    = Color(hex: "2F3061")  // Twilight Indigo come accento

    static func batteryColor(for percentage: Int) -> Color {
        switch percentage {
        case 51...100: return .batteryGreen
        case 21...50:  return .batteryYellow
        default:       return .batteryRed
        }
    }
}
