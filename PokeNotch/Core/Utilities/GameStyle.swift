//
//  GameStyle.swift
//  PokeNotch
//
//  The shared "game UI" look used across every screen (born in Battles/Raids):
//  dark panels lit by a type color, sprites standing on glowing platforms, heavy
//  uppercase section labels, capsule chips and game-style progress bars.
//

import SwiftUI

// MARK: - Game palette & type

/// The handheld-game look: solid dark-navy windows with light frames, Poké Ball
/// red for selection, EXP blue and gold accents. Flat colors — no glows, no
/// gradients — so screens read like a game menu instead of a dashboard.
enum PokeUI {
    /// Window fill and the alternate (striped) row fill.
    static let panel = Color(hex: 0x182030)
    static let panelAlt = Color(hex: 0x1F293B)
    /// Label cells in info tables ("NO.", "TYPE"…).
    static let cell = Color(hex: 0x33435F)
    /// Light window frame and the dark inner keyline.
    static let frame = Color(hex: 0xE4E9F0)
    static let keyline = Color(hex: 0x4A5B7A)
    static let ink = Color(hex: 0x070A10)
    static let text = Color(hex: 0xF3F5F8)
    static let dim = Color(hex: 0x8B97AB)
    /// Selection / cursor red, EXP blue, money-and-stars gold.
    static let red = Color(hex: 0xE5432D)
    static let blue = Color(hex: 0x3D9BE9)
    static let gold = Color(hex: 0xF0C04A)
    static let green = Color(hex: 0x4CC764)
}

extension Font {
    /// The game font: Silom, the chunky screen face bundled with macOS (in
    /// /System/Library/Fonts/Supplemental). It runs wide, so it is set a bit smaller.
    static func poke(_ size: CGFloat) -> Font { .custom("Silom", size: (size * 0.9).rounded(.toNearestOrEven)) }
}

extension View {
    /// Light game text with the 1px dark drop shadow every handheld game uses.
    func pokeTextShadow(_ on: Bool = true) -> some View {
        shadow(color: on ? PokeUI.ink.opacity(0.95) : .clear, radius: 0, x: 1, y: 1)
    }
}

// MARK: - Windows, panels & tiles

/// The games' window: solid fill, a thick light frame and a thin inner keyline.
/// `bright` = the white frame of text boxes and main windows; otherwise a
/// subdued frame for secondary panels.
private struct PokeWindowFrame: ViewModifier {
    var fill: Color
    var bright: Bool
    var radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius).fill(fill))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius)
                .strokeBorder(bright ? PokeUI.frame : PokeUI.frame.opacity(0.22), lineWidth: bright ? 2 : 1.5))
            .overlay(RoundedRectangle(cornerRadius: max(1, radius - 3))
                .strokeBorder(bright ? PokeUI.keyline : PokeUI.ink.opacity(0.7), lineWidth: 1)
                .padding(bright ? 3 : 2))
    }
}

/// A panel: game window with a subdued frame, filled with a whisper of `tint`.
private struct GamePanel: ViewModifier {
    var tint: Color
    var radius: CGFloat
    var strength: Double

    func body(content: Content) -> some View {
        // Flat type tint under the content, kept very low (the UI stays dark).
        content
            .background(RoundedRectangle(cornerRadius: min(radius, 9)).fill(tint.opacity(0.05 * strength)))
            .modifier(PokeWindowFrame(fill: PokeUI.panel, bright: false, radius: min(radius, 9)))
    }
}

/// A smaller tile (list rows, grid cells): flat fill; selected = white frame.
private struct GameTile: ViewModifier {
    var tint: Color
    var selected: Bool
    var radius: CGFloat

