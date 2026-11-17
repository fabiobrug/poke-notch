//
//  NurseryViews.swift
//  PokeNotch
//
//  The Day Care + eggs strip on the Party tab, and the hatching screen.
//

import SwiftUI

/// Party tab: the Day Care pair and the eggs your team is carrying.
struct NurserySection: View {
    @EnvironmentObject var game: GameStore

    var body: some View {
        let members = game.dayCareMembers()
        let eggs = game.nursery.eggs
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                SectionLabel(text: "Day Care & Eggs", icon: "house.fill", color: .secondary)
                Spacer()
                if game.nursery.hatchedTotal > 0 {
                    Text("\(game.nursery.hatchedTotal) hatched")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                dayCare(members)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    ForEach(0..<BreedingRules.maxEggs, id: \.self) { i in
                        if i < eggs.count {
                            EggSlot(egg: eggs[i])
                        } else {
                            EmptyEggSlot()
                        }
                    }
                }
            }
        }
        .padding(10)
        .gamePanel(tint: PokeColors.lavender, glow: UnitPoint(x: 0.85, y: 0.4), radius: 10, strength: 0.5)
    }

    @ViewBuilder
    private func dayCare(_ members: [OwnedPokemon]) -> some View {
        if members.isEmpty {
            Text("Leave two Pokémon at the Day Care from your PC Box. As you type, they may find an Egg — and every keystroke helps eggs hatch.")
                .font(.system(size: 9)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    ForEach(members, id: \.uuid) { mon in
                        HStack(spacing: 3) {
                            SpriteImage(path: mon.spriteLocalPath, size: 26, trimmed: true)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(mon.displayName).font(.system(size: 9, weight: .heavy)).lineLimit(1)
                                Text("Lv \(mon.level)").font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Button { Task { await game.withdrawFromDayCare(mon) } } label: {
                                Image(systemName: "xmark").font(.system(size: 7, weight: .black))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Take \(mon.displayName) back")
                            .accessibilityLabel("Take \(mon.displayName) back from the Day Care")
                        }
                    }
                }
                if let pairing = game.currentPairing {
                    Text(pairing.message).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2)
                    if pairing.compatible {
                        if game.nursery.eggs.count >= BreedingRules.maxEggs {
                            Text("Your team can't carry more Eggs.").font(.system(size: 8)).foregroundStyle(.tertiary)
                        } else {
                            GameBar(fraction: Double(game.nursery.eggProgress) / Double(max(1, pairing.charactersPerEgg)),
                                    colors: [PokeColors.lavender.opacity(0.7), PokeColors.lilac], height: 3)
                                .frame(maxWidth: 160)
                                .help("\(max(0, pairing.charactersPerEgg - game.nursery.eggProgress).formatted()) more characters until they find an Egg")
                        }
                    }
                } else if members.count == 1 {
                    Text("Leave one more Pokémon to see if they get along.").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct EggSlot: View {
    let egg: Egg

    var body: some View {
        VStack(spacing: 2) {
            EggShape(spots: egg.isShiny ? Color(hex: 0xFACC15) : Color(hex: 0x86EFAC))
                .frame(width: 18, height: 23)
                .rotationEffect(.degrees(egg.progress > 0.66 ? -6 : 0))
            GameBar(fraction: egg.progress, colors: [PokeColors.lavender.opacity(0.6), PokeColors.lilac], height: 3)
                .frame(width: 30)
        }
        .frame(width: 34)
        .help(egg.isReady ? "Ready to hatch — open the notch!" : BreedingRules.eggMood(egg) + " (\(max(0, egg.stepsNeeded - egg.steps).formatted()) keystrokes left)")
        .accessibilityElement()
        .accessibilityLabel("Egg, \(Int(egg.progress * 100)) percent. \(BreedingRules.eggMood(egg))")
    }
}

private struct EmptyEggSlot: View {
    var body: some View {
        VStack(spacing: 2) {
            EggShape(spots: .clear).opacity(0.12).frame(width: 18, height: 23)
            Color.clear.frame(width: 30, height: 3)
        }
        .frame(width: 34)
        .accessibilityHidden(true)
    }
}

/// A Pokémon Egg: cream shell with soft spots.
struct EggShape: View {
    var spots: Color

    var body: some View {
        ZStack {
            Ellipse().fill(LinearGradient(colors: [Color(hex: 0xFAF7EE), Color(hex: 0xD9D4C3)], startPoint: .top, endPoint: .bottom))
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                Circle().fill(spots.opacity(0.75)).frame(width: w * 0.32).position(x: w * 0.32, y: h * 0.38)
                Circle().fill(spots.opacity(0.75)).frame(width: w * 0.22).position(x: w * 0.7, y: h * 0.55)
                Circle().fill(spots.opacity(0.75)).frame(width: w * 0.18).position(x: w * 0.45, y: h * 0.74)
            }
            Ellipse().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.75)
        }
    }
}

/// "Oh?" — the egg wobbles, cracks, and the Pokémon appears.
struct HatchView: View {
    @EnvironmentObject var game: GameStore
    let egg: Egg
    /// Called when closed; `hatched` is false when it couldn't hatch (offline).
    let onDone: (_ hatched: Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Phase { case oh, wobble, flash, hatched, failed }
    @State private var phase: Phase = .oh
    @State private var tilt: Double = 0
    @State private var flash = 0.0
    @State private var hatched: OwnedPokemon?

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                BattlePlatform(color: hatched?.typeColor ?? PokeColors.lavender, width: 90).offset(y: 36)
                if let hatched {
                    SpriteImage(path: hatched.spriteLocalPath, size: 68)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                } else {
                    EggShape(spots: egg.isShiny ? Color(hex: 0xFACC15) : Color(hex: 0x86EFAC))
                        .frame(width: 44, height: 56)
                        .rotationEffect(.degrees(tilt), anchor: .bottom)
                }
                Circle().fill(.white).frame(width: 120, height: 120).blur(radius: 18).opacity(flash).allowsHitTesting(false)
            }
            .frame(width: 110)

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(text: "Egg", icon: "oval.portrait.fill", color: PokeColors.lavender)
                PokeDialogBox(text: message).frame(height: 44)
                if phase == .hatched || phase == .failed {
                    Button(phase == .hatched ? "Welcome!" : "Later") { onDone(phase == .hatched) }
                        .buttonStyle(.game())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .gamePanel(tint: hatched?.typeColor ?? PokeColors.lavender, glow: UnitPoint(x: 0.14, y: 0.55))
        .padding(.horizontal, 14).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: egg.id) { await play() }
    }

    private var message: String {
        let name = hatched?.displayName ?? "The Pokémon"
        switch phase {
        case .oh: return "Oh?"
        case .wobble: return "…"
        case .flash: return "…!"
        case .hatched:
            return hatched?.isShiny == true ? "\(name) hatched from the Egg! It's shiny!" : "\(name) hatched from the Egg!"
        case .failed: return "The Egg needs a connection to hatch. Try again in a moment."
        }
    }

    private func play() async {
        let speed = reduceMotion ? 0.4 : 1.0
        async let result = game.hatch(egg)
        try? await Task.sleep(for: .milliseconds(Int(900 * speed)))
        phase = .wobble
        for i in 0..<6 where !reduceMotion {
            withAnimation(.easeInOut(duration: 0.16)) { tilt = i.isMultiple(of: 2) ? -14 : 14 }
            try? await Task.sleep(for: .milliseconds(i < 3 ? 260 : 170))
        }
        withAnimation(.easeOut(duration: 0.1)) { tilt = 0 }
        let mon = await result
        guard let mon else { phase = .failed; return }
        phase = .flash
        withAnimation(.easeIn(duration: 0.25)) { flash = 1 }
        try? await Task.sleep(for: .milliseconds(Int(300 * speed)))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { hatched = mon }
        withAnimation(.easeOut(duration: 0.6)) { flash = 0 }
        phase = .hatched
    }
}
