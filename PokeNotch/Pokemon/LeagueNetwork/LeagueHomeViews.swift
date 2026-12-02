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
    /// `reach` shortens its strolls (1 = the usual).
    static func path(seed: Int, at v: Double, home: Double = 0.5, reach: Double = 1) -> Double {
        let p1 = unit(seed, 0, salt: 7) * 2 * .pi, p2 = unit(seed, 0, salt: 8) * 2 * .pi
        let f1 = 0.22 + 0.1 * unit(seed, 0, salt: 9), f2 = 0.47 + 0.15 * unit(seed, 0, salt: 10)
        let x = home + reach * (0.16 * sin(f1 * v + p1) + 0.08 * sin(f2 * v + p2))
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
    static func spot(seed: Int, tick: Int64, home: Double = 0.5, reach: Double = 1) -> Double {
        path(seed: seed, at: walked(seed: seed, tick: tick), home: home, reach: reach)
    }

    /// Everyone's own part of the room (its middle, 0…1), left to right: wide ones
    /// get more of it, so they don't end up in a pile.
    static func lanes(_ widths: [Double]) -> [Double] {
        let total = widths.reduce(0, +)
        guard total > 0 else { return widths.map { _ in 0.5 } }
        var left = 0.0
        return widths.map { width in
            defer { left += width }
            return (left + width / 2) / total
        }
    }

    /// How far back it stands (0 = front, 1 = back), drifting slowly as it walks.
    static func depth(seed: Int, tick: Int64) -> Double {
        0.5 + 0.5 * sin(0.17 * walked(seed: seed, tick: tick) + unit(seed, 0, salt: 11) * 2 * .pi)
    }

    /// You and your partner keep to the front half of the room, the rest of your
    /// team to the back half: nobody ever stands in front of you two.
    static func depth(seed: Int, tick: Int64, inFront: Bool) -> Double {
        depth(seed: seed, tick: tick) * 0.45 + (inFront ? 0 : 0.55)
    }

    /// Walking during this step (vs. standing).
    static func isWalking(seed: Int, tick: Int64, home: Double = 0.5, reach: Double = 1) -> Bool {
        abs(spot(seed: seed, tick: tick, home: home, reach: reach)
            - spot(seed: seed, tick: tick - 1, home: home, reach: reach)) > stillness
    }

    /// Facing the way of its latest walk — standing still never turns it around.
    static func facesRight(seed: Int, tick: Int64, home: Double = 0.5, reach: Double = 1) -> Bool {
        var t = tick
        for _ in 0..<16 {
            let now = spot(seed: seed, tick: t, home: home, reach: reach)
            let before = spot(seed: seed, tick: t - 1, home: home, reach: reach)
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

/// A five-pointed star.
struct RatingStar: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.05), r = min(rect.width, rect.height) / 2 * 1.08
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2, k = i.isMultiple(of: 2) ? r : r * 0.48
            let point = CGPoint(x: c.x + cos(a) * k, y: c.y + sin(a) * k)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

/// A gym's stars, out of five.
struct GymStars: View {
    let count: Int
    var size: CGFloat = 8
    /// Hide the ones you don't have.
    var filledOnly = false

    var body: some View {
        HStack(spacing: max(1, size * 0.15)) {
            ForEach(0..<(filledOnly ? count : 5), id: \.self) { i in
                RatingStar().fill(i < count ? PokeUI.gold : PokeUI.keyline).frame(width: size, height: size)
            }
        }
        .help("\(GymBuilding.grade(count)) · \(count) of 5 stars")
    }
}

/// Your room, alive: the backdrop, your gym's name, and everyone walking around.
struct GymScene: View {
    @EnvironmentObject var game: GameStore
    let gym: PlayerGym
    let rank: LeagueRank
    let team: [OwnedPokemon]
    let region: GymRegion
    let build: GymBuild
    var reputation = 0
    /// A rival visiting your gym.
    var visitor: LeagueRival?
    var onTalk: () -> Void = {}
    var onBuild: () -> Void = {}
    var onPhoto: () -> Void = {}
    let onEdit: () -> Void
    /// "+2" over the garden, right after you pick it.
    @State private var picked = 0

    /// Tallest figure, in points (the scene's free height).
    private static let budget: CGFloat = 64
    /// Short strolls: everyone stays around their own part of the room.
    private static let reach = 0.4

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
                Text(gym.title.isEmpty ? GymBuilding.grade(build.stars) : "\(game.trainerName), \(gym.title)")
                    .font(.poke(8)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 2)
            Button(action: onBuild) {
                HStack(spacing: 3) {
                    if GymBuilding.canBuild(build) { Circle().fill(PokeUI.gold).frame(width: 5, height: 5) }
                    Text("Build")
                }
            }
            .buttonStyle(PokeMiniButtonStyle())
            .help("\(GymBuilding.money(build.funds)) of prize money")
            Button("Edit", action: onEdit).buttonStyle(PokeMiniButtonStyle())
            Button(action: onPhoto) { PixelArtView(art: GymArt.camera, scale: 1) }.buttonStyle(PokeMiniButtonStyle())
                .help("Take a picture of your gym")
                .accessibilityLabel("Gym photo")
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
                    GymBackProps(build: build, type: gym.type, region: region, reputation: reputation,
                                 trophy: game.showsTrophy, personHeight: heights[0], size: geo.size, tick: tick)
                        .zIndex(-1)
                    let ready = GymBuilding.gardenReady(build, now: timeline.date)
                    GymCandy(size: geo.size, ready: ready, onPick: pick)
                        .zIndex(1.5)
                    if picked > 0 {
                        Text("+\(picked)").font(.poke(11)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                            .position(x: GymBack.gardenX, y: geo.size.height - GymBack.line - 21)
                            .zIndex(1.5)
                            .transition(.offset(y: 8).combined(with: .opacity))
                    }
                    let homes = Self.homes(walkers: walkers, heights: heights)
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
                    walker(seed: 1, home: homes[0], tick: tick, in: geo.size, height: heights[0], inFront: true) { right in
                        TrainerSprite(id: game.trainerSpriteID, flipped: right, figureHeight: heights[0])
                            .transaction { $0.animation = nil }
                    }
                    ForEach(Array(walkers.enumerated()), id: \.element.uuid) { i, mon in
                        let isPartner = mon.uuid == partner?.uuid
                        walker(seed: 101 + i * 37, home: homes[i + 1], tick: tick, in: geo.size, height: heights[i + 1],
                               inFront: isPartner) { right in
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

    /// Where everyone strolls: you and your partner in the middle of the room, your
    /// team on both sides. You first, then the walkers in their order.
    private static func homes(walkers: [OwnedPokemon], heights: [CGFloat]) -> [Double] {
        // Left to right, as places in `walkers` (-1 is you; 0 is your partner).
        let order = (walkers.count > 1 ? [1] : []) + [-1] + (walkers.isEmpty ? [] : [0]) + Array(walkers.indices.dropFirst(2))
        let widths = order.map { i -> Double in
            guard i >= 0 else { return Double(heights[0]) * 0.75 }
            let image = walkers[i].spriteLocalPath.flatMap(SpriteImage.cachedTrimmed)
            let aspect = image.map { $0.size.width / max(1, $0.size.height) } ?? 1
            return Double(min(90, max(30, heights[i + 1] * aspect)))
        }
        var out = Array(repeating: 0.5, count: walkers.count + 1)
        for (i, lane) in zip(order, Wander.lanes(widths)) { out[i + 1] = lane }
        return out
    }

    /// Picks the garden's candy; the number floats up for a moment.
    private func pick() {
        let candy = game.pickGarden()
        guard candy > 0 else { return }
        game.react(.heart)
        withAnimation(.easeOut(duration: 0.25)) { picked = candy }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.easeIn(duration: 0.3)) { picked = 0 }
        }
    }

    /// Someone walking: strolls to its next spot at a steady pace with a little
    /// stride, facing where it last walked; nearer walkers stand lower, in front.
    private func walker<Content: View>(seed: Int, home: Double, tick: Int64, in size: CGSize, height: CGFloat,
                                       inFront: Bool = false, @ViewBuilder _ content: (Bool) -> Content) -> some View {
        let x = Wander.spot(seed: seed, tick: tick, home: home, reach: Self.reach)
        let depth = Wander.depth(seed: seed, tick: tick, inFront: inFront)
        let foot = size.height - 3 - CGFloat(depth) * 12
        // Sprites face left: flipped = facing right.
        return content(Wander.facesRight(seed: seed, tick: tick, home: home, reach: Self.reach))
            .modifier(Stride(walking: Wander.isWalking(seed: seed, tick: tick, home: home, reach: Self.reach), seed: seed))
            .frame(width: 96, height: height, alignment: .bottom)
            // Its shadow on the floor lifts it off the room behind.
            .background(alignment: .bottom) {
                Ellipse().fill(.black.opacity(0.34)).frame(width: min(64, max(14, height * 0.62)), height: 6).offset(y: 3)
            }
            .position(x: 18 + CGFloat(x) * max(1, size.width - 36), y: foot - height / 2)
            .zIndex(1 - depth)
            .animation(.linear(duration: Wander.step * 0.95), value: x)
            .animation(.linear(duration: Wander.step * 0.95), value: depth)
    }

    /// Whatever fits: "ELITE FOUR", five stars and an egg are too much for one line.
    private func footer(partner: OwnedPokemon?) -> some View {
        ViewThatFits(in: .horizontal) {
            footerRow(partner: partner)
            footerRow(partner: partner, filledOnly: true)
            footerRow(partner: partner, filledOnly: true, showsRank: false)
        }
        .frame(height: 18)
        .padding(.horizontal, 8).padding(.bottom, 5)
    }

    private func footerRow(partner: OwnedPokemon?, filledOnly: Bool = false, showsRank: Bool = true) -> some View {
        HStack(spacing: 5) {
            TypeChip(type: gym.type, height: 12)
            if showsRank {
                Text(rank == .champion ? "CHAMPION" : (rank == .eliteFour ? "ELITE FOUR" : "LV \(build.gymLevel)"))
                    .font(.poke(8.5)).foregroundStyle(rank == .champion ? PokeUI.gold : PokeUI.text.opacity(0.9))
                    .pokeTextShadow()
                    .fixedSize()
                    .help("Gym level \(build.gymLevel) of \(GymBuilding.maxGymLevel)")
            }
            GymStars(count: build.stars, size: 7, filledOnly: filledOnly)
            Spacer(minLength: 2)
            if let partner {
                FriendshipHearts(affection: game.affection(of: partner), timeOfDay: TimeOfDay.at(Date()))
                    .help("\(partner.displayName)'s friendship")
            }
            PartnerExtrasView()
        }
    }
}
