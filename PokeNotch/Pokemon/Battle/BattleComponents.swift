//
//  BattleComponents.swift
//  PokeNotch
//
//  Shared visual pieces for battles and raids: type chips, animated HP bars,
//  impact bursts, floating damage, battle platforms and the badge medallion.
//

import SwiftUI

/// The games' type tag. Full = Scarlet/Violet's label (symbol + name, the real art);
/// compact = the round type icon. Before the art is downloaded the full tag falls
/// back to a drawn pill in the same colors.
struct TypeChip: View {
    let type: String
    var compact = false
    /// Height of the full label (the art is 5:1).
    var height: CGFloat = 14

    @State private var ready = false

    var body: some View {
        Group {
            if compact {
                TypeIcon(type: type, size: 15)
            } else if (ready || TypeArt.isCached(type)), let label = TypeArt.label(type) {
                Image(nsImage: label)
                    .interpolation(.high)
                    .resizable()
                    .scaledToFit()
                    .frame(height: height)
                    .help(type.capitalized)
            } else {
                Text(type.uppercased()).font(.poke(height * 0.62))
                    .foregroundStyle(.white)
                    .pokeTextShadow()
                    .frame(width: height * 5, height: height)
                    .background(Capsule().fill(TypeArt.color(type)))
            }
        }
        .fixedSize()
        .task(id: type) {
            guard !compact, !TypeArt.isCached(type) else { return }
            ready = await TypeArt.ensure(type)
        }
    }
}

/// HP bar that turns yellow then red as it drains (game-style).
struct HPBar: View {
    let fraction: Double
    var height: CGFloat = 5

    private var color: Color {
        if fraction > 0.5 { return Color(hex: 0x4ADE80) }
        if fraction > 0.2 { return Color(hex: 0xFACC15) }
        return Color(hex: 0xF87171)
    }

    var body: some View {
        GameBar(fraction: fraction, colors: [color], height: height)
    }
}

/// An elliptical "battle platform" under a sprite.
struct BattlePlatform: View {
    var color: Color
    var width: CGFloat

    var body: some View {
        // Flat, like the games' battle bases: a solid disc with a darker rim.
        ZStack {
            Ellipse().fill(color.opacity(0.22))
            Ellipse().fill(PokeUI.ink.opacity(0.35)).padding(.horizontal, width * 0.16).padding(.vertical, width * 0.04)
                .offset(y: width * 0.015)
            Ellipse().strokeBorder(color.opacity(0.45), lineWidth: 1)
        }
        .frame(width: width, height: width * 0.22)
    }
}

/// Expanding rings (plus rays for a special) whenever `tick` changes.
struct HitBurst: View {
    let tick: Int
    let color: Color
    var special = false
    var size: CGFloat = 80

    @State private var progress: CGFloat = 1

    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 3 * (1 - progress) + 0.5)
                .scaleEffect(0.3 + progress)
            Circle().stroke(Color.white, lineWidth: 2 * (1 - progress))
                .scaleEffect(0.15 + progress * 0.7)
            if special {
                ForEach(0..<8, id: \.self) { i in
                    Capsule().fill(LinearGradient(colors: [.white, color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: size * 0.45 * progress, height: 3)
                        .offset(x: size * 0.3 * progress)
                        .rotationEffect(.degrees(Double(i) * 45))
                }
            }
        }
        .frame(width: size, height: size)
        .opacity(Double(1 - progress))
        .allowsHitTesting(false)
        .onChange(of: tick) { _, _ in
            progress = 0
            withAnimation(.easeOut(duration: special ? 0.7 : 0.45)) { progress = 1 }
        }
    }
}

/// A number that pops up and floats away.
struct FloatingLabel: View {
    let id: Int
    let text: String
    let color: Color
    var fontSize: CGFloat = 14

    @State private var rise: CGFloat = 0
    @State private var opacity: Double = 0

    var body: some View {
        Text(text)
            .font(.poke(fontSize))
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
            .offset(y: -rise)
            .opacity(opacity)
            .allowsHitTesting(false)
            .onAppear { play() }
            .onChange(of: id) { _, _ in play() }
    }

