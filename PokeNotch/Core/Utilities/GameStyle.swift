//
//  GameStyle.swift
//  PokeNotch
//
//  The shared "game UI" look used across every screen (born in Battles/Raids):
//  dark panels lit by a type color, sprites standing on glowing platforms, heavy
//  uppercase section labels, capsule chips and game-style progress bars.
//

import SwiftUI

// MARK: - Panels & tiles

/// A dark panel with a soft colored glow and a hairline border.
private struct GamePanel: ViewModifier {
    var tint: Color
    var glow: UnitPoint?
    var radius: CGFloat
    var strength: Double

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                LinearGradient(colors: [Color.black.opacity(0.6), tint.opacity(0.06 * strength)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let glow {
                    RadialGradient(colors: [tint.opacity(0.13 * strength), .clear],
                                   center: glow, startRadius: 4, endRadius: 160)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
        }
    }
}

/// A smaller tile (list rows, grid cells) tinted from the leading edge.
private struct GameTile: ViewModifier {
    var tint: Color
    var selected: Bool
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(selected ? 0.12 : 0.05), Color.white.opacity(0.025)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(selected ? tint.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: selected ? tint.opacity(0.18) : .clear, radius: 5)
    }
}

extension View {
    func gamePanel(tint: Color = PokeColors.primary, glow: UnitPoint? = nil,
                   radius: CGFloat = 14, strength: Double = 1) -> some View {
        modifier(GamePanel(tint: tint, glow: glow, radius: radius, strength: strength))
    }

    func gameTile(tint: Color = PokeColors.primary, selected: Bool = false, radius: CGFloat = 10) -> some View {
        modifier(GameTile(tint: tint, selected: selected, radius: radius))
    }
}

// MARK: - Labels & chips

/// Heavy uppercase label ("RAID BOSS", "DAILY QUESTS").
struct SectionLabel: View {
    let text: String
    var icon: String?
    var color: Color = PokeColors.lilac

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 8, weight: .black)) }
            Text(text.uppercased()).font(.system(size: 9, weight: .black)).tracking(0.6)
        }
        .foregroundStyle(color)
    }
}

/// Neutral capsule chip (stat, reward, hint).
struct GameChip: View {
    let text: String
    var icon: String?
    var color: Color = .secondary
    var filled = false

    var body: some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon).font(.system(size: 7, weight: .bold)) }
            Text(text).font(.system(size: 8, weight: .semibold))
        }
        .padding(.horizontal, 6).padding(.vertical, 2.5)
        .background(Capsule().fill(filled ? color.opacity(0.1) : Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(filled ? color.opacity(0.22) : .clear, lineWidth: 0.5))
        .foregroundStyle(color)
    }
}

/// A level badge in the game style.
struct LevelBadge: View {
    let level: Int
    var tint: Color = PokeColors.primary

    var body: some View {
        Text("Lv \(level)")
            .font(.system(size: 9, weight: .heavy).monospacedDigit())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .overlay(Capsule().strokeBorder(tint.opacity(0.3), lineWidth: 0.5))
    }
}

// MARK: - Bars

/// Game-style progress bar (XP, quests, focus) — same shape as the HP bar.
struct GameBar: View {
    let fraction: Double
    var colors: [Color] = PokeColors.progress
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.45))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, geo.size.width * min(1, max(0, fraction))))
                    .shadow(color: (colors.last ?? .clear).opacity(0.25), radius: 2)
            }
        }
        .frame(height: height)
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
    }
}

// MARK: - Sprite stage

/// A sprite standing on a glowing battle platform, lit by its type color.
struct PokemonStage: View {
    let path: String?
    var types: [String] = []
    var size: CGFloat = 64
    var flipped = false
    var idle = true
    var glow = true

    private var color: Color { TypePalette.color(types.first ?? "normal") }

    var body: some View {
        ZStack(alignment: .bottom) {
            if glow {
                Circle()
                    .fill(RadialGradient(colors: [color.opacity(0.14), .clear], center: .center,
                                         startRadius: 2, endRadius: size * 0.7))
                    .frame(width: size * 1.4, height: size * 1.4)
                    .offset(y: size * 0.2)
            }
            BattlePlatform(color: color, width: size * 1.1)
                .offset(y: size * 0.06)
            SpriteImage(path: path, size: size)
                .scaleEffect(x: flipped ? -1 : 1, y: 1)
                .pokemonIdle(amplitude: size / 40, enabled: idle)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 2)
        }
        .frame(width: size * 1.2, height: size * 1.1, alignment: .bottom)
    }
}

extension OwnedPokemon {
    /// The Pokémon's primary type color (drives tints across the UI).
    var typeColor: Color { TypePalette.color(types.first ?? "normal") }
}

// MARK: - Buttons

/// Game-style button. Unlike the system bordered styles it never greys out when the
/// (non-activating) notch panel isn't the key window.
struct GameButtonStyle: ButtonStyle {
    var tint: Color = PokeColors.primary
    var prominent = true
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        GameButtonBody(configuration: configuration, tint: tint, prominent: prominent, compact: compact)
    }
}

