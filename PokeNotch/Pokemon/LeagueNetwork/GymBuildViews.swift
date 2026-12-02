//
//  GymBuildViews.swift
//  PokeNotch
//
//  The Build screen: your gym's level, stars and prize money beside its six parts
//  and the region's golden statue. Its other pages: what shows in your room
//  (GymDecorViews) and the gyms you left behind, with what they're still worth.
//

import SwiftUI

struct GymBuildScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let onBack: () -> Void
    @State private var page: Page
    /// What was just built (its card lights up for a moment).
    @State private var fresh: GymPart?

    enum Page: Hashable { case parts, decor, past }

    init(region: GymRegion, page: Page = .parts, onBack: @escaping () -> Void) {
        self.region = region
        self.onBack = onBack
        _page = State(initialValue: page)
    }

    var body: some View {
        let r = game.regionLeague(region)
        HStack(alignment: .top, spacing: 6) {
            summary(r)
                .frame(width: 148)
            switch page {
            case .parts: parts(r)
            case .decor: GymDecorPage(region: region, build: r.build)
            case .past: PastGymsPage(current: r.gym == nil ? nil : region)
            }
        }
    }

    // MARK: Your gym at a glance

    private func summary(_ r: RegionLeagueState) -> some View {
        let build = r.build
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                Spacer(minLength: 0)
                if page != .parts { Button("Build") { page = .parts }.buttonStyle(PokeMiniButtonStyle()) }
                if page != .decor {
                    Button("Decor") { page = .decor }.buttonStyle(PokeMiniButtonStyle())
                        .help("Choose what shows in your gym")
                }
                if page == .parts {
                    Button("Past") { page = .past }.buttonStyle(PokeMiniButtonStyle())
                        .help("The gyms you left behind")
                }
            }
            .padding(.bottom, 6)
            Text(GymBuilding.grade(build.stars)).font(.poke(12)).foregroundStyle(PokeUI.text).pokeTextShadow()
            GymStars(count: build.stars, size: 11).padding(.top, 2)
            HStack(spacing: 4) {
                Text("LV \(build.gymLevel)").font(.poke(9).monospacedDigit()).foregroundStyle(PokeUI.text)
                GameBar(fraction: starProgress(build), colors: [PokeUI.gold], height: 3)
                Text(nextStar(build)).font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.dim).fixedSize()
            }
            .padding(.top, 4)
            Spacer(minLength: 3)
            if page == .decor, let gym = r.gym {
                GymDecorPreview(gym: gym, rank: r.rank, region: region, build: build, reputation: r.reputation)
                Spacer(minLength: 0)
            } else {
                money(r)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private func money(_ r: RegionLeagueState) -> some View {
        let build = r.build
        return VStack(alignment: .leading, spacing: 0) {
            Text("PRIZE MONEY").font(.poke(8)).foregroundStyle(PokeUI.dim)
            MoneyText(amount: build.funds, size: 20, color: PokeUI.gold)
            HStack(spacing: 4) {
                MoneyText(amount: game.gymPrize(region, kind: .regular, won: true), size: 8)
                Text("a win").font(.poke(8)).foregroundStyle(PokeUI.dim)
                MoneyText(amount: game.gymPrize(region, kind: .tough, won: true), size: 8)
                Text("by hand").font(.poke(8)).foregroundStyle(PokeUI.dim)
            }
            .fixedSize()
            .help("What a fight your gym wins on its own pays, and one you win by hand")
            Spacer(minLength: 3)
            HStack(spacing: 4) {
                Text(build.statue ? "Sold out" : GymBuilding.crowdName(reputation: r.reputation))
                    .font(.poke(8)).foregroundStyle(PokeUI.text).fixedSize()
                GameBar(fraction: build.statue ? 1 : Double(r.reputation) / 100, colors: [PokeUI.green], height: 3)
            }
            .help("Your reputation fills the seats: win to fill them, and every fight pays more")
            if game.heritageStars > 0 {
                Text("Past gyms: +\(Int((GymBuilding.heritagePrize(game.heritageStars) - 1) * 100 + 0.5))% prize money")
                    .font(.poke(8)).foregroundStyle(PokeUI.gold).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
        }
    }

    private func starProgress(_ build: GymBuild) -> Double {
        guard let next = GymBuilding.nextStarLevel(build) else { return 1 }
        return Double(build.gymLevel - (next - 4)) / 4
    }

    private func nextStar(_ build: GymBuild) -> String {
        if let next = GymBuilding.nextStarLevel(build) { return "next star: \(next)" }
        return build.statue ? "complete" : "next: statue"
    }

    // MARK: The parts

    private func parts(_ r: RegionLeagueState) -> some View {
        VStack(spacing: 3) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                ForEach(GymPart.allCases) { part in
                    PartCard(part: part, build: r.build, tint: TypeArt.hex(r.gym?.type ?? "normal"), fresh: fresh == part) {
                        build(part)
                    }
                }
            }
            StatueBar(region: region, build: r.build) {
                if game.buildStatue() { celebrate() }
            }
        }
    }

    private func build(_ part: GymPart) {
        guard game.buildGym(part) else { return }
        celebrate()
        withAnimation(.easeOut(duration: 0.15)) { fresh = part }
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            withAnimation(.easeIn(duration: 0.3)) { if fresh == part { fresh = nil } }
        }
    }

    private func celebrate() { game.react(.joy) }
}

