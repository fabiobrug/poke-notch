//
//  DockLookViews.swift
//  PokeNotch
//
//  Paints a DockLook: Liquid Glass (clear or regular), behind-window frost,
//  solid color or nothing, then tint, shine, border and glow. Also the tile
//  styles and the LOOK settings page (theme grid + every knob).
//

import AppKit
import SwiftUI

enum DockPaint {
    static func color(_ tint: DockTint, partner: Color) -> Color? {
        if tint == .partner { return partner }
        guard let rgb = tint.rgb else { return nil }
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }
}

/// Real behind-window blur (what frosted macOS panels use), kept active even
/// though PokeNotch is never the frontmost app.
struct BehindWindowBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.state = .active
        view.material = material
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

/// The bar's background, drawn from a look.
struct DockBarSurface: View {
    let look: DockLook
    let partner: Color
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(look.cornerRadius(height: Double(height))), style: .continuous)
        let tint = DockPaint.color(look.tint, partner: partner)
        let accent = DockPaint.color(look.accent == .none ? look.tint : look.accent, partner: partner) ?? .white
        let strength = look.strength
        ZStack {
            // A colored glow is the shape itself, blurred, behind the bar.
            if look.surface != .none, look.glow == .soft || look.glow == .strong {
                shape.fill(accent)
                    .blur(radius: look.glow == .strong ? 14 : 9)
                    .opacity(look.glow == .strong ? 0.85 : 0.5)
                    .padding(look.glow == .strong ? -2 : 1)
            }
            switch look.surface {
            case .liquidGlass:
                Color.clear.glassEffect(.regular.tint(tint?.opacity(strength)), in: shape)
            case .clearGlass:
                Color.clear.glassEffect(.clear.tint(tint?.opacity(strength)), in: shape)
            case .frostedThin, .frosted, .frostedThick:
                BehindWindowBlur(material: material(look.surface)).clipShape(shape)
                if let tint { shape.fill(tint.opacity(strength)) }
            case .solid:
                shape.fill((tint ?? PokeUI.panel).opacity(max(0.05, strength)))
            case .none:
                Color.clear
            }
            if look.shine && look.surface != .none {
                shape.fill(LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.05), .clear],
                                          startPoint: .top, endPoint: .center))
            }
            border(shape, accent: accent)
        }
        .frame(width: width, height: height)
        .modifier(DockGlowModifier(glow: look.surface == .none ? .none : look.glow, color: accent))
        .allowsHitTesting(false)
    }

    private func material(_ surface: DockSurface) -> NSVisualEffectView.Material {
        switch surface {
        case .frostedThin: .fullScreenUI
        case .frostedThick: .hudWindow
        default: .popover
        }
    }

    @ViewBuilder
    private func border(_ shape: RoundedRectangle, accent: Color) -> some View {
        switch look.border {
        case .none: EmptyView()
        case .hairline: shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
        case .light: shape.strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
        case .accent: shape.strokeBorder(accent.opacity(0.9), lineWidth: 1.5)
        case .game:
            ZStack {
                shape.strokeBorder(PokeUI.frame, lineWidth: 2)
                RoundedRectangle(cornerRadius: max(1, CGFloat(look.cornerRadius(height: Double(height))) - 3), style: .continuous)
                    .strokeBorder(PokeUI.keyline, lineWidth: 1)
                    .padding(3)
            }
        }
    }
}

private struct DockGlowModifier: ViewModifier {
    let glow: DockGlow
    let color: Color

    func body(content: Content) -> some View {
        switch glow {
        case .none: content
        case .shadow: content.shadow(color: .black.opacity(0.4), radius: 8, y: 3)
        // Colored glows are drawn by DockBarSurface itself (a blurred halo).
        case .soft, .strong: content
        }
    }
}

