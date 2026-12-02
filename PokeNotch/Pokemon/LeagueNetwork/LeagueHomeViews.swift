//
//  LeagueHomeViews.swift
//  PokeNotch
//
//  The League's home scene: you, your partner and some of your team walking
//  around your room, to scale (RealSize). Tap your partner to pet it, like on the
//  Partner screen. Positions come from the clock (a step every few seconds,
//  walked linearly by SwiftUI) — no timers or state of its own.
//

import SwiftUI

/// Where a walker stands, from the clock alone: each one strolls along its own
/// slow wave (short steps at a calm pace) and now and then stops for a while.
nonisolated enum Wander {
    /// Seconds between steps (the walk between them is animated, linearly).
    static let step: TimeInterval = 3.2
    /// In every block of steps, a walker stands still for a few in a row.
    static let block: Int64 = 10
    static let restLength: Int64 = 3
    /// Smaller moves than this count as standing (no stride, no turning).
    static let stillness = 0.004

    /// Its path: two slow waves around its own part of the room (`home`, 0…1),
    /// phases and speeds its own (short steps).
    static func path(seed: Int, at v: Double, home: Double = 0.5) -> Double {
        let p1 = unit(seed, 0, salt: 7) * 2 * .pi, p2 = unit(seed, 0, salt: 8) * 2 * .pi
        let f1 = 0.22 + 0.1 * unit(seed, 0, salt: 9), f2 = 0.47 + 0.15 * unit(seed, 0, salt: 10)
        let x = home + 0.16 * sin(f1 * v + p1) + 0.08 * sin(f2 * v + p2)
        return min(0.94, max(0.06, x))
    }

    /// Steps walked so far: the clock, minus the resting steps — so a pause just
    /// stops it on its path, and it carries on from there (never a jump).
    static func walked(seed: Int, tick: Int64) -> Double {
        let b = tick / block, i = tick - b * block
        let restStart = Int64(unit(seed, b, salt: 0) * Double(block - restLength + 1))
        let inBlock = i < restStart ? i : (i < restStart + restLength ? restStart : i - restLength)
        return Double(b * (block - restLength) + inBlock)
    }

    /// Horizontal spot (0…1) at step `tick`.
    static func spot(seed: Int, tick: Int64, home: Double = 0.5) -> Double {
        path(seed: seed, at: walked(seed: seed, tick: tick), home: home)
    }

    /// How far back it stands (0 = front, 1 = back), drifting slowly as it walks.
    static func depth(seed: Int, tick: Int64) -> Double {
        0.5 + 0.5 * sin(0.17 * walked(seed: seed, tick: tick) + unit(seed, 0, salt: 11) * 2 * .pi)
    }

    /// Walking during this step (vs. standing).
    static func isWalking(seed: Int, tick: Int64, home: Double = 0.5) -> Bool {
        abs(spot(seed: seed, tick: tick, home: home) - spot(seed: seed, tick: tick - 1, home: home)) > stillness
    }

    /// Facing the way of its latest walk — standing still never turns it around.
    static func facesRight(seed: Int, tick: Int64, home: Double = 0.5) -> Bool {
        var t = tick
        for _ in 0..<16 {
            let now = spot(seed: seed, tick: t, home: home), before = spot(seed: seed, tick: t - 1, home: home)
            if abs(now - before) > stillness { return now > before }
            t -= 1
        }
        return false
    }

    /// A stable number in [0, 1) (SplitMix64 over the seed, the step and a salt).
    static func unit(_ seed: Int, _ tick: Int64, salt: UInt64) -> Double {
        var z = UInt64(bitPattern: tick) &* 0x9E3779B97F4A7C15 &+ UInt64(bitPattern: Int64(seed)) &* 0xD1B54A32D192ED03 &+ salt
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(UInt64(1) << 53)
    }
}

/// A little stride while walking, the usual breath while standing (one clock, so
/// switching between them never rebuilds the sprite or its bubble).
private struct Stride: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let walking: Bool
    let seed: Int

    func body(content: Content) -> some View {
        LoopingPhase(period: walking ? 0.36 : 1.3 + Double(seed % 5) * 0.1, curve: walking ? .linear : .pulse,
                     active: !reduceMotion) { p in
            content
                .offset(y: walking ? -abs(sin(p * .pi)) * 2 : 0)
                .scaleEffect(x: walking ? 1 : 1 - 0.006 * p, y: walking ? 1 : 1 + 0.012 * p, anchor: .bottom)
        }
    }
}

/// Your room, alive: the backdrop, your gym's name, and everyone walking around.
struct GymScene: View {
    @EnvironmentObject var game: GameStore
    let gym: PlayerGym
    let rank: LeagueRank
    let team: [OwnedPokemon]
    let gymLevel: Int
    /// A rival visiting your gym.
    var visitor: LeagueRival?
    var onTalk: () -> Void = {}
    let onEdit: () -> Void

    /// Tallest figure, in points (the scene's free height).
    private static let budget: CGFloat = 64

    var body: some View {
        let partner = game.activePokemon()
        let walkers = Self.walkers(partner: partner, team: team)
        ZStack {
            LeagueRoomBackdrop(rank: rank, room: gym.room(for: rank), color: TypeArt.color(gym.type))
            VStack(spacing: 0) {
                header
                stage(walkers: walkers, partner: partner)
                footer(partner: partner)
            }
        }
        .pokeWindow()
        .task(id: walkers.map(\.pokemonID)) { await game.ensureHeights(walkers.map(\.pokemonID)) }
    }