/// An amount with the Pokémon Dollar sign (drawn: the game font doesn't have it).
struct MoneyText: View {
    let amount: Int
    var size: CGFloat = 10
    var color: Color = PokeUI.text

    var body: some View {
        HStack(spacing: size * 0.12) {
            PokeDollar().fill(color).frame(width: size * 0.5, height: size * 0.68)
            Text(GymBuilding.amount(amount)).font(.poke(size).monospacedDigit()).foregroundStyle(color)
                .contentTransition(.numericText(value: Double(amount)))
        }
        .pokeTextShadow()
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GymBuilding.money(amount))
    }
}

/// A P with two bars across its stem.
struct PokeDollar: Shape {
    func path(in rect: CGRect) -> Path {
        let u = rect.width / 7, v = rect.height / 10
        var p = Path()
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            p.addRect(CGRect(x: rect.minX + x * u, y: rect.minY + y * v, width: w * u, height: h * v))
        }
        box(1, 0, 2, 10)           // stem
        box(3, 0, 2, 1.6)          // bowl
        box(5, 0.8, 2, 4)
        box(3, 4, 2, 1.6)
        box(0, 6.2, 5, 1.2)        // bars
        box(0, 8, 5, 1.2)
        return p
    }
}

// MARK: - A part

private struct PartCard: View {
    let part: GymPart
    let build: GymBuild
    let tint: UInt32
    let fresh: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let level = build.level(part)
        HStack(spacing: 6) {
            let art = GymArt.icon(part, level: level)
            PixelArtView(art: art, tint: tint, scale: art.width > 21 ? 1 : 1.5, gray: level == 0)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.ink.opacity(0.55)))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(part.name).font(.poke(9.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    HStack(spacing: 2) {
                        ForEach(1...GymPart.maxLevel, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 1).fill(i <= level ? PokeUI.gold : PokeUI.keyline)
                                .frame(width: 5, height: 5)
                        }
                    }
                }
                HStack(alignment: .center, spacing: 4) {
                    Text(line(level)).font(.poke(8))
                        .foregroundStyle(showsNext(level) ? PokeUI.dim : PokeUI.green)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 21, alignment: .leading)
                    BuildButton(step: GymBuilding.next(part, build), action: action)
                }
            }
        }
        .padding(.horizontal, 5)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? PokeUI.panelAlt : PokeUI.panel))
        .overlay(RoundedRectangle(cornerRadius: 6).fill(PokeUI.gold.opacity(fresh ? 0.28 : 0)).allowsHitTesting(false))
        .overlay(RoundedRectangle(cornerRadius: 6)
            .strokeBorder(fresh ? PokeUI.gold : PokeUI.frame.opacity(0.22), lineWidth: fresh ? 2 : 1))
        .onHover { hovering = $0 }
        .help(help(level))
    }

    /// What it does now; pointing at it shows what the next level does.
    private func showsNext(_ level: Int) -> Bool { level == 0 || (hovering && level < GymPart.maxLevel) }

    private func line(_ level: Int) -> String {
        guard showsNext(level) else { return part.effect(level) }
        return level == 0 ? part.effect(1) : "Next: \(part.effect(level + 1))"
    }

    private func help(_ level: Int) -> String {
        guard level < GymPart.maxLevel else { return "\(part.built(level)): \(part.effect(level))" }
        return "Next: \(part.built(level + 1)). \(part.effect(level + 1))"
    }
}

private struct BuildButton: View {
    let step: GymBuilding.Step
    let action: () -> Void