    func body(content: Content) -> some View {
        let r = min(radius, 7)
        content
            .background(RoundedRectangle(cornerRadius: r).fill(selected ? PokeUI.panelAlt : PokeUI.panel))
            .overlay(RoundedRectangle(cornerRadius: r).fill(tint.opacity(selected ? 0.08 : 0.03)).allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: r)
                .strokeBorder(selected ? PokeUI.frame : PokeUI.frame.opacity(0.14), lineWidth: selected ? 2 : 1))
    }
}

extension View {
    /// Secondary panel. `glow` is ignored (kept for call-site compatibility): the
    /// game look is flat.
    func gamePanel(tint: Color = PokeColors.primary, glow: UnitPoint? = nil,
                   radius: CGFloat = 14, strength: Double = 1) -> some View {
        modifier(GamePanel(tint: tint, radius: radius, strength: strength))
    }

    func gameTile(tint: Color = PokeColors.primary, selected: Bool = false, radius: CGFloat = 10) -> some View {
        modifier(GameTile(tint: tint, selected: selected, radius: radius))
    }

    /// A main window with the white text-box frame.
    func pokeWindow(fill: Color = PokeUI.panel, radius: CGFloat = 8) -> some View {
        modifier(PokeWindowFrame(fill: fill, bright: true, radius: radius))
    }

    /// A scene window (arena, VS stage): the art fills it edge to edge, clipped to
    /// the same rounded white frame as every other window.
    func pokeStage(radius: CGFloat = 8) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(PokeUI.frame, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: radius))
    }
}

// MARK: - Cursor, labels & chips

/// The games' solid ▶ selection cursor.
struct PokeArrow: View {
    var color: Color = PokeUI.red
    var size: CGFloat = 7

    var body: some View {
        Triangle()
            .fill(color)
            .overlay(Triangle().stroke(PokeUI.ink.opacity(0.6), lineWidth: 0.75))
            .frame(width: size * 0.8, height: size)
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
    }
}

/// Section heading ("YOUR TEAM"): game font, light, with a red ▶. The `icon`
/// parameter is accepted but not drawn — headings are words, like in the games.
struct SectionLabel: View {
    let text: String
    var icon: String?
    var color: Color = PokeUI.text

    var body: some View {
        HStack(spacing: 4) {
            PokeArrow(size: 6)
            Text(text.uppercased()).font(.poke(10)).tracking(0.3)
                .foregroundStyle(color == PokeColors.lilac ? PokeUI.text : color)
                .pokeTextShadow()
        }
    }
}

/// A small tag (stat, reward, hint): square-ish plate in the game font.
struct GameChip: View {
    let text: String
    var icon: String?
    var color: Color = .secondary
    var filled = false

    var body: some View {
        HStack(spacing: 3) {
            if let icon {
                if icon == "birthday.cake.fill" || icon == "candy" {
                    CandyIcon(size: 9)
                } else {
                    Image(systemName: icon).font(.system(size: 7, weight: .bold))
                }
            }
            Text(text).font(.poke(9.5)).lineLimit(1)
        }
        .padding(.horizontal, 6).frame(height: 16)
        .background(RoundedRectangle(cornerRadius: 3).fill(filled ? PokeUI.panelAlt : PokeUI.panel))
        .overlay(RoundedRectangle(cornerRadius: 3)
            .strokeBorder(filled ? color.opacity(0.55) : PokeUI.frame.opacity(0.16), lineWidth: 1))
        .foregroundStyle(filled ? color : PokeUI.text.opacity(0.85))
    }
}

/// "Lv100" in the game font.
struct LevelBadge: View {
    let level: Int
    var tint: Color = PokeColors.primary

    var body: some View {
        LevelText(level: level, size: 11)
    }
}

/// The games' level mark: a small "Lv" glued to the number.
struct LevelText: View {
    let level: Int
    var size: CGFloat = 12
    var color: Color = PokeUI.text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Lv").font(.poke(size * 0.72))
            Text("\(level)").font(.poke(size))
        }
        .foregroundStyle(color)
        .pokeTextShadow()
        .fixedSize()
    }
}

