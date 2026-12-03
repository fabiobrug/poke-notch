//
//  DockLook.swift
//  PokeNotch
//
//  How the PokéDock looks: a theme (Liquid Glass, Frosted, Poké Ball, Ultra
//  Ball, Partner…) plus every knob behind it (surface, tint, strength, corners,
//  border, glow, shine, tiles), like PrimoDock's themes and custom theme.
//  Pure values; the view layer turns them into glass, blur and paint.
//

import Foundation

/// What the bar is made of.
nonisolated enum DockSurface: String, Codable, Sendable, CaseIterable {
    /// macOS 26 Liquid Glass (what the Dock itself uses).
    case liquidGlass
    /// The see-through Liquid Glass variant.
    case clearGlass
    /// Behind-window blur, thin to thick.
    case frostedThin, frosted, frostedThick
    /// A flat color (the tint) at the chosen strength.
    case solid
    /// No bar at all: the icons float.
    case none

    var title: String {
        switch self {
        case .liquidGlass: "GLASS"
        case .clearGlass: "CLEAR GLASS"
        case .frostedThin: "FROST THIN"
        case .frosted: "FROST"
        case .frostedThick: "FROST THICK"
        case .solid: "SOLID"
        case .none: "NONE"
        }
    }

    var isGlass: Bool { self == .liquidGlass || self == .clearGlass }
    var isFrosted: Bool { self == .frostedThin || self == .frosted || self == .frostedThick }
}

/// The bar's color.
nonisolated enum DockTint: String, Codable, Sendable, CaseIterable {
    case none, black, white, navy, red, blue, gold, green, purple, pink, partner

    var title: String {
        switch self {
        case .none: "NONE"
        case .partner: "PARTNER TYPE"
        default: rawValue.uppercased()
        }
    }

    /// RGB (0…1); nil for none/partner (partner is resolved from the Pokémon's type).
    var rgb: (r: Double, g: Double, b: Double)? {
        switch self {
        case .none, .partner: nil
        case .black: (0.02, 0.03, 0.05)
        case .white: (0.96, 0.97, 0.98)
        case .navy: (0.09, 0.13, 0.19)
        case .red: (0.90, 0.26, 0.18)
        case .blue: (0.24, 0.55, 0.91)
        case .gold: (0.94, 0.75, 0.29)
        case .green: (0.30, 0.78, 0.39)
        case .purple: (0.55, 0.36, 0.84)
        case .pink: (0.95, 0.48, 0.66)
        }
    }
}

nonisolated enum DockBorder: String, Codable, Sendable, CaseIterable {
    case none, hairline, light, accent, game

    var title: String {
        switch self {
        case .none: "NONE"
        case .hairline: "HAIRLINE"
        case .light: "WHITE"
        case .accent: "COLOR"
        case .game: "GAME FRAME"
        }
    }
}

nonisolated enum DockGlow: String, Codable, Sendable, CaseIterable {
    case none, shadow, soft, strong

    var title: String { rawValue.uppercased() }
}

nonisolated enum DockTileStyle: String, Codable, Sendable, CaseIterable {
    case dark, glass, clear, game

    var title: String {
        switch self {
        case .dark: "DARK"
        case .glass: "GLASS"
        case .clear: "CLEAR"
        case .game: "GAME"
        }
    }
}