    var body: some View {
        switch step {
        case .done:
            Text("MAX").font(.poke(8.5)).foregroundStyle(PokeUI.gold).fixedSize()
        case .needsLevel(let level):
            Text("Gym LV \(level)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim).fixedSize()
                .help("Build other parts first: this needs gym level \(level)")
        case .needsMoney(let price):
            Button {} label: { MoneyText(amount: price, size: 9.5) }.buttonStyle(PokeMiniButtonStyle()).disabled(true)
        case .ready(let price):
            Button(action: action) { MoneyText(amount: price, size: 9.5) }.buttonStyle(PokeMiniButtonStyle())
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.gold, lineWidth: 1).allowsHitTesting(false))
        }
    }
}

// MARK: - The statue

private struct StatueBar: View {
    let region: GymRegion
    let build: GymBuild
    let action: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            GoldenStatue(species: GymStatue.species(region), height: 24, maxWidth: 32, raised: build.statue)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(GymStatue.name(region)).font(.poke(9.5)).foregroundStyle(build.statue ? PokeUI.gold : PokeUI.text)
                    .pokeTextShadow()
                Text(build.statue ? "\(region.name)'s pride. The stands are always full."
                     : "The fifth star. \(region.name)'s statue keeps the stands full.")
                    .font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            if build.statue {
                GymStars(count: 5, size: 8)
            } else {
                BuildButton(step: GymBuilding.nextStatue(build), action: action)
            }
        }
        .padding(.horizontal, 5)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 6).fill(PokeUI.panel))
        .overlay(RoundedRectangle(cornerRadius: 6)
            .strokeBorder(build.statue ? PokeUI.gold : PokeUI.gold.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - Past gyms

/// The gyms you left, the statues you raised, and what all of it is worth now.
struct PastGymsPage: View {
    @EnvironmentObject var game: GameStore
    /// The region you're in: what its gym would add if you left today.
    let current: GymRegion?

    var body: some View {
        let network = game.network
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ForEach(GymRegion.allCases, id: \.self) { region in
                    VStack(spacing: 1) {
                        GoldenStatue(species: GymStatue.species(region), height: 26, maxWidth: 36,
                                     raised: network.statues.contains(region.rawValue))
                            .frame(height: 26, alignment: .bottom)
                        GymStars(count: network.heritage[region.rawValue] ?? 0, size: 5)
                        Text(region.name).font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                    }
                    .frame(maxWidth: .infinity)
                    .help(network.statues.contains(region.rawValue) ? "You raised the \(GymStatue.name(region))"
                          : "\(GymStatue.name(region)): not raised yet")
                }
            }
            .padding(.top, 6)
            Text(worth).font(.poke(8.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    if network.pastGyms.isEmpty {
                        Text(empty).font(.poke(9)).foregroundStyle(PokeUI.dim)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8).padding(.top, 2)
                    }
                    ForEach(network.pastGyms) { PastGymRow(gym: $0) }
                }
                .padding(.horizontal, 5).padding(.bottom, 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }

    private var worth: String {
        let stars = game.heritageStars
        if stars > 0 {
            return "\(stars) star\(stars == 1 ? "" : "s") kept: prize money +\(Int((GymBuilding.heritagePrize(stars) - 1) * 100 + 0.5))% everywhere, new gyms start with \(GymBuilding.money(GymBuilding.startFunds(stars)))."
        }
        return "Every star you leave with: +4% prize money for good."
    }

    private var empty: String {
        guard let current else { return "" }
        let gain = game.heritageAfterLeaving(current) - game.heritageStars
        let today = gain > 0 ? " Leaving \(current.name) today would keep \(gain) star\(gain == 1 ? "" : "s")." : ""
        return "When you move to another region your gym starts over there. Its stars stay with you, and the gym is remembered here.\(today)"
    }
}

private struct PastGymRow: View {
    let gym: PastGym

    var body: some View {
        HStack(spacing: 6) {
            LeagueBadgeIcon(art: gym.badgeArt, tint: gym.badgeTint, size: 18)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(gym.name).font(.poke(9.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    TypeIcon(type: gym.type, size: 9)
                }
                Text("\(GymRegion(rawValue: gym.region)?.name ?? gym.region) \(gym.rank.title) · LV \(gym.level) · \(gym.wins)–\(gym.losses) · \(gym.days) day\(gym.days == 1 ? "" : "s")")
                    .font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            GymStars(count: gym.stars, size: 7)
        }
        .padding(.horizontal, 6)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panelAlt))
    }
}