/// A wrapped candy (two twisted ends), drawn flat like an item icon.
struct CandyIcon: View {
    var size: CGFloat = 10
    var color: Color = Color(hex: 0xF27BA8)

    var body: some View {
        ZStack {
            HStack(spacing: size * 0.38) {
                Wrapper().fill(color.opacity(0.85)).frame(width: size * 0.3, height: size * 0.5)
                    .scaleEffect(x: -1)
                Wrapper().fill(color.opacity(0.85)).frame(width: size * 0.3, height: size * 0.5)
            }
            Ellipse().fill(color)
                .overlay(Ellipse().fill(Color.white.opacity(0.55)).frame(width: size * 0.18, height: size * 0.12)
                    .offset(x: -size * 0.1, y: -size * 0.08))
                .overlay(Ellipse().strokeBorder(PokeUI.ink.opacity(0.7), lineWidth: max(0.6, size * 0.07)))
                .frame(width: size * 0.62, height: size * 0.5)
        }
        .frame(width: size * 1.25, height: size)
        .accessibilityHidden(true)
    }

    private struct Wrapper: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.closeSubpath()
            return p
        }
    }
}

/// A page header with ◀ ▶ to flip pages ("BOX 1", "KANTO"): a small framed
/// window in the game font, the accent as a bottom stripe.
struct PokePagePlate: View {
    let title: String
    var detail: String? = nil
    var accent: Color = PokeUI.red
    var width: CGFloat = 112
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onPrevious) { PokeArrow(color: PokeUI.frame, size: 8).scaleEffect(x: -1) }
                .buttonStyle(.plain).frame(width: 18, height: 22).contentShape(Rectangle())
                .accessibilityLabel("Previous")
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title).font(.poke(12.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                if let detail { Text(detail).font(.poke(8.5)).foregroundStyle(PokeUI.dim) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            Button(action: onNext) { PokeArrow(color: PokeUI.frame, size: 8) }
                .buttonStyle(.plain).frame(width: 18, height: 22).contentShape(Rectangle())
                .accessibilityLabel("Next")
        }
        .frame(width: width, height: 22)
        .background(alignment: .bottom) { Rectangle().fill(accent).frame(height: 3).padding(.horizontal, 3).padding(.bottom, 3) }
        .pokeWindow(fill: PokeUI.panelAlt, radius: 5)
    }
}

/// A screen's own pages (League: Gym / Challengers…, Battle: Raid / Gyms…): one
/// dark slot across the whole width, split into equal segments; the page you're on
/// is a framed plate inside it. `leading` (e.g. the League's region) sits at the
/// slot's start behind a divider. Deliberately unlike the home menu above it, so
/// the two levels read apart.
struct PokeSegmentBar<ID: Hashable, Leading: View>: View {
    struct Item {
        let id: ID
        let title: String
        var short: String? = nil
        /// A count to flag (challengers waiting…); hidden when 0.
        var badge = 0
    }