    private func play() {
        rise = 0
        opacity = 1
        withAnimation(.easeOut(duration: 0.9)) { rise = 26 }
        withAnimation(.easeIn(duration: 0.5).delay(0.5)) { opacity = 0 }
    }
}

/// A gym badge medallion (earned = bright, locked = dim outline).
struct BadgeMedallion: View {
    let type: String
    let earned: Bool
    var size: CGFloat = 20

    var body: some View {
        let color = TypePalette.color(type)
        ZStack {
            if earned {
                Circle().fill(RadialGradient(colors: [color.opacity(0.45), color.opacity(0.2)],
                                             center: .topLeading, startRadius: 1, endRadius: size))
                Circle().strokeBorder(LinearGradient(colors: [color.opacity(0.8), color.opacity(0.2)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing),
                                      lineWidth: 1.5)
            } else {
                Circle().strokeBorder(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            }
            TypeGlyph(type: type, size: size * 0.6, color: earned ? .white : Color.secondary.opacity(0.4))
        }
        .frame(width: size, height: size)
        .shadow(color: earned ? color.opacity(0.25) : .clear, radius: 2)
    }
}

/// Five-star difficulty row.
struct StarRow: View {
    let stars: Int
    var size: CGFloat = 8

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < stars ? Color(hex: 0xFACC15) : Color.secondary.opacity(0.4))
            }
        }
    }
}

extension TimeInterval {
    /// "2d 5h", "5h 12m", "12m".
    var shortCountdown: String {
        let total = Int(self)
        let d = total / 86_400, h = (total % 86_400) / 3600, m = (total % 3600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(max(0, m))m"
    }
}

// MARK: - Pokémon-style dialog

/// The games' text box, text typed out letter by letter, and a blinking ▼ when
/// there's more to read. Tap to advance (or to finish the typing instantly).
/// `light` = the DS battle box: white, dark text with a soft grey shadow, slate
/// frame; otherwise the app's navy box with light text.
struct PokeDialogBox: View {
    let text: String
    /// Shows the ▼ advance cue and makes the box tappable.
    var hasMore = false
    var light = false
    var onAdvance: (() -> Void)?

    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var typing: Bool { shown < text.count }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Text(text.prefix(shown))
                .font(.poke(12.5))
                .foregroundStyle(light ? DSBattleColors.text : PokeUI.text)
                .shadow(color: light ? DSBattleColors.textShadow : PokeUI.ink.opacity(0.95), radius: 0, x: 1, y: 1)
                .lineSpacing(1)
                .lineLimit(2)
                // Short boxes (the League's home has room for one line) shrink a
                // long line a little instead of cutting it off with "…".
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, 12).padding(.vertical, 8)
            if !typing && hasMore {
                LoopingPhase(period: 0.9) { p in
                    PokeArrow(size: 8)
                        .rotationEffect(.degrees(90))
                        .offset(y: -2 * p)
                }
                .padding(.trailing, 10).padding(.bottom, 7)
            }
        }
        .background {
            if light { DSMessageFrame() }
        }
        .modifier(NavyFrame(on: !light))
        .contentShape(Rectangle())
        .onTapGesture {
            if typing { shown = text.count } else { onAdvance?() }
        }
        .task(id: text) {
            if reduceMotion { shown = text.count; return }
            shown = 0
            while shown < text.count && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(18))
                shown += 1
            }
        }
    }

    /// The app's navy text box (white frame, keyline).
    private struct NavyFrame: ViewModifier {
        let on: Bool
        func body(content: Content) -> some View {
            if on { content.pokeWindow(fill: Color(hex: 0x1A2438), radius: 8) } else { content }
        }
    }
}

