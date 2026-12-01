//
//  LeagueNetworkViews.swift
//  PokeNotch
//
//  The League tab: the Pokémon League Network hub (every region at a glance), a
//  region's screens (your gym, defense team, ranking, challengers) and your legacy.
//  DS-game look: framed windows, the game font, pixel sprites, flat colors.
//

import SwiftUI

struct LeagueNetworkView: View {
    @EnvironmentObject var game: GameStore
    @State private var region: GymRegion?
    @State private var page: RegionPage = .gym
    @State private var showLegacy = false

    enum RegionPage: Hashable { case gym, team, ranking, challenges }

    init(initialRegion: GymRegion? = nil, initialPage: RegionPage = .gym, showLegacy: Bool = false) {
        _region = State(initialValue: initialRegion)
        _page = State(initialValue: initialPage)
        _showLegacy = State(initialValue: showLegacy)
    }

    var body: some View {
        Group {
            if showLegacy {
                LegacyScreen { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showLegacy = false } }
            } else if let region {
                RegionScreen(region: Binding(get: { region }, set: { self.region = $0 }), page: $page) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { self.region = nil }
                }
            } else {
                hub
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { game.leagueNetworkTick() }
    }

    // MARK: Hub

    private var hub: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SectionLabel(text: "Pokémon League Network")
                Spacer()
                Button("Legacy") { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showLegacy = true } }
                    .buttonStyle(PokeMiniButtonStyle())
            }
            .frame(height: 18)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                ForEach(GymRegion.allCases, id: \.self) { r in
                    RegionCard(region: r) {
                        guard game.networkUnlocked(r) else { return }
                        page = game.regionLeague(r).isFounded ? (game.regionLeague(r).pending.isEmpty ? .gym : .challenges) : .gym
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { region = r }
                    }
                }
            }
        }
    }
}

/// One region on the hub.
private struct RegionCard: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let unlocked = game.networkUnlocked(region)
        let r = game.regionLeague(region)
        Button(action: action) {
            HStack(spacing: 6) {
                if let gym = r.gym {
                    TypeIcon(type: r.rank == .champion ? "dragon" : gym.type, size: 16)
                        .opacity(r.rank == .champion ? 0 : 1)
                        .overlay { if r.rank == .champion { ShinyStar().fill(PokeUI.gold).frame(width: 13, height: 13) } }
                } else {
                    Circle().fill(PokeUI.keyline.opacity(unlocked ? 0.8 : 0.35)).frame(width: 14, height: 14)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(region.name.uppercased()).font(.poke(11)).foregroundStyle(unlocked ? PokeUI.text : PokeUI.dim)
                            .pokeTextShadow()
                        if r.isFounded {
                            Text(r.rank.title.uppercased()).font(.poke(8.5)).foregroundStyle(r.rank == .champion ? PokeUI.gold : PokeUI.dim)
                        }
                        Spacer(minLength: 2)
                        if !r.pending.isEmpty {
                            Text("\(r.pending.count) WAITING").font(.poke(8)).foregroundStyle(.white)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 3).fill(PokeUI.red))
                        }
                    }
                    detail(unlocked: unlocked, r: r)
                }
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering && unlocked ? PokeUI.panelAlt : PokeUI.panel))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(hovering && unlocked ? PokeUI.frame.opacity(0.8) : PokeUI.keyline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(unlocked ? "Open \(region.name)" : "Beat the \(region.name) League to join")
    }

    @ViewBuilder
    private func detail(unlocked: Bool, r: RegionLeagueState) -> some View {
        if !unlocked {
            Text("Beat the \(region.name) League to join").font(.poke(8.5)).foregroundStyle(PokeUI.dim.opacity(0.7))
        } else if !r.isFounded {
            HStack(spacing: 3) {
                Text("Found your gym").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                PokeArrow(color: PokeUI.gold, size: 5)
            }
        } else {
            HStack(spacing: 5) {
                Text("\(r.pdl) PDL").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.text)
                GameBar(fraction: Double(r.pdl) / Double(LeagueBalance.promotionPDL),
                        colors: [r.pdl < 150 ? PokeUI.red : PokeUI.blue], height: 3)
                    .frame(width: 54)
                if let pos = LeagueHierarchy.position(region: region, state: r) {
                    Text("#\(pos)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
                }
                Text(r.news.first?.text ?? "").font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
            }
        }
    }
}