    let items: [Item]
    @Binding var selection: ID
    var height: CGFloat = 22
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(short: false)
            bar(short: true)
        }
    }

    private func bar(short: Bool) -> some View {
        HStack(spacing: 2) {
            if Leading.self != EmptyView.self {
                leading()
                Rectangle().fill(PokeUI.keyline).frame(width: 1).padding(.vertical, 3)
                    .padding(.trailing, 1)
            }
            ForEach(items, id: \.id) { item in
                Segment(title: short ? (item.short ?? item.title) : item.title, badge: item.badge,
                        selected: selection == item.id) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { selection = item.id }
                }
                .help(item.title)
                .accessibilityLabel(item.badge > 0 ? "\(item.title) (\(item.badge))" : item.title)
            }
        }
        .padding(2)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 6).fill(PokeUI.panel.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(PokeUI.keyline.opacity(0.9), lineWidth: 1))
    }

    private struct Segment: View {
        let title: String
        let badge: Int
        let selected: Bool
        let action: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: 4) {
                    Text(title).font(.poke(10)).fixedSize()
                        .foregroundStyle(selected ? PokeUI.text : (hovering ? PokeUI.text.opacity(0.85) : PokeUI.dim))
                        .pokeTextShadow()
                    if badge > 0 {
                        Text("\(badge)").font(.poke(8).monospacedDigit()).foregroundStyle(.white)
                            .padding(.horizontal, 4).frame(minWidth: 13, minHeight: 12)
                            .background(Capsule().fill(PokeUI.red))
                            .fixedSize()
                    }
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 4).fill(PokeUI.cell)
                        RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.frame, lineWidth: 1.5)
                    } else if hovering {
                        RoundedRectangle(cornerRadius: 4).fill(PokeUI.panelAlt)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

extension PokeSegmentBar where Leading == EmptyView {
    init(items: [Item], selection: Binding<ID>, height: CGFloat = 22) {
        self.init(items: items, selection: selection, height: height) { EmptyView() }
    }
}

/// A command in a game menu list ("MAKE PARTNER", "TRANSFER"…): plain words in
/// the game font; the ▶ cursor and a highlight appear on the one you point at.
struct PokeMenuItemStyle: ButtonStyle {
    var size: CGFloat = 11
    var color: Color = PokeUI.text

    func makeBody(configuration: Configuration) -> some View {
        Item(configuration: configuration, size: size, color: color)
    }

    private struct Item: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        let color: Color
        @State private var hovering = false

        var body: some View {
            let active = (hovering || configuration.isPressed) && isEnabled
            HStack(spacing: 5) {
                PokeArrow(size: 7).opacity(active ? 1 : 0)
                configuration.label
                    .font(.poke(size))
                    .foregroundStyle(isEnabled ? color : PokeUI.dim.opacity(0.7))
                    .pokeTextShadow(isEnabled)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 3).fill(active ? PokeUI.panelAlt : .clear))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(active ? PokeUI.frame.opacity(0.7) : .clear, lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
        }
    }
}

// MARK: - Bars

/// Game-style bar (EXP, quests…): flat fill in a dark track with a light rim,
/// the same build as the HP bar.
struct GameBar: View {
    let fraction: Double
    var colors: [Color] = [PokeUI.blue]
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2).fill(PokeUI.ink.opacity(0.85))
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(colors.last ?? PokeUI.blue)
                    .overlay(alignment: .top) {
                        // The lighter top half every game bar has.
                        Rectangle().fill(Color.white.opacity(0.28)).frame(height: max(1, height * 0.35))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: height / 2))
                    .frame(width: max(0, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
        .padding(1)
        .background(RoundedRectangle(cornerRadius: height / 2 + 1).fill(PokeUI.ink))
        .overlay(RoundedRectangle(cornerRadius: height / 2 + 1).strokeBorder(PokeUI.frame.opacity(0.35), lineWidth: 0.75))
    }
}

/// The EXP strip from the Summary / battle box: a gold "EXP" tag and the blue bar.
struct ExpStrip: View {
    let fraction: Double
    var height: CGFloat = 5

    var body: some View {
        HStack(spacing: 4) {
            Text("EXP").font(.poke(8.5))
                .foregroundStyle(PokeUI.ink)
                .padding(.horizontal, 3).frame(height: height + 5)
                .background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
            GameBar(fraction: fraction, colors: [PokeUI.blue], height: height)
        }
    }
}

// MARK: - Sprite stage

/// A sprite standing on its battle platform (flat ellipse in the type color).
struct PokemonStage: View {
    let path: String?
    var types: [String] = []
    var size: CGFloat = 64
    var flipped = false
    var idle = true
    /// Kept for call-site compatibility; the stage is flat now.
    var glow = true

    private var color: Color { TypePalette.color(types.first ?? "normal") }