/// Every knob of the dock's look.
nonisolated struct DockLook: Codable, Sendable, Equatable {
    var surface: DockSurface = .liquidGlass
    var tint: DockTint = .none
    /// Tint strength / solid opacity, 0…1.
    var strength: Double = 0.3
    /// Corner radius in points (capped at half the bar height = capsule).
    var corner: Double = 18
    var border: DockBorder = .none
    var glow: DockGlow = .none
    /// A light sheen on the top half (a glossy shelf).
    var shine = false
    var tiles: DockTileStyle = .dark
    /// Whether any of its colors comes from your partner's type.
    var usesPartner: Bool { tint == .partner || accent == .partner }
    /// Border/glow color (none = the tint's).
    var accent: DockTint = .none

    static let strengths: [Double] = [0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.55, 0.6, 0.7, 0.8, 0.9, 1]
    static let corners: [Double] = [0, 6, 12, 18, 24, 999]

    init(surface: DockSurface = .liquidGlass, tint: DockTint = .none, strength: Double = 0.3, corner: Double = 18,
         border: DockBorder = .none, glow: DockGlow = .none, shine: Bool = false, tiles: DockTileStyle = .dark,
         accent: DockTint = .none) {
        self.surface = surface
        self.tint = tint
        self.strength = Self.clamp(strength)
        self.corner = corner
        self.border = border
        self.glow = glow
        self.shine = shine
        self.tiles = tiles
        self.accent = accent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        surface = c.value(.surface, or: .liquidGlass)
        tint = c.value(.tint, or: .none)
        strength = Self.clamp(c.value(.strength, or: 0.3))
        corner = max(0, c.value(.corner, or: 18))
        border = c.value(.border, or: .none)
        glow = c.value(.glow, or: .none)
        shine = c.value(.shine, or: false)
        tiles = c.value(.tiles, or: .dark)
        accent = c.value(.accent, or: .none)
    }

    static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }

    /// The radius actually drawn for a bar `height` tall.
    func cornerRadius(height: Double) -> Double { min(corner, height / 2) }

    static func cornerTitle(_ value: Double) -> String { value >= 999 ? "ROUND" : "\(Int(value))" }
}

/// Ready-made looks. Picking one copies its look; every knob can still be tuned.
nonisolated enum DockTheme: String, Codable, Sendable, CaseIterable {
    case liquidGlass, clearGlass, smoked, frosted, midnight, pokeBall, greatBall, ultraBall,
         masterBall, premierBall, duskBall, partner, poketch, floating

    var title: String {
        switch self {
        case .liquidGlass: "LIQUID GLASS"
        case .clearGlass: "CLEAR GLASS"
        case .smoked: "SMOKED"
        case .frosted: "FROSTED"
        case .midnight: "MIDNIGHT"
        case .pokeBall: "POKÉ BALL"
        case .greatBall: "GREAT BALL"
        case .ultraBall: "ULTRA BALL"
        case .masterBall: "MASTER BALL"
        case .premierBall: "PREMIER BALL"
        case .duskBall: "DUSK BALL"
        case .partner: "PARTNER"
        case .poketch: "POKÉTCH"
        case .floating: "FLOATING"
        }
    }

    var look: DockLook {
        switch self {
        case .liquidGlass: DockLook()
        case .clearGlass: DockLook(surface: .clearGlass, strength: 0.2, border: .hairline)
        case .smoked: DockLook(surface: .liquidGlass, tint: .black, strength: 0.6)
        case .frosted: DockLook(surface: .frosted, tint: .white, strength: 0.1, border: .hairline, tiles: .glass)
        case .midnight: DockLook(surface: .solid, tint: .navy, strength: 0.88, corner: 14, border: .hairline, glow: .shadow)
        case .pokeBall: DockLook(surface: .liquidGlass, tint: .red, strength: 0.55, corner: 999, border: .light, shine: true)
        case .greatBall: DockLook(surface: .liquidGlass, tint: .blue, strength: 0.55, corner: 999, border: .accent, shine: true)
        case .ultraBall: DockLook(surface: .liquidGlass, tint: .black, strength: 0.6, corner: 14, border: .accent, glow: .soft, accent: .gold)
        case .masterBall: DockLook(surface: .liquidGlass, tint: .purple, strength: 0.55, corner: 18, border: .accent, glow: .soft, shine: true)
        case .premierBall: DockLook(surface: .frostedThin, tint: .white, strength: 0.35, corner: 999, border: .accent, accent: .red)
        case .duskBall: DockLook(surface: .frostedThick, tint: .green, strength: 0.3, corner: 12, glow: .shadow)
        case .partner: DockLook(surface: .liquidGlass, tint: .partner, strength: 0.5, corner: 18, border: .accent, glow: .soft)
        case .poketch: DockLook(surface: .solid, tint: .navy, strength: 0.95, corner: 12, border: .game, glow: .shadow, tiles: .game)
        case .floating: DockLook(surface: .none, strength: 0, corner: 18, glow: .shadow, tiles: .glass)
        }
    }

}
