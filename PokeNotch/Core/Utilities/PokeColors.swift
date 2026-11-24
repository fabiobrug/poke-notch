//
//  PokeColors.swift
//  PokeNotch
//
//  The app's accent palette (Pokémon-game reds, gold, sky). Every themed color in
//  the UI comes from here.
//

import SwiftUI

nonisolated enum PokeColors {
    // Pokémon-game accents (Poké Ball red, gold, sky) — the old purple ramp read
    // as generic "app UI". Names are kept so every call site follows along.
    static let lavender = Color(hex: 0xF5E3A6) // lightest — pale gold
    static let lilac    = Color(hex: 0xF0C04A) // gold (candy, stars, highlights)
    static let orchid   = Color(hex: 0xF0805F) // salmon
    static let violet   = Color(hex: 0xE5432D)
    static let primary  = Color(hex: 0xE5432D) // main accent — Poké Ball red
    static let deep     = Color(hex: 0xB8321F)
    static let deeper   = Color(hex: 0x8C2416)
    static let darkest  = Color(hex: 0x5A160C)

    /// XP / progress bar color (EXP blue).
    static let progress = [Color(hex: 0x3D9BE9), Color(hex: 0x3D9BE9)]
    /// Pulsing halo colors for pending states.
    static let encounterGlow = Color(hex: 0x5CC8F0)
    static let evolutionGlow = lavender
    /// Success accent (caught / granted).
    static let success = Color(hex: 0x4CC764)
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