    var body: some View {
        ZStack(alignment: .bottom) {
            BattlePlatform(color: color, width: size * 1.1)
                .offset(y: size * 0.06)
            SpriteImage(path: path, size: size, grounded: true)
                .scaleEffect(x: flipped ? -1 : 1, y: 1)
                .pokemonIdle(amplitude: size / 40, enabled: idle)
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

/// The games' selection cursor (a solid ▶; kept under its old name so every
/// call site picks up the new look).
struct PokeCursor: View {
    var color: Color = PokeUI.red
    var size: CGFloat = 12

    var body: some View {
        PokeArrow(color: color == .white ? PokeUI.red : color, size: size * 0.85)
    }
}

/// A command button like the touch-screen battle menu: prominent = a solid
/// colored plate with the white window frame and light text; secondary = a dark
/// plate with a subdued frame. Hover = selected: the frame lights up and the ▶
/// cursor points at it.
private struct GameButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let prominent: Bool
    let compact: Bool

    @State private var hovering = false

    var body: some View {
        let active = (hovering || configuration.isPressed) && isEnabled
        let height: CGFloat = compact ? 22 : 28
        let shape = RoundedRectangle(cornerRadius: compact ? 5 : 6)
        configuration.label
            .font(.poke(compact ? 11 : 13))
            .lineLimit(1)
            .foregroundStyle(PokeUI.text)
            .pokeTextShadow()
            .padding(.horizontal, compact ? 9 : 13)
            .frame(height: height)
            .background {
                ZStack(alignment: .top) {
                    shape.fill(PokeUI.ink)
                    shape.fill(prominent ? tint.opacity(active ? 0.95 : 0.78) : (active ? PokeUI.panelAlt : PokeUI.panel))
                    // Flat lighter top half, like the games' buttons.
                    Rectangle().fill(Color.white.opacity(prominent ? 0.14 : 0.04)).frame(height: height * 0.45)
                }
                .clipShape(shape)
            }
            .overlay(shape.strokeBorder(prominent || active ? PokeUI.frame.opacity(active ? 1 : 0.85)
                                                            : PokeUI.frame.opacity(0.25),
                                        lineWidth: prominent || active ? 1.5 : 1))
            .overlay(alignment: .leading) {
                if active { PokeArrow(size: compact ? 8 : 10).offset(x: compact ? -10 : -13) }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.12), value: active)
            .contentShape(shape)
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

extension EnvironmentValues {
    /// Looping animations hold still (on something that's hidden right now).
    @Entry var loopsPaused = false
}

/// A looping 0…1 value driven by the clock instead of `withAnimation(.repeatForever)`.
/// A repeatForever transaction started in `onAppear` also captures whatever else
/// changes in that transaction (tab switches, the notch resizing), which then
/// re-animates forever and starves the main thread. This stays confined to `content`.
struct LoopingPhase<Content: View>: View {
    enum Curve { case pulse, linear }

    @Environment(\.loopsPaused) private var paused

    var period: Double
    var curve: Curve = .pulse
    var active = true
    @ViewBuilder var content: (Double) -> Content

    var body: some View {
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { context in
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
    static let exp = [Color(hex: 0x3D9BE9), Color(hex: 0x3D9BE9)]
}

/// Shared battle backdrop, like the games' battle fields: a flat night-blue sky,
/// a horizon line and the ground, faintly tinted by each side's type. Flat —
/// no beams or glows. Decorative only (never takes clicks).
struct ArenaBackground: View {
    var left: Color
    var right: Color

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                ZStack {
                    Color(hex: 0x141B29)
                    right.opacity(0.06)
                }
                Rectangle().fill(PokeUI.frame.opacity(0.12)).frame(height: 1)
                ZStack {
                    Color(hex: 0x18211E)
                    left.opacity(0.07)
                    // Ground rows, like a tiled field.
                    VStack(spacing: 7) {
                        ForEach(0..<6, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.025)).frame(height: 1) }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 6)
                }
                .frame(height: h * 0.42)
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}