    /// Your partner first, then up to three of your team.
    static func walkers(partner: OwnedPokemon?, team: [OwnedPokemon]) -> [OwnedPokemon] {
        var out = partner.map { [$0] } ?? []
        for mon in team where out.count < 4 && !out.contains(where: { $0.uuid == mon.uuid }) {
            out.append(mon)
        }
        return out
    }

    private var header: some View {
        HStack(spacing: 4) {
            LeagueBadgeIcon(art: gym.badgeArt, tint: gym.badgeTint, size: 18).help(gym.badgeName)
            VStack(alignment: .leading, spacing: 0) {
                Text(rank == .gymLeader ? gym.name : "\(game.trainerName)'s room")
                    .font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.6)
                if !gym.title.isEmpty {
                    Text("\(game.trainerName), \(gym.title)").font(.poke(8)).foregroundStyle(PokeUI.gold)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 2)
            Button("Edit", action: onEdit).buttonStyle(PokeMiniButtonStyle())
        }
        .padding(.horizontal, 8).padding(.top, 6)
    }

    private func stage(walkers: [OwnedPokemon], partner: OwnedPokemon?) -> some View {
        // To scale: you (1.8 m) and everyone's real height; unknown ones count as 1 m until fetched.
        let meters = [RealSize.trainerMeters] + walkers.map { game.heightMeters(pokemonID: $0.pokemonID) ?? 1 }
        let heights = RealSize.heights(meters, budget: Self.budget)
        return TimelineView(.periodic(from: .now, by: Wander.step)) { timeline in
            let tick = Int64((timeline.date.timeIntervalSince1970 / Wander.step).rounded(.down))
            GeometryReader { geo in
                ZStack {
                    // Each one strolls around its own part of the room: you first, your partner beside you.
                    let homes = (0...walkers.count).map { 0.14 + 0.72 * Double($0) / Double(max(1, walkers.count)) }
                    // A visitor waits by the door, facing you, until you talk.
                    if let visitor {
                        TrainerSprite(id: visitor.look, figureHeight: heights[0])
                            .overlay(alignment: .top) {
                                MoodBubble(reaction: nil, mood: .exclaim, size: 18).offset(y: -20)
                            }
                            .frame(width: 60, height: heights[0], alignment: .bottom)
                            .contentShape(Rectangle())
                            .onTapGesture(perform: onTalk)
                            .help("Talk to \(visitor.name)")
                            .position(x: geo.size.width - 24, y: geo.size.height - 2 - heights[0] / 2)
                            .zIndex(2)
                    }
                    walker(seed: 1, home: homes[0], tick: tick, in: geo.size, height: heights[0]) { right in
                        TrainerSprite(id: game.trainerSpriteID, flipped: right, figureHeight: heights[0])
                            .transaction { $0.animation = nil }
                    }
                    ForEach(Array(walkers.enumerated()), id: \.element.uuid) { i, mon in
                        let isPartner = mon.uuid == partner?.uuid
                        walker(seed: 101 + i * 37, home: homes[i + 1], tick: tick, in: geo.size, height: heights[i + 1]) { right in
                            HeightSprite(path: mon.spriteLocalPath, height: heights[i + 1], maxWidth: 90, flipped: right)
                                // Turning around is instant (an animated flip squashed the sprite).
                                .transaction { $0.animation = nil }
                                .overlay(alignment: .top) {
                                    if isPartner {
                                        MoodBubble(reaction: game.partnerReaction,
                                                   mood: EmoteKind.for(game.companionActivity(now: timeline.date)), size: 18)
                                            .offset(y: -20)
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { if isPartner { _ = game.pet() } }
                                .help(isPartner ? "Pet \(mon.displayName)" : mon.displayName)
                        }
                    }
                }
            }
        }
    }

    /// Someone walking: strolls to its next spot at a steady pace with a little
    /// stride, facing where it last walked; nearer walkers stand lower, in front.
    private func walker<Content: View>(seed: Int, home: Double, tick: Int64, in size: CGSize, height: CGFloat,
                                       @ViewBuilder _ content: (Bool) -> Content) -> some View {
        let x = Wander.spot(seed: seed, tick: tick, home: home)
        let depth = Wander.depth(seed: seed, tick: tick)
        let foot = size.height - 3 - CGFloat(depth) * 12
        // Sprites face left: flipped = facing right.
        return content(Wander.facesRight(seed: seed, tick: tick, home: home))
            .modifier(Stride(walking: Wander.isWalking(seed: seed, tick: tick, home: home), seed: seed))
            .frame(width: 96, height: height, alignment: .bottom)
            .position(x: 18 + CGFloat(x) * max(1, size.width - 36), y: foot - height / 2)
            .zIndex(1 - depth)
            .animation(.linear(duration: Wander.step * 0.95), value: x)
            .animation(.linear(duration: Wander.step * 0.95), value: depth)
    }

    private func footer(partner: OwnedPokemon?) -> some View {
        HStack(spacing: 5) {
            TypeChip(type: gym.type, height: 12)
            Text(rank == .champion ? "CHAMPION" : (rank == .eliteFour ? "ELITE FOUR" : "GYM LV \(gymLevel)"))
                .font(.poke(8.5)).foregroundStyle(rank == .champion ? PokeUI.gold : PokeUI.text.opacity(0.9))
                .pokeTextShadow()
            Spacer(minLength: 2)
            if let partner {
                FriendshipHearts(affection: game.affection(of: partner), timeOfDay: TimeOfDay.at(Date()))
                    .help("\(partner.displayName)'s friendship")
            }
            PartnerExtrasView()
        }
        .frame(height: 18)
        .padding(.horizontal, 8).padding(.bottom, 5)
    }
}