// MARK: - Region

private struct RegionScreen: View {
    @EnvironmentObject var game: GameStore
    @Binding var region: GymRegion
    @Binding var page: LeagueNetworkView.RegionPage
    let onBack: () -> Void

    var body: some View {
        let r = game.regionLeague(region)
        VStack(spacing: 5) {
            HStack(spacing: 6) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                PokePagePlate(title: region.name.uppercased(), width: 120,
                              onPrevious: { step(-1) }, onNext: { step(1) })
                Spacer(minLength: 2)
                if r.isFounded {
                    PokeTabBar(items: [.init(id: LeagueNetworkView.RegionPage.gym, title: "Gym"),
                                       .init(id: .team, title: "Team"),
                                       .init(id: .ranking, title: "Ranking", short: "Rank"),
                                       .init(id: .challenges, title: r.pending.isEmpty ? "Challengers" : "Challengers (\(r.pending.count))",
                                             short: r.pending.isEmpty ? "Fights" : "Fights (\(r.pending.count))")],
                               selection: $page, size: 10)
                }
            }
            .frame(height: 24)

            Group {
                if !r.isFounded {
                    GymForm(region: region, existing: nil)
                } else {
                    switch page {
                    case .gym: GymScreen(region: region)
                    case .team: TeamScreen(region: region)
                    case .ranking: RankingScreen(region: region)
                    case .challenges: ChallengesScreen(region: region)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func step(_ delta: Int) {
        let regions = game.unlockedNetworkRegions
        guard let i = regions.firstIndex(of: region), regions.count > 1 else { return }
        region = regions[(i + delta + regions.count) % regions.count]
    }
}

// MARK: Gym

private struct GymScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @State private var editing = false

    var body: some View {
        let r = game.regionLeague(region)
        if editing, let gym = r.gym {
            GymForm(region: region, existing: gym) { editing = false }
        } else if let gym = r.gym {
            HStack(alignment: .top, spacing: 6) {
                GymWindow(gym: gym, rank: r.rank, trainerSprite: game.trainerSpriteID,
                          ace: game.leagueAce(region), gymLevel: r.gymLevel) { editing = true }
                    .frame(width: 200)
                stats(r)
            }
        }
    }

    private func stats(_ r: RegionLeagueState) -> some View {
        let position = LeagueHierarchy.position(region: region, state: r) ?? 0
        let total = LeagueHierarchy.seats(region: region, state: r).count + 1
        let toGo = max(0, LeagueBalance.promotionPDL - r.pdl)
        return VStack(spacing: 0) {
            InfoLine(label: "Rank", index: 0) {
                Text(r.rank.title).foregroundStyle(r.rank == .champion ? PokeUI.gold : PokeUI.text)
                Spacer(minLength: 2)
                Text("#\(position) of \(total)").font(.poke(9.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            InfoLine(label: "PDL", index: 1) {
                Text("\(r.pdl)").monospacedDigit()
                GameBar(fraction: Double(r.pdl) / Double(LeagueBalance.promotionPDL),
                        colors: [r.pdl < 150 ? PokeUI.red : PokeUI.blue], height: 4)
                Text(r.rank == .champion ? "title" : (toGo == 0 ? "ready!" : "\(toGo) to go"))
                    .font(.poke(8.5).monospacedDigit()).foregroundStyle(toGo == 0 ? PokeUI.gold : PokeUI.dim)
            }
            InfoLine(label: "Record", index: 2) {
                Text("\(r.wins)W \(r.losses)L").monospacedDigit()
                Spacer(minLength: 2)
                Text("streak \(r.streak) · best \(r.bestStreak)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            InfoLine(label: "Badges given", index: 3) { Text("\(r.badgesGiven)").monospacedDigit() }
            InfoLine(label: "Reputation", index: 4) {
                Text("\(r.reputation)").monospacedDigit()
                GameBar(fraction: Double(r.reputation) / 100, colors: [PokeUI.gold], height: 4)
            }
            InfoLine(label: r.rank == .champion ? "Defenses" : "Gym level", index: 5) {
                Text(r.rank == .champion ? "\(r.titleDefenses) title defenses" : "Lv \(r.gymLevel)").monospacedDigit()
            }
            InfoLine(label: "Recent", index: 6) {
                HStack(spacing: 2) {
                    ForEach(Array(r.recent.prefix(8).enumerated()), id: \.offset) { _, res in
                        Text(res.won ? "W" : "L").font(.poke(8))
                            .foregroundStyle(.white)
                            .frame(width: 13, height: 13)
                            .background(RoundedRectangle(cornerRadius: 2).fill(res.won ? PokeUI.green.opacity(0.75) : PokeUI.red.opacity(0.8)))
                            .help(res.summary)
                    }
                    if r.recent.isEmpty { Text("No battles yet").font(.poke(8.5)).foregroundStyle(PokeUI.dim) }
                }
            }
            if let last = r.news.first {
                Text(last.text)
                    .font(.poke(8.5)).foregroundStyle(last.personal ? PokeUI.text : PokeUI.dim)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 9).padding(.top, 4)
            }
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }
}

/// A striped info row (label cell + value), like the Summary screen.
private struct InfoLine<Value: View>: View {
    let label: String
    let index: Int
    @ViewBuilder var value: Value

    var body: some View {
        HStack(spacing: 5) {
            Text(label.uppercased())
                .font(.poke(9)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .frame(width: 86, height: 17, alignment: .leading)
                .padding(.leading, 8)
                .background(PokeUI.cell.opacity(index.isMultiple(of: 2) ? 1 : 0.82))
            HStack(spacing: 5) { value }
                .font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .lineLimit(1)
                .padding(.trailing, 7)
            Spacer(minLength: 0)
        }
        .frame(height: 17)
        .background(index.isMultiple(of: 2) ? PokeUI.panelAlt : PokeUI.panel)
        .padding(.horizontal, 5)
    }
}

/// Your gym: its look, you, your ace and the badge.
private struct GymWindow: View {
    let gym: PlayerGym
    let rank: LeagueRank
    let trainerSprite: String
    let ace: OwnedPokemon?
    let gymLevel: Int
    var onEdit: (() -> Void)?

    var body: some View {
        ZStack {
            GymLookBackdrop(look: GymLook(rawValue: gym.look) ?? .arena, color: TypeArt.color(gym.type))
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    LeagueBadgeIcon(art: gym.badgeArt, size: 18).help(gym.badgeName)
                    Text(gym.name).font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 2)
                    if let onEdit {
                        Button("Edit", action: onEdit).buttonStyle(PokeMiniButtonStyle())
                    }
                }
                .padding(.horizontal, 8).padding(.top, 6)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: -4) {
                    TrainerSprite(id: trainerSprite, size: 84)
                    if let ace {
                        SpriteImage(path: ace.spriteLocalPath, size: 54, grounded: true)
                            .scaleEffect(x: -1, y: 1)
                            .pokemonIdle(amplitude: 1.2, period: 1.6)
                            .padding(.bottom, 3)
                    }
                }
                HStack(spacing: 5) {
                    if rank.isMonotype { TypeChip(type: gym.type, height: 12) }
                    Text(rank == .champion ? "CHAMPION" : "GYM LV \(gymLevel)")
                        .font(.poke(8.5)).foregroundStyle(rank == .champion ? PokeUI.gold : PokeUI.dim)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).padding(.bottom, 6)
            }
        }
        .pokeWindow()
    }
}

/// Flat backdrops for the six gym looks (decorative only).
struct GymLookBackdrop: View {
    let look: GymLook
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                PokeUI.panel
                color.opacity(0.10)
                Rectangle().fill(PokeUI.panelAlt).frame(height: h * 0.32).offset(y: h * 0.68)
                Rectangle().fill(PokeUI.keyline.opacity(0.7)).frame(height: 1).offset(y: h * 0.68)
                switch look {
                case .arena:
                    Ellipse().strokeBorder(color.opacity(0.35), lineWidth: 1.5)
                        .frame(width: w * 0.7, height: h * 0.14).offset(x: w * 0.15, y: h * 0.76)
                case .cavern:
                    Path { p in
                        p.move(to: .zero)
                        var x: CGFloat = 0
                        var down = true
                        while x < w { x += 14; p.addLine(to: CGPoint(x: x, y: down ? 16 : 6)); down.toggle() }
                        p.addLine(to: CGPoint(x: w, y: 0))
                        p.closeSubpath()
                    }
                    .fill(PokeUI.ink.opacity(0.45))
                case .shrine:
                    Rectangle().fill(color.opacity(0.35)).frame(width: w * 0.8, height: 5).offset(x: w * 0.1, y: h * 0.18)
                    Rectangle().fill(color.opacity(0.25)).frame(width: 6, height: h * 0.5).offset(x: w * 0.2, y: h * 0.18)
                    Rectangle().fill(color.opacity(0.25)).frame(width: 6, height: h * 0.5).offset(x: w * 0.78, y: h * 0.18)
                case .tower:
                    ForEach(0..<5, id: \.self) { i in
                        Rectangle().fill(color.opacity(0.16)).frame(width: 8, height: h * 0.4)
                            .offset(x: w * 0.12 + CGFloat(i) * w * 0.18, y: h * 0.14)
                    }
                case .garden:
                    ForEach(0..<7, id: \.self) { i in
                        Circle().fill(PokeUI.green.opacity(0.18)).frame(width: 30, height: 30)
                            .offset(x: CGFloat(i) * w / 6 - 15, y: h * 0.56)
                    }
                case .harbor:
                    ForEach(0..<3, id: \.self) { i in
                        Rectangle().fill(PokeUI.blue.opacity(0.18)).frame(height: 2)
                            .offset(y: h * 0.78 + CGFloat(i) * 7)
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}

struct LeagueBadgeIcon: View {
    let art: Int
    var size: CGFloat = 20
    @State private var loaded: String?

    var body: some View {
        Group {
            if let path = loaded ?? BadgeArt.cachedPath(art) {
                SpriteImage(path: path, size: size)
            } else {
                Circle().fill(PokeUI.gold.opacity(0.6)).frame(width: size * 0.8, height: size * 0.8)
            }
        }
        .frame(width: size, height: size)
        .task(id: art) {
            guard BadgeArt.cachedPath(art) == nil else { return }
            loaded = await BadgeArt.ensure(art)
        }
    }
}

// MARK: Founding / editing your gym

private struct GymForm: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let existing: PlayerGym?
    var onDone: (() -> Void)?

    @State private var name = ""
    @State private var typeIndex = 0
    @State private var badgeName = ""
    @State private var badgeIndex = 0
    @State private var look = 0
    @State private var badgeEdited = false

    private var types: [String] { TypeChart.allTypes }
    private var type: String { existing?.type ?? types[typeIndex] }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            GymWindow(gym: preview, rank: .gymLeader, trainerSprite: game.trainerSpriteID,
                      ace: game.leagueCandidates(region).first { existing == nil && $0.types.contains(type) }
                        ?? game.leagueAce(region),
                      gymLevel: 1)
                .frame(width: 200)
            VStack(alignment: .leading, spacing: 5) {
                Text(existing == nil ? "FOUND YOUR \(region.name.uppercased()) GYM" : "EDIT YOUR GYM")
                    .font(.poke(10)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                row("Name") {
                    TextField(GymPresets.gymName(trainer: game.trainerName, type: type), text: $name)
                        .textFieldStyle(.plain).font(.poke(10)).foregroundStyle(PokeUI.text)
                }
                row("Type") {
                    if existing == nil {
                        stepper { typeIndex = (typeIndex + $0 + types.count) % types.count } content: {
                            TypeChip(type: type, height: 13)
                        }
                        Text(hint).font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        TypeChip(type: type, height: 13)
                        Text("fixed").font(.poke(8)).foregroundStyle(PokeUI.dim)
                    }
                }
                row("Badge") {
                    stepper { badgeIndex = (badgeIndex + $0 + GymPresets.badgeArts.count) % GymPresets.badgeArts.count } content: {
                        LeagueBadgeIcon(art: GymPresets.badgeArts[badgeIndex], size: 16)
                    }
                    TextField(GymPresets.badgeName(for: type), text: $badgeName)
                        .textFieldStyle(.plain).font(.poke(10)).foregroundStyle(PokeUI.text)
                        .onChange(of: badgeName) { _, _ in badgeEdited = true }
                }
                row("Look") {
                    stepper { look = (look + $0 + GymLook.allCases.count) % GymLook.allCases.count } content: {
                        Text((GymLook(rawValue: look) ?? .arena).name.uppercased()).font(.poke(9.5))
                            .foregroundStyle(PokeUI.text).frame(width: 60)
                    }
                }
                HStack {
                    if let onDone {
                        Button("Cancel", action: onDone).buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                    }
                    Spacer()
                    Button(existing == nil ? "Found Gym" : "Save") { submit() }
                        .buttonStyle(.game(PokeGameColors.fight, compact: true))
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pokeWindow()
        }
        .onAppear(perform: load)
    }

    private var preview: PlayerGym {
        PlayerGym(name: name.isEmpty ? GymPresets.gymName(trainer: game.trainerName, type: type) : name, type: type,
                  badgeName: badgeName.isEmpty ? GymPresets.badgeName(for: type) : badgeName,
                  badgeArt: GymPresets.badgeArts[badgeIndex], look: look, foundedAt: Date(), replacedLeaderID: "")
    }

    private var hint: String {
        let owned = game.allOwned().filter { $0.types.contains(type) }.count
        let replaced = LeagueHierarchy.replacedLeader(region: region, type: type)?.name ?? ""
        return "\(owned) owned · takes \(replaced)'s gym"
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 6) {
            Text(label.uppercased()).font(.poke(9)).foregroundStyle(PokeUI.dim).frame(width: 40, alignment: .leading)
            content()
        }
        .frame(height: 20)
    }

    private func stepper<C: View>(_ move: @escaping (Int) -> Void, @ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 3) {
            Button { move(-1) } label: { PokeArrow(color: PokeUI.frame, size: 7).scaleEffect(x: -1) }
                .buttonStyle(.plain).frame(width: 14, height: 18).contentShape(Rectangle())
            content()
            Button { move(1) } label: { PokeArrow(color: PokeUI.frame, size: 7) }
                .buttonStyle(.plain).frame(width: 14, height: 18).contentShape(Rectangle())
        }
    }

    private func load() {
        guard let existing else {
            // Suggest the type you own the most of.
            let counts = Dictionary(grouping: game.allOwned().flatMap(\.types), by: { $0 }).mapValues(\.count)
            if let best = counts.max(by: { $0.value < $1.value })?.key, let i = types.firstIndex(of: best) { typeIndex = i }
            return
        }
        name = existing.name
        badgeName = existing.badgeName
        badgeIndex = GymPresets.badgeArts.firstIndex(of: existing.badgeArt) ?? 0
        look = existing.look
    }

    private func submit() {
        let art = GymPresets.badgeArts[badgeIndex]
        if existing != nil {
            game.updateGym(region: region, name: name, badgeName: badgeName, badgeArt: art, look: look)
            onDone?()
        } else {
            game.foundGym(region: region, name: name, type: type, badgeName: badgeEdited ? badgeName : "",
                          badgeArt: art, look: look)
        }
    }
}

// MARK: Team

private struct TeamScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion

    var body: some View {
        let r = game.regionLeague(region)
        let team = game.leagueTeam(region)
        let candidates = game.leagueCandidates(region)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                SectionLabel(text: "Defense team")
                if let type = game.leagueSpecialty(region) {
                    TypeChip(type: type, height: 11)
                    Text("ONLY").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                } else {
                    Text("CHAMPION · ANY TYPE").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                }
                Spacer()
                Text("\(team.count)/\(LeagueBalance.teamSize)").font(.poke(9.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            HStack(spacing: 4) {
                ForEach(0..<LeagueBalance.teamSize, id: \.self) { i in
                    if i < team.count {
                        TeamSlot(mon: team[i], isAce: i == 0) {
                            game.setLeagueAce(team[i], region: region)
                        } onRemove: {
                            game.removeFromLeagueTeam(team[i], region: region)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 5).fill(PokeUI.panel)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(PokeUI.keyline.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3])))
                            .frame(height: 62)
                    }
                }
            }
            Text(candidates.isEmpty
                 ? "No free \(game.leagueSpecialty(region)?.capitalized ?? "") Pokémon. A Pokémon defends one region only."
                 : "ADD (\(candidates.count)) — a Pokémon defends one region only")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(candidates, id: \.uuid) { mon in
                        Button { game.addToLeagueTeam(mon, region: region) } label: {
                            VStack(spacing: 0) {
                                SpriteImage(path: mon.spriteLocalPath, size: 34, trimmed: true)
                                LevelText(level: mon.level, size: 8.5)
                            }
                            .frame(width: 44, height: 48)
                            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(game.leagueTeamBlockReason(mon, region: region) != nil)
                        .help(game.leagueTeamBlockReason(mon, region: region) ?? "Add \(mon.displayName)")
                    }
                }
            }
            .frame(height: 50)
            .opacity(r.isFounded ? 1 : 0.4)
        }
    }

    private struct TeamSlot: View {
        let mon: OwnedPokemon
        let isAce: Bool
        let onAce: () -> Void
        let onRemove: () -> Void
        @State private var hovering = false

        var body: some View {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 1) {
                    SpriteImage(path: mon.spriteLocalPath, size: 38, trimmed: true)
                    Text(mon.displayName).font(.poke(8)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.7)
                    LevelText(level: mon.level, size: 8)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .background(RoundedRectangle(cornerRadius: 5).fill(isAce ? PokeUI.cell : PokeUI.panel))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(isAce ? PokeUI.gold : PokeUI.keyline, lineWidth: isAce ? 1.5 : 1))
                if isAce {
                    Text("ACE").font(.poke(7.5)).foregroundStyle(PokeUI.ink)
                        .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                        .padding(3)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                if hovering {
                    Button(action: onRemove) {
                        Text("×").font(.poke(10)).foregroundStyle(.white).frame(width: 14, height: 14)
                            .background(Circle().fill(PokeUI.red))
                    }
                    .buttonStyle(.plain).padding(2)
                    .help("Remove from the team")
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture(count: 2, perform: onAce)
            .contextMenu {
                Button("Make Ace", action: onAce)
                Button("Remove", action: onRemove)
            }
            .help(isAce ? "\(mon.displayName) — your ace leads every battle" : "Double-click to make \(mon.displayName) your ace")
        }
    }
}

// MARK: Ranking

private struct RankingScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion

    var body: some View {
        let r = game.regionLeague(region)
        let rows = LeagueHierarchy.ranking(region: region, state: r, playerName: game.trainerName, playerSprite: game.trainerSpriteID)
        let top = Array(rows.prefix(5))
        let leaders = Array(rows.dropFirst(5))
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                header("Champion & Elite Four")
                ForEach(Array(top.enumerated()), id: \.offset) { i, row in RankRow(position: i + 1, row: row) }
                Spacer(minLength: 4)
                standing(r, position: (rows.firstIndex(where: \.isPlayer) ?? 0) + 1, total: rows.count)
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .pokeWindow()
            VStack(alignment: .leading, spacing: 0) {
                header("Gym Leaders")
                ForEach(Array(leaders.enumerated()), id: \.offset) { i, row in RankRow(position: i + 6, row: row) }
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .pokeWindow()
        }
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased()).font(.poke(8.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            .padding(.leading, 3).frame(height: 14)
    }

    private func standing(_ r: RegionLeagueState, position: Int, total: Int) -> some View {
        let next = LeagueHierarchy.promotionTarget(region: region, state: r)
        return VStack(alignment: .leading, spacing: 2) {
            Text("YOU: #\(position) of \(total) · \(r.pdl) PDL").font(.poke(9).monospacedDigit()).foregroundStyle(PokeUI.text)
            Text(next.map { "Next seat: \($0.name) (\($0.rank.title))" } ?? "You hold the title. Defend it!")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
        }
        .padding(.horizontal, 4)
    }

    private struct RankRow: View {
        let position: Int
        let row: LeagueHierarchy.Row

        var body: some View {
            HStack(spacing: 4) {
                Text("\(position)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim).frame(width: 14, alignment: .trailing)
                if row.isPlayer { PokeArrow(size: 6) } else { Color.clear.frame(width: 5) }
                TrainerSprite(id: row.sprite, size: 17)
                Text(row.name).font(.poke(9.5)).foregroundStyle(row.isPlayer ? PokeUI.gold : PokeUI.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if !row.type.isEmpty { TypeIcon(type: row.type, size: 11) }
                Text(row.rank == .champion ? "CHAMP" : "\(row.rating)")
                    .font(.poke(8.5).monospacedDigit()).foregroundStyle(row.rank == .champion ? PokeUI.gold : PokeUI.dim)
                    .frame(width: 34, alignment: .trailing)
            }
            .frame(height: 17)
            .background(row.isPlayer ? PokeUI.cell.opacity(0.7) : Color.clear)
        }
    }
}

// MARK: Challengers

private struct ChallengesScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion

    var body: some View {
        let r = game.regionLeague(region)
        let pending = r.pending.sorted { order($0.kind) < order($1.kind) }
        VStack(alignment: .leading, spacing: 4) {
            if pending.isEmpty {
                Text("No one is waiting right now. Challengers arrive every few hours — your gym handles most of them on its own, and the big ones wait here for you.")
                    .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pokeWindow()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(pending) { c in ChallengeCard(region: region, challenge: c) }
                    }
                }
                .frame(maxHeight: pending.count > 2 ? 96 : CGFloat(pending.count) * 46)
            }
            HStack(spacing: 4) {
                SectionLabel(text: "Around \(region.name)")
            }
            .frame(height: 14)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(r.news.prefix(pending.isEmpty ? 5 : 3).enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(item.date.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))
                            .font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.dim).frame(width: 44, alignment: .leading)
                        Text(item.text).font(.poke(8.5)).foregroundStyle(item.personal ? PokeUI.text : PokeUI.dim)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                if r.news.isEmpty { Text("Quiet for now.").font(.poke(8.5)).foregroundStyle(PokeUI.dim) }
            }
            .padding(.horizontal, 4)
        }
    }

    private func order(_ kind: LeagueChallengeKind) -> Int {
        switch kind {
        case .promotion: 0
        case .permanence: 1
        case .title: 2
        case .rival: 3
        default: 4
        }
    }
}