/// A parallelogram (the slanted shapes all over Sword/Shield's UI).
struct SlantedShape: Shape {
    /// Horizontal slant as a fraction of the height.
    var slant: CGFloat = 0.35

    func path(in rect: CGRect) -> Path {
        let dx = rect.height * slant
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + dx, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - dx, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// The games' bold selection cursor ›.
struct PokeCursor: View {
    var color: Color = .white
    var size: CGFloat = 12

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: size, weight: .black))
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
    }
}

/// Sword/Shield command button. Prominent: a white pill with black bold text and a
/// slanted accent tab at the right end (like Fight / Pokémon / Run). Secondary: the
/// same pill in dark. Hover = "selected": it inverts and the › cursor points at it.
private struct GameButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let prominent: Bool
    let compact: Bool

    @State private var hovering = false

    var body: some View {
        let active = (hovering || configuration.isPressed) && isEnabled
        let light = prominent != active // prominent → white until selected; secondary → white when selected
        let height: CGFloat = compact ? 22 : 28
        HStack(spacing: 0) {
            configuration.label
                .font(.system(size: compact ? 10.5 : 12.5, weight: .bold))
                .lineLimit(1)
                .padding(.leading, compact ? 11 : 15)
                .padding(.trailing, compact ? 8 : 10)
            SlantedShape(slant: 0.45)
                .fill(tint.opacity(prominent ? 1 : 0.85))
                .overlay(SlantedShape(slant: 0.45).fill(LinearGradient(colors: [Color.white.opacity(0.3), .clear],
                                                                        startPoint: .top, endPoint: .bottom)))
                .frame(width: compact ? 16 : 22)
                .padding(.trailing, -4)
        }
        .frame(height: height)
        .foregroundStyle(light ? Color(hex: 0x111111) : .white)
        .background(Capsule().fill(light ? Color(hex: 0xF4F4F5) : Color(hex: 0x141416)))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(light ? Color.black.opacity(0.15) : Color.white.opacity(active ? 0.9 : 0.22),
                                        lineWidth: active ? 1.5 : 1))
        .overlay(alignment: .leading) {
            if active { PokeCursor(size: compact ? 9 : 11).offset(x: compact ? -9 : -12) }
        }
        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .opacity(isEnabled ? 1 : 0.4)
        .animation(.easeOut(duration: 0.12), value: active)
        .contentShape(Capsule())
        .onHover { hovering = $0 }
    }
}

extension ButtonStyle where Self == GameButtonStyle {
    /// Filled, glowing primary action.
    static func game(_ tint: Color = PokeColors.primary, compact: Bool = false) -> GameButtonStyle {
        GameButtonStyle(tint: tint, prominent: true, compact: compact)
    }
    /// Quiet secondary action.
    static func gameSecondary(_ tint: Color = PokeColors.primary, compact: Bool = false) -> GameButtonStyle {
        GameButtonStyle(tint: tint, prominent: false, compact: compact)
    }
}

// MARK: - Looping animation (transaction-safe)

/// A looping 0…1 value driven by the clock instead of `withAnimation(.repeatForever)`.
/// A repeatForever transaction started in `onAppear` also captures whatever else
/// changes in that transaction (tab switches, the notch resizing), which then
/// re-animates forever and starves the main thread. This stays confined to `content`.
struct LoopingPhase<Content: View>: View {
    enum Curve { case pulse, linear }

    var period: Double
    var curve: Curve = .pulse
    var active = true
    @ViewBuilder var content: (Double) -> Content

    var body: some View {
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                content(phase(at: context.date))
            }
        } else {
            content(0)
        }
    }

    private func phase(at date: Date) -> Double {
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        switch curve {
        case .linear: return t
        case .pulse: return (sin(t * 2 * .pi - .pi / 2) + 1) / 2
        }
    }
}

// MARK: - Pokémon palette accents

enum PokeGameColors {
    /// The games' command colors (Gen 5 touch menu).
    static let fight = Color(hex: 0xDC2626)
    static let bag = Color(hex: 0xCA8A04)
    static let pokemon = Color(hex: 0x16A34A)
    static let run = Color(hex: 0x2563EB)
    /// EXP bar blue.
    static let exp = [Color(hex: 0x38BDF8), Color(hex: 0x0EA5E9)]
}

/// Shared battle backdrop: dark gradient lit by both sides' type colors and soft
/// diagonal beams. Decorative only (never takes clicks).
struct ArenaBackground: View {
    var left: Color
    var right: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [left.opacity(0.14), Color.black.opacity(0.9), right.opacity(0.14)],
                           startPoint: .bottomLeading, endPoint: .topTrailing)
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.02))
                    .frame(width: 30, height: 400)
                    .rotationEffect(.degrees(35))
                    .offset(x: CGFloat(i) * 120 - 120)
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}