/// The text box under a screen's main window, with no typewriter: what this
/// screen is about (the reward, the rule) and a dim detail line underneath
/// (energy, costs). Same frame as `PokeDialogBox`; commands sit to its right.
struct PokeTextBox<Detail: View>: View {
    let text: String
    /// The DS's white box with dark text (battle screens).
    var light = false
    @ViewBuilder var detail: () -> Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(text)
                .font(.poke(11))
                .foregroundStyle(light ? DSBattleColors.text : PokeUI.text)
                .shadow(color: light ? DSBattleColors.textShadow : PokeUI.ink.opacity(0.95), radius: 0, x: 1, y: 1)
                .lineLimit(1).minimumScaleFactor(0.7)
            if Detail.self != EmptyView.self {
                HStack(spacing: 5) { detail() }
                    .font(.poke(9))
                    .foregroundStyle(light ? DSBattleColors.text.opacity(0.7) : PokeUI.dim)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { if light { DSMessageFrame() } }
        .modifier(NavyBox(on: !light))
    }

    private struct NavyBox: ViewModifier {
        let on: Bool
        func body(content: Content) -> some View {
            if on { content.pokeWindow(fill: Color(hex: 0x1A2438), radius: 8) } else { content }
        }
    }
}

extension PokeTextBox where Detail == EmptyView {
    init(text: String, light: Bool = false) {
        self.init(text: text, light: light) { EmptyView() }
    }
}

/// Every Battle screen's bottom row: the text box, then its commands on the right
/// (the main one last), at one fixed height.
struct PokeCommandRow<Box: View, Commands: View>: View {
    var height: CGFloat = 38
    @ViewBuilder var box: () -> Box
    @ViewBuilder var commands: () -> Commands

    var body: some View {
        HStack(spacing: 6) {
            box()
            commands()
        }
        .frame(height: height)
    }
}

/// Battle energy as five bolts, drawn flat (no SF Symbols).
struct EnergyBolts: View {
    let energy: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<BattleEnergy.cap, id: \.self) { i in
                Bolt()
                    .fill(i < energy ? PokeUI.gold : PokeUI.keyline.opacity(0.6))
                    .overlay(Bolt().stroke(PokeUI.ink.opacity(0.6), lineWidth: 0.5))
                    .frame(width: 6, height: 9)
            }
        }
        .help("Battle energy: 1 per \(BattleEnergy.charactersPerEnergy.formatted()) characters or per commit (max \(BattleEnergy.cap))")
        .accessibilityLabel("Energy \(energy) of \(BattleEnergy.cap)")
    }

    private struct Bolt: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX + r.width * 0.62, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.58))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.45, y: r.minY + r.height * 0.58))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.4))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.56, y: r.minY + r.height * 0.4))
            p.closeSubpath()
            return p
        }
    }
}

extension GameStore {
    /// "+1 in 1,234 keys or a commit" (nil when energy is full).
    var energyRefillLine: String? {
        charactersToNextEnergy().map { "+1 in \($0.formatted()) keys or a commit" }
    }
}

/// "You received the ___ Badge!": the badge rises in, spinning light rays behind it
/// and sparkles around.
struct BadgeCeremony<Emblem: View>: View {
    let color: Color
    var size: CGFloat = 60
    @ViewBuilder var emblem: Emblem

    @State private var appeared = false

    var body: some View {
        ZStack {
            LoopingPhase(period: 8, curve: .linear) { p in
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule()
                            .fill(LinearGradient(colors: [Color.white.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing))
                            .frame(width: size * 1.3, height: 5)
                            .offset(x: size * 0.65)
                            .rotationEffect(.degrees(Double(i) * 30 + p * 360))
                    }
                }
            }
            Circle().fill(RadialGradient(colors: [color.opacity(0.35), .clear], center: .center, startRadius: 2, endRadius: size))
                .frame(width: size * 2, height: size * 2)
            emblem
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.6), radius: 8)
                .scaleEffect(appeared ? 1 : 0.2)
                .rotation3DEffect(.degrees(appeared ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            LoopingPhase(period: 1.4) { p in
                ZStack {
                    ForEach(0..<4, id: \.self) { i in
                        Image(systemName: "sparkle")
                            .font(.system(size: 9 + CGFloat(i % 2) * 4))
                            .foregroundStyle(.white.opacity(0.4 + 0.6 * (i.isMultiple(of: 2) ? p : 1 - p)))
                            .offset(x: [-1, 1, 1, -1][i] * size * 0.7, y: [-1, -1, 1, 1][i] * size * 0.55)
                    }
                }
            }
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { appeared = true }
        }
    }
}