private struct ChallengeCard: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let challenge: LeagueChallenge

    var body: some View {
        let foe = challenge.foe
        let block = game.leagueBattleBlockReason(region)
        HStack(spacing: 6) {
            TrainerSprite(id: foe.sprite, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(foe.fullName.uppercased()).font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
                    Text(challenge.kind.label.uppercased()).font(.poke(7.5)).foregroundStyle(.white)
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 3).fill(tagColor))
                }
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        ShinyStar().fill(i < foe.stars ? PokeUI.gold : PokeUI.keyline).frame(width: 8, height: 8)
                    }
                    ForEach(0..<foe.team.count, id: \.self) { _ in PokeballView(size: 8) }
                    Text("Lv\(foe.level)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.text)
                    Text(stakes).font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
                }
                Text(foe.line).font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            VStack(spacing: 2) {
                Button("Battle") { Task { await game.startLeagueNetworkBattle(region: region, challengeID: challenge.id) } }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(block != nil || game.isBusy)
                    .help(block ?? "Fight \(foe.name) with your \(region.name) team")
                if let expires = challenge.expiresAt {
                    Text("leaves \(expires.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))")
                        .font(.poke(7.5)).foregroundStyle(PokeUI.dim)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 42)
        .pokeWindow(fill: challenge.kind == .promotion || challenge.kind == .permanence ? PokeUI.panelAlt : PokeUI.panel, radius: 6)
    }

    private var tagColor: Color {
        switch challenge.kind {
        case .promotion: PokeUI.gold.opacity(0.85)
        case .permanence, .title: PokeUI.red
        case .rival: Color(hex: 0x7C5CD6)
        default: PokeUI.blue.opacity(0.8)
        }
    }

    private var stakes: String {
        switch challenge.kind {
        case .promotion: "win: move up"
        case .permanence: "lose: step down"
        default: "+\(LeagueBalance.hardWinPDL) / −\(LeagueBalance.hardLossPDL)"
        }
    }
}

