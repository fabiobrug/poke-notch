//
//  CaptureFlowView.swift
//  PokeNotch
//
//  A wild encounter, staged like the games: the wild Pokémon on its platform
//  top-right, your partner bottom-left, the in-game text box and battle commands.
//  Throw a Poké Ball — it flies over, wobbles, and the Pokémon is caught or breaks
//  free based on its catch chance (PokéAPI capture_rate).
//

import SwiftUI

struct CaptureFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let encounter: PendingEncounter?
    let chancePercent: Int
    let probability: Double
    let wobbles: (_ caught: Bool) -> Int
    /// Commits the catch (adds to Box + clears the encounter). Called only after the
    /// success animation completes.
    let onCaught: () async -> Void
    /// The Pokémon ran out of chances and fled (removes the encounter).
    let onFled: () -> Void
    let onLater: () -> Void
    /// The player ran away: skips this encounter for good, no capture attempt.
    let onRun: () -> Void
    /// Runs from every queued wild encounter.
    var onRunAll: () -> Void = {}
    /// Encounters waiting, including this one.
    var queuedCount: Int = 1
    /// Species not registered in the Pokédex yet.
    var isNewSpecies: Bool = false
    /// Total Poké Ball throws allowed (base 3, +1 with the Fairy team buff).
    var maxAttempts: Int = Self.baseAttempts
    /// Your partner, standing on your side of the field.
    var partnerPath: String? = nil
    var partnerTypes: [String] = []
    /// The Champion's legendary: one Master Ball, guaranteed catch.
    var masterBall = false
    /// Why it showed up ("Community Day", "Found near your Rust code").
    var note: String? = nil

    static let baseAttempts = 3

    private enum Phase { case ready, throwing, wobbling, caught, brokeFree, fled }
    @State private var phase: Phase = .ready
    @State private var attempts = 0
    @State private var wildVisible = true
    @State private var wildFlee = false
    /// 0 = in your partner's hand, 1 = landed on the wild Pokémon.
    @State private var ballFlight: CGFloat = 0
    @State private var ballShown = false
    @State private var ballRotation: Double = 0
    @State private var caughtStars = false

    private var attemptsLeft: Int { max(0, maxAttempts - attempts) }
    private var name: String { encounter?.name.capitalized ?? "Pokémon" }

    private var isLegendary: Bool {
        guard let id = encounter?.speciesID else { return false }
        return PokemonPool.legendaryIDs.contains(id)
    }

    private var wildColor: Color { TypePalette.color(encounter?.types.first ?? "normal") }
    private var partnerColor: Color { TypePalette.color(partnerTypes.first ?? "normal") }

    var body: some View {
        VStack(spacing: 6) {
            arena
            commandBar
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Arena

    private var arena: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let wild = CGPoint(x: w * 0.74, y: h * 0.42)
            let hand = CGPoint(x: w * 0.24, y: h * 0.72)
            ZStack {
                ArenaBackground(left: partnerColor, right: wildColor)
                    .frame(width: w, height: h)

                // Wild Pokémon.
                BattlePlatform(color: wildColor, width: 110)
                    .position(x: wild.x, y: h * 0.66)
                if isLegendary || encounter?.isShiny == true {
                    LoopingPhase(period: 2) { p in
                        Circle()
                            .fill(RadialGradient(colors: [(isLegendary ? PokeColors.lilac : Color.yellow).opacity(0.12 + 0.18 * p), .clear],
                                                 center: .center, startRadius: 2, endRadius: 60))
                            .frame(width: 120, height: 120)
                    }
                    .position(wild)
                    .allowsHitTesting(false)
                }
                SpriteImage(path: encounter?.spriteLocalPath, size: 76)
                    .pokemonIdle(amplitude: 1.5, period: 1.8)
                    .scaleEffect(wildVisible ? 1 : 0.05, anchor: .center)
                    .opacity(wildVisible ? 1 : 0)
                    .offset(x: wildFlee ? 70 : 0)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                    .position(wild)

                // The Poké Ball's flight from your side to the wild Pokémon.
                if ballShown {
                    PokeballView(size: 22, master: masterBall)
                        .rotationEffect(.degrees(ballRotation), anchor: .bottom)
                        .modifier(ArcPosition(t: ballFlight, from: hand, to: CGPoint(x: wild.x, y: wild.y + 18)))
                }
                if caughtStars {
                    LoopingPhase(period: 1) { p in
                        HStack(spacing: 10) {
                            ForEach(0..<3, id: \.self) { i in
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(Color(hex: 0xFACC15))
                                    .offset(y: -8 * sin(.pi * (p + Double(i) / 3)))
                            }
                        }
                    }
                    .position(x: wild.x, y: wild.y - 6)
                    .allowsHitTesting(false)
                }

                // Your partner (facing the wild Pokémon).
                BattlePlatform(color: partnerColor, width: 100)
                    .position(x: hand.x, y: h * 0.95)
                if let partnerPath {
                    SpriteImage(path: partnerPath, size: 58)
                        .scaleEffect(x: -1, y: 1)
                        .pokemonIdle(amplitude: 1.2, period: 1.4)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                        .position(x: hand.x, y: h * 0.78)
                }

                wildCard
                    .frame(width: 210)
                    .position(x: 116, y: 30)
                ballsCard
                    .position(x: w - 70, y: h - 20)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var wildCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if isLegendary { Image(systemName: "crown.fill").font(.system(size: 8)).foregroundStyle(PokeColors.lilac) }
                Text(name).font(.system(size: 12, weight: .heavy, design: .rounded)).lineLimit(1)
                if encounter?.isShiny == true { Image(systemName: "sparkles").font(.system(size: 9)).foregroundStyle(.yellow) }
                ForEach(encounter?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                if isNewSpecies {
                    Text("NEW").font(.system(size: 8, weight: .black, design: .rounded))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Capsule().fill(PokeGameColors.fight))
                        .foregroundStyle(.white)
                } else {
                    PokeballView(size: 10).help("Already registered in your Pokédex")
                }
            }
            HStack(spacing: 4) {
                Text("CATCH").font(.system(size: 7, weight: .heavy)).foregroundStyle(Color(hex: 0xCA8A04))
                GameBar(fraction: probability, colors: [Color(hex: 0xA16207), Color(hex: 0xCA8A04)], height: 5)
                Text("\(chancePercent)%").font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
    }

    private var ballsCard: some View {
        HStack(spacing: 3) {
            ForEach(0..<maxAttempts, id: \.self) { index in
                PokeballView(size: 11, master: masterBall).opacity(index < attemptsLeft ? 1 : 0.2)
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        .help("\(attemptsLeft) Poké Balls left")
    }

    // MARK: Commands

    private var message: String {
        switch phase {
        case .ready:
            if masterBall { return "The legendary \(name) appeared before the new Champion! Use your Master Ball!" }
            let base = isLegendary ? "The legendary \(name) appeared!" : "A wild \(name) appeared!"
            let intro = note.map { "\(base) (\($0))" } ?? base
            return queuedCount > 1 ? "\(intro) (\(queuedCount - 1) more waiting)" : "\(intro) What will you do?"
        case .throwing: return masterBall ? "You threw the Master Ball!" : "You threw a Poké Ball!"
        case .wobbling: return "…"
        case .caught: return "Gotcha! \(name) was caught!"
        case .brokeFree: return "Oh no! The Pokémon broke free!"
        case .fled: return "The wild \(name) fled!"
        }
    }

    private var commandBar: some View {
        HStack(spacing: 8) {
            PokeDialogBox(text: message)
            if phase == .ready || phase == .brokeFree {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Button(action: throwBall) {
                            Label(masterBall ? "MASTER BALL" : "BALL", systemImage: "circle.circle.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.game(masterBall ? Color(hex: 0x7E22CE) : PokeGameColors.fight, compact: true))
                        if !masterBall {
                            Button(action: onRun) {
                                Label("RUN", systemImage: "figure.run").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                            .help("Run away — skips this Pokémon for good")
                        }
                    }
                    HStack(spacing: 4) {
                        Button(action: onLater) {
                            Text("LATER").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.gameSecondary(compact: true))
                        if queuedCount > 1 {
                            Button(action: onRunAll) {
                                Text("RUN ALL").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.gameSecondary(compact: true))
                            .help("Run from every waiting wild Pokémon")
                        }
                    }
                }
                .frame(width: 170)
            }
        }
        .frame(height: 52)
    }

    // MARK: Flow

    private func throwBall() {
        guard phase == .ready || phase == .brokeFree, attemptsLeft > 0 else { return }
        attempts += 1
        let caught = Double.random(in: 0..<1) < probability
        let isLastAttempt = attempts >= maxAttempts

        if reduceMotion {
            Task {
                if caught {
                    phase = .caught
                    try? await Task.sleep(for: .milliseconds(700))
                    await onCaught()
                } else if isLastAttempt {
                    phase = .fled
                    try? await Task.sleep(for: .milliseconds(900))
                    onFled()
                } else {
                    phase = .brokeFree
                }
            }
            return
        }

        phase = .throwing
        Task {
            // The ball arcs over from your side…
            ballFlight = 0
            ballRotation = 0
            ballShown = true
            withAnimation(.easeOut(duration: 0.45)) {
                ballFlight = 1
                ballRotation = 720
            }
            try? await Task.sleep(for: .milliseconds(450))
            // …and the Pokémon is pulled inside.
            withAnimation(.easeIn(duration: 0.2)) { wildVisible = false }
            ballRotation = 0
            try? await Task.sleep(for: .milliseconds(300))

            phase = .wobbling
            let shakes = max(1, wobbles(caught))
            for _ in 0..<shakes {
                withAnimation(.easeInOut(duration: 0.16)) { ballRotation = -22 }
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(.easeInOut(duration: 0.16)) { ballRotation = 22 }
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(.easeInOut(duration: 0.12)) { ballRotation = 0 }
                try? await Task.sleep(for: .milliseconds(260))
            }

            if caught {
                phase = .caught
                caughtStars = true
                try? await Task.sleep(for: .milliseconds(1300))
                await onCaught()
            } else {
                // The ball pops open and the Pokémon bursts back out.
                ballShown = false
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { wildVisible = true }
                if isLastAttempt {
                    try? await Task.sleep(for: .milliseconds(400))
                    phase = .fled
                    withAnimation(.easeIn(duration: 0.45)) { wildFlee = true; wildVisible = false }
                    try? await Task.sleep(for: .milliseconds(1100))
                    onFled()
                } else {
                    phase = .brokeFree
                }
            }
        }
    }
}

/// Positions a view along a throw arc from `from` to `to` (animatable `t`).
private struct ArcPosition: ViewModifier, Animatable {
    var t: CGFloat
    let from: CGPoint
    let to: CGPoint

    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        content.position(x: from.x + (to.x - from.x) * t,
                         y: from.y + (to.y - from.y) * t - 50 * sin(.pi * t))
    }
}

/// A simple Poké Ball.
struct PokeballView: View {
    var size: CGFloat = 48
    /// Master Ball: purple top with pink spots.
    var master = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                master ? Color(hex: 0x7E22CE) : Color.red
                Color.white
            }
            .clipShape(Circle())
            if master {
                HStack(spacing: size * 0.3) {
                    Circle().fill(Color(hex: 0xF472B6)).frame(width: size * 0.16)
                    Circle().fill(Color(hex: 0xF472B6)).frame(width: size * 0.16)
                }
                .offset(y: -size * 0.24)
            }

            Rectangle()
                .fill(.black)
                .frame(height: size * 0.12)

            Circle()
                .fill(.white)
                .frame(width: size * 0.34, height: size * 0.34)
                .overlay(Circle().stroke(.black, lineWidth: size * 0.06))

            Circle().stroke(.black, lineWidth: size * 0.07)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}
