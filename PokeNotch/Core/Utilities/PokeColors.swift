//
//  PokeColors.swift
//  PokeNotch
//
//  The app's purple palette. Every themed color in the UI comes from here.
//

import SwiftUI

nonisolated enum PokeColors {
    static let lavender = Color(hex: 0xEACCFC) // lightest
    static let lilac    = Color(hex: 0xD59EFA)
    static let orchid   = Color(hex: 0xC06EF7)
    static let violet   = Color(hex: 0xAB3DF5)
    static let primary  = Color(hex: 0x960DF2) // main accent
    static let deep     = Color(hex: 0x780AC2)
    static let deeper   = Color(hex: 0x5A0891)
    static let darkest  = Color(hex: 0x3C0561)

    /// XP / progress bar gradient.
    static let progress = [orchid, primary]
    /// Pulsing halo colors for pending states.
    static let encounterGlow = orchid
    static let evolutionGlow = lavender
    /// Success accent (caught / granted).
    static let success = violet
    /// Sparkle / shiny accent.
    static let sparkle = lilac
    /// Mega Evolution accents (rainbow-ish keystone gradient, kept muted).
    static let megaGlow = Color(hex: 0xF5C2E7)
    static let mega = [Color(hex: 0xF0A3C4), Color(hex: 0xA5B4FC), Color(hex: 0x99F6E4)]
}

extension Color {
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