// MARK: - Legacy

private struct LegacyScreen: View {
    @EnvironmentObject var game: GameStore
    let onBack: () -> Void

    var body: some View {
        let n = game.network
        let reign = currentReignDays()
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                SectionLabel(text: "Legacy")
                Spacer()
            }
            .frame(height: 20)
            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 0) {
                    InfoLine(label: "Gyms founded", index: 0) { Text("\(n.gymsFounded)").monospacedDigit() }
                    InfoLine(label: "Promotions", index: 1) { Text("\(n.promotions)").monospacedDigit() }
                    InfoLine(label: "Titles won", index: 2) { Text("\(n.titlesWon)").monospacedDigit() }
                    InfoLine(label: "Reclaimed", index: 3) { Text("\(n.titlesReclaimed)").monospacedDigit() }
                    InfoLine(label: "Best PDL", index: 4) { Text("\(n.bestPDL)").monospacedDigit() }
                    InfoLine(label: "Best streak", index: 5) { Text("\(n.bestStreak) defenses").monospacedDigit() }
                    InfoLine(label: "Longest reign", index: 6) { Text("\(max(n.longestReignDays, reign)) days").monospacedDigit() }
                    InfoLine(label: "Rivals", index: 7) {
                        Text(n.rivals.isEmpty ? "none yet" : n.rivals.map { "\($0.name) \($0.playerWins)–\($0.rivalWins)" }.joined(separator: "  "))
                            .minimumScaleFactor(0.7)
                    }
                }
                .padding(.vertical, 5)
                .frame(width: 250)
                .frame(maxHeight: .infinity, alignment: .top)
                .pokeWindow()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        if n.legacy.isEmpty {
                            Text("Your story starts when you found your first gym.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                        }
                        ForEach(Array(n.legacy.enumerated()), id: \.offset) { _, entry in
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(entry.date.formatted(.dateTime.day().month(.abbreviated).year())) · \((GymRegion(rawValue: entry.region)?.name ?? entry.region).uppercased())")
                                    .font(.poke(7.5)).foregroundStyle(PokeUI.gold)
                                Text(entry.text).font(.poke(9)).foregroundStyle(PokeUI.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
                .pokeWindow()
            }
        }
    }

    private func currentReignDays() -> Int {
        game.unlockedNetworkRegions.compactMap { r -> Int? in
            let s = game.regionLeague(r)
            guard s.rank == .champion, let since = s.rankSince else { return nil }
            return Int(Date().timeIntervalSince(since) / 86_400)
        }.max() ?? 0
    }
}