/// A widget tile's card, per the look's tile style.
struct DockTileBackground: ViewModifier {
    let style: DockTileStyle
    let highlighted: Bool
    let open: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        switch style {
        case .dark:
            content
                .background(shape.fill(Color.black.opacity(highlighted || open ? 0.42 : 0.28)))
                .overlay(shape.strokeBorder(Color.white.opacity(open ? 0.55 : (highlighted ? 0.3 : 0.12)), lineWidth: 1))
        case .glass:
            content
                .glassEffect(.regular.tint(Color.black.opacity(highlighted || open ? 0.3 : 0.15)), in: shape)
                .overlay(shape.strokeBorder(Color.white.opacity(open ? 0.55 : 0), lineWidth: 1))
        case .clear:
            content
                .overlay(shape.strokeBorder(Color.white.opacity(open ? 0.55 : (highlighted ? 0.3 : 0)), lineWidth: 1))
        case .game:
            content.gameTile(tint: PokeUI.blue, selected: highlighted || open)
        }
    }
}

// MARK: - LOOK settings

/// The theme grid (each chip is a live mini bar) and every knob, PrimoDock-style.
struct DockLookSettings: View {
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore

    var body: some View {
        let d = hub.state.dock
        let partner = game.activePokemon()?.typeColor ?? PokeUI.red
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    SectionLabel(text: "Themes")
                    Spacer()
                    if d.look != d.theme.look {
                        Button("Reset") { hub.updateDock { $0.look = $0.theme.look } }.buttonStyle(PokeMiniButtonStyle())
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 6), count: 3), spacing: 5) {
                    ForEach(DockTheme.allCases, id: \.self) { theme in
                        ThemeChip(theme: theme, partner: partner, selected: d.theme == theme,
                                  edited: d.theme == theme && d.look != theme.look) {
                            hub.updateDock { $0.theme = theme; $0.look = theme.look }
                        }
                    }
                }
            }
            .frame(width: 304)
            VStack(alignment: .leading, spacing: 3) {
                SectionLabel(text: "Fine-tune")
                knob("SURFACE", DockSurface.allCases, \.surface) { $0.title }
                knob("COLOR", DockTint.allCases, \.tint) { $0.title }
                knob("STRENGTH", DockLook.strengths, \.strength) { "\(Int(($0 * 100).rounded()))%" }
                knob("ACCENT", DockTint.allCases, \.accent) { $0 == .none ? "SAME" : $0.title }
                knob("CORNERS", DockLook.corners, \.corner) { DockLook.cornerTitle($0) }
                knob("BORDER", DockBorder.allCases, \.border) { $0.title }
                knob("GLOW", DockGlow.allCases, \.glow) { $0.title }
                knob("SHINE", [false, true], \.shine) { $0 ? "ON" : "OFF" }
                knob("TILES", DockTileStyle.allCases, \.tiles) { $0.title }
            }
        }
    }

    private func knob<V: Equatable>(_ label: String, _ values: [V], _ key: WritableKeyPath<DockLook, V>,
                                    title: @escaping (V) -> String) -> some View {
        HStack {
            Text(label).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            Spacer(minLength: 4)
            PoketchCycler(values: values, selection: Binding(
                get: { hub.state.dock.look[keyPath: key] },
                set: { v in hub.updateDock { $0.look[keyPath: key] = v } }
            ), label: title, width: 132)
        }
        .frame(height: 21)
    }
}

/// A theme as a mini dock: its surface with three little icons, name below.
private struct ThemeChip: View {
    let theme: DockTheme
    let partner: Color
    let selected: Bool
    let edited: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    // A busy backdrop so glass and frost read as see-through.
                    LinearGradient(colors: [Color(hex: 0x3D6E8F), Color(hex: 0x8F5A3D), Color(hex: 0x2F4F3A)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    DockBarSurface(look: theme.look, partner: partner, width: 80, height: 18)
                    HStack(spacing: 5) {
                        ForEach(0..<4, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2.5)
                                .fill([PokeUI.red, PokeUI.blue, PokeUI.gold, PokeUI.green][i].opacity(0.9))
                                .frame(width: 10, height: 10)
                        }
                    }
                }
                .frame(width: 96, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(selected ? PokeUI.red : PokeUI.frame.opacity(0.2), lineWidth: selected ? 2 : 1))
                Text(edited ? theme.title + "*" : theme.title)
                    .font(.poke(7.5)).foregroundStyle(selected ? PokeUI.text : PokeUI.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.title) theme")
    }
}
