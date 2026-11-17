//
//  TypePalette.swift
//  PokeNotch
//
//  Canonical-ish colors for the 18 Pokémon types, used to tint type-synergy chips.
//

import SwiftUI

nonisolated enum TypePalette {
    private static let colors: [String: UInt] = [
        "normal": 0xA8A77A, "fire": 0xEE8130, "water": 0x6390F0, "electric": 0xF7D02C,
        "grass": 0x7AC74C, "ice": 0x96D9D6, "fighting": 0xC22E28, "poison": 0xA33EA1,
        "ground": 0xE2BF65, "flying": 0xA98FF3, "psychic": 0xF95587, "bug": 0xA6B91A,
        "rock": 0xB6A136, "ghost": 0x735797, "dragon": 0x6F35FC, "dark": 0x705746,
        "steel": 0xB7B7CE, "fairy": 0xD685AD,
    ]

    private static let icons: [String: String] = [
        "normal": "circle.fill", "fire": "flame.fill", "water": "drop.fill", "electric": "bolt.fill",
        "grass": "leaf.fill", "ice": "snowflake", "fighting": "figure.boxing", "poison": "aqi.medium",
        "ground": "mountain.2.fill", "flying": "wind", "psychic": "eye.fill", "bug": "ladybug.fill",
        "rock": "circle.hexagongrid.fill", "ghost": "theatermasks.fill", "dragon": "lizard.fill",
        "dark": "moon.fill", "steel": "shield.fill", "fairy": "sparkles",
    ]

    /// SF Symbol standing in for a type's emblem (badges, chips).
    static func icon(_ type: String) -> String { icons[type.lowercased()] ?? "circle.fill" }

    static func color(_ type: String) -> Color {
        Color(hex: colors[type.lowercased()] ?? 0x888888)
    }
}