// MARK: - Notch notification

/// Region + trainer on the left wing, the news on the right (the middle sits
/// behind the camera housing).
struct LeagueToastView: View {
    let toast: LeagueToast
    /// Width of the hidden middle (the hardware notch).
    let gap: CGFloat
    @State private var shown = false

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                if let sprite = toast.sprite {
                    TrainerSprite(id: sprite, size: 26)
                        .offset(y: 2)
                }
                Text(toast.region.name.uppercased()).font(.poke(10)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: LeagueToastMetrics.side, alignment: .trailing)
            .padding(.trailing, 6)
            Color.clear.frame(width: gap)
            Text(toast.text).font(.poke(10)).foregroundStyle(color).pokeTextShadow()
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: LeagueToastMetrics.side, alignment: .leading)
                .padding(.leading, 6)
        }
        .scaleEffect(shown ? 1 : 0.8)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.7).delay(0.15)) { shown = true } }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch toast.tone {
        case .good: PokeUI.green
        case .bad: Color(hex: 0xF19A8C)
        case .alert: PokeUI.gold
        case .info: PokeUI.text
        }
    }
}

enum LeagueToastMetrics {
    /// Each wing beside the hardware notch.
    nonisolated static let side: CGFloat = 112
    nonisolated static func width(base: CGFloat) -> CGFloat { base + 2 * (side + 6) }
}
