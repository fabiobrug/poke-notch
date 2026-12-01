//
//  LeagueHomeViews.swift
//  PokeNotch
//
//  The League's home scene: you, your partner and some of your team walking
//  around your room, to scale (RealSize). Tap your partner to pet it, like on the
//  Partner screen. Positions come from the clock (a step every few seconds,
//  animated by SwiftUI) — no timers or state of its own.
//

import SwiftUI

/// Where a walker stands, from the clock alone.
nonisolated enum Wander {
    /// Seconds between steps (the walk between them is animated).
    static let step: TimeInterval = 3.2
    /// Share of steps a walker stays where it is.
    static let restShare = 0.35

    /// Horizontal spot (0…1) of walker `seed` at step `tick`.
    static func spot(seed: Int, tick: Int64) -> Double {
        // Resting steps keep the spot of the last step it moved on.
        var t = tick
        for _ in 0..<8 where unit(seed, t, salt: 0) < restShare { t -= 1 }
        return 0.06 + 0.88 * unit(seed, t, salt: 1)
    }

    /// How far back it stands (0 = front, 1 = back) at step `tick`.
    static func depth(seed: Int, tick: Int64) -> Double {
        var t = tick
        for _ in 0..<8 where unit(seed, t, salt: 0) < restShare { t -= 1 }
        return unit(seed, t, salt: 2)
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

/// Your room, alive: the backdrop, your gym's name, and everyone walking around.
struct GymScene: View {
    @EnvironmentObject var game: GameStore
    let gym: PlayerGym
    let rank: LeagueRank
    let team: [OwnedPokemon]
    let gymLevel: Int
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
                    walker(seed: 1, tick: tick, in: geo.size, height: heights[0]) {
                        TrainerSprite(id: game.trainerSpriteID, figureHeight: heights[0])
                    }
                    ForEach(Array(walkers.enumerated()), id: \.element.uuid) { i, mon in
                        let isPartner = mon.uuid == partner?.uuid
                        walker(seed: 101 + i * 37, tick: tick, in: geo.size, height: heights[i + 1]) {
                            HeightSprite(path: mon.spriteLocalPath, height: heights[i + 1], maxWidth: 90)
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

    /// Someone walking: slides to its next spot, facing where it goes; nearer
    /// walkers stand lower and in front.
    private func walker<Content: View>(seed: Int, tick: Int64, in size: CGSize, height: CGFloat,
                                       @ViewBuilder _ content: () -> Content) -> some View {
        let x = Wander.spot(seed: seed, tick: tick)
        let previous = Wander.spot(seed: seed, tick: tick - 1)
        let depth = Wander.depth(seed: seed, tick: tick)
        let foot = size.height - 3 - CGFloat(depth) * 12
        return content()
            .scaleEffect(x: x > previous ? -1 : 1, y: 1)   // sprites face left: flip when walking right
            .pokemonIdle(amplitude: 1, period: 0.9 + Double(seed % 5) * 0.1)
            .frame(width: 96, height: height, alignment: .bottom)
            .position(x: 18 + CGFloat(x) * max(1, size.width - 36), y: foot - height / 2)
            .zIndex(1 - depth)
            .animation(.easeInOut(duration: Wander.step * 0.8), value: x)
            .animation(.easeInOut(duration: Wander.step * 0.8), value: depth)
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
