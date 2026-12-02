//
//  LeagueNetworkViews.swift
//  PokeNotch
//
//  The League tab. Before your career starts: every region, pick where to found
//  your gym. After: your career's screens (your gym, challengers, ranking,
//  your record in LeagueRecordViews.swift) and, from the region plate, moving to another region. Your party is
//  the team that defends your gym (Party tab, with its moves).
//  DS-game look: framed windows, the game font, pixel sprites, flat colors.
//  The gym form lives in LeagueGymForm.swift, the move picker in Views/MovePicker.swift.
//

import SwiftUI

struct LeagueNetworkView: View {
    @EnvironmentObject var game: GameStore
    @State private var screen: Screen
    @State private var page: CareerPage

    enum CareerPage: Hashable { case gym, ranking, challenges, worlds, record }
    enum Screen: Equatable {
        /// Your career (or, before it starts, the region list).
        case home
        /// Every region, to move your career.
        case regions
        case found(GymRegion)
        case move(GymRegion)
    }

    init(initialPage: CareerPage = .gym, screen: Screen = .home) {
        _page = State(initialValue: initialPage)
        _screen = State(initialValue: screen)
    }

    var body: some View {
        Group {
            switch screen {
            case .found(let region):
                GymForm(mode: .found(region)) { go(.home) }
            case .move(let region):
                GymForm(mode: .move(region)) { go(.regions) } onDone: { page = .gym; go(.home) }
            case .regions:
                RegionsScreen(onBack: { go(.home) }) { go(.move($0)) }
            case .home:
                if let career = game.leagueCareer {
                    CareerScreen(region: career, page: $page) { go(.regions) }
                } else {
                    RegionsScreen(onBack: nil) { go(.found($0)) }
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { game.leagueNetworkTick() }
    }

    private func go(_ next: Screen) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { screen = next }
    }
}

// MARK: - Regions

/// All eight regions: where to found your gym, or where to move your career.
private struct RegionsScreen: View {
    @EnvironmentObject var game: GameStore
    /// Nil before your career starts (nothing to go back to).
    let onBack: (() -> Void)?
    let onPick: (GymRegion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let onBack { Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle()) }
                SectionLabel(text: onBack == nil ? "Pokémon League Network" : "Move your career")
                Spacer()
                Text(onBack == nil ? "Pick where your career starts" : "You start over as a Gym Leader")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            }
            .frame(height: 18)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                ForEach(GymRegion.allCases, id: \.self) { r in
                    RegionCard(region: r, isCareer: game.leagueCareer == r, moving: onBack != nil) {
                        guard game.networkUnlocked(r), game.leagueCareer != r else { return }
                        onPick(r)
                    }
                }
            }
        }
    }
}

private struct RegionCard: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let isCareer: Bool
    let moving: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let unlocked = game.networkUnlocked(region)
        let r = game.regionLeague(region)
        let active = unlocked && !isCareer
        Button(action: action) {
            HStack(spacing: 6) {
                if isCareer, let gym = r.gym {
                    LeagueBadgeIcon(art: gym.badgeArt, tint: gym.badgeTint, size: 18)
                } else {
                    Circle().fill(PokeUI.keyline.opacity(unlocked ? 0.8 : 0.35)).frame(width: 14, height: 14)
                }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(region.name.uppercased()).font(.poke(11)).foregroundStyle(unlocked ? PokeUI.text : PokeUI.dim)
                            .pokeTextShadow()
                        if isCareer {
                            Text("YOUR LEAGUE").font(.poke(8)).foregroundStyle(PokeUI.ink)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 3).fill(PokeUI.gold))
                        }
                        Spacer(minLength: 2)
                        // The best gym you've had there (or have now).
                        let stars = isCareer ? r.build.stars : game.network.heritage[region.rawValue] ?? 0
                        if stars > 0 { GymStars(count: stars, size: 7, filledOnly: true) }
                    }
                    detail(unlocked: unlocked, r: r)
                }
            }
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering && active ? PokeUI.panelAlt : PokeUI.panel))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(isCareer ? PokeUI.gold.opacity(0.8) : (hovering && active ? PokeUI.frame.opacity(0.8) : PokeUI.keyline),
                              lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(!unlocked ? "Beat the \(region.name) League to join"
              : isCareer ? "Your career is here" : (moving ? "Move your career to \(region.name)" : "Found your gym in \(region.name)"))
    }

    @ViewBuilder
    private func detail(unlocked: Bool, r: RegionLeagueState) -> some View {
        if !unlocked {
            Text("Beat the \(region.name) League to join").font(.poke(8.5)).foregroundStyle(PokeUI.dim.opacity(0.7))
        } else if isCareer {
            HStack(spacing: 5) {
                Text(r.rank.title).font(.poke(8.5)).foregroundStyle(r.rank == .champion ? PokeUI.gold : PokeUI.text)
                Text("\(r.pdl) PDL").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
        } else {
            HStack(spacing: 3) {
                Text(moving ? "Move here" : "Found your gym").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                PokeArrow(color: PokeUI.gold, size: 5)
                Text(r.news.first?.text ?? "").font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                    .padding(.leading, 3)
            }
        }
    }
}

// MARK: - Your career

private struct CareerScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @Binding var page: LeagueNetworkView.CareerPage
    let onRegions: () -> Void

    var body: some View {
        let r = game.regionLeague(region)
        VStack(spacing: 5) {
            // Your gym first, then what needs you (challengers), then your standing. Your
            // team is your Party (main menu), with its moves.
            PokeSegmentBar(items: [.init(id: LeagueNetworkView.CareerPage.gym, title: "Gym"),
                                   .init(id: .challenges, title: "Challengers", short: "Fights", badge: r.pending.count),
                                   .init(id: .ranking, title: "Ranking", short: "Rank"),
                                   .init(id: .worlds, title: "Worlds", badge: game.worldsMatch() == nil ? 0 : 1),
                                   .init(id: .record, title: "Record")],
                           selection: $page) {
                RegionPlate(region: region, action: onRegions)
            }

            Group {
                switch page {
                case .gym: GymScreen(region: region)
                case .ranking: RankingScreen(region: region)
                case .challenges: ChallengesScreen(region: region)
                case .worlds: WorldsScreen(region: region)
                case .record: RecordScreen(region: region)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

/// The region your career runs in, as the label at the start of the League's page
/// slot (gold, like a place name); click to move to another one.
private struct RegionPlate: View {
    let region: GymRegion
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(region.name.uppercased()).font(.poke(10.5)).fixedSize()
                    .foregroundStyle(PokeUI.gold).pokeTextShadow()
                PokeArrow(color: hovering ? PokeUI.frame : PokeUI.dim, size: 5).rotationEffect(.degrees(90))
            }
            .padding(.horizontal, 7)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 4).fill(hovering ? PokeUI.panelAlt : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Move your career to another region")
    }
}

// MARK: Gym

/// The League's home: your room with everyone walking around, your standing and
/// your partner side by side, and the game's text box (today's tasks, news).
private struct GymScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @State private var editing = false
    @State private var building: Bool
    @State private var photographing = false
    @State private var talk: RivalTalk?

    init(region: GymRegion, building: Bool = false) {
        self.region = region
        _building = State(initialValue: building)
    }

    var body: some View {
        let r = game.regionLeague(region)
        if editing, r.gym != nil {
            GymForm(mode: .edit(region)) { editing = false } onDone: { editing = false }
        } else if building, r.gym != nil {
            GymBuildScreen(region: region) { building = false }
        } else if photographing, r.gym != nil {
            GymPhotoScreen { photographing = false }
        } else if let gym = r.gym {
            VStack(spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    GymScene(gym: gym, rank: r.rank, team: game.teamMembers(), region: region, build: r.build,
                             reputation: r.reputation, visitor: talk == nil ? game.rivalVisit?.rival : nil,
                             onTalk: startTalk, onBuild: { building = true }, onPhoto: { photographing = true }) { editing = true }
                        .frame(width: 250)
                    panel(r)
                }
                .frame(height: 131)
                // The Partner screen's text box: today's tasks, a raid, an egg, the League…
                TimelineView(.periodic(from: .now, by: 2)) { timeline in
                    // Your gym's own lines take turns with the day's news, so they never hide a raid or a promotion.
                    let visitor = game.rivalVisit?.rival
                    let canBuild = GymBuilding.canBuild(r.build)
                    let turn = StatusRotation.turn(at: timeline.date, of: 1 + (visitor == nil ? 0 : 1) + (canBuild ? 1 : 0))
                    if let visitor, turn == 0 {
                        PokeDialogBox(text: "\(visitor.name) came to see you. Click to talk.", hasMore: true, onAdvance: startTalk)
                    } else if canBuild, turn == (visitor == nil ? 0 : 1) {
                        PokeDialogBox(text: "You have \(GymBuilding.money(r.build.funds)) for your gym. Click to build something.",
                                      hasMore: true) { building = true }
                    } else {
                        let status = game.homeStatus(now: timeline.date)
                        PokeDialogBox(text: status.detail.isEmpty ? status.title : "\(status.title) \(status.detail)",
                                      hasMore: status.onClick != nil, onAdvance: status.onClick)
                    }
                }
                .frame(height: 32)
            }
            .overlay {
                if let talk { RivalTalkBox(talk: talk, onAdvance: advanceTalk).transition(.opacity) }
            }
        }
    }

    private func startTalk() {
        guard talk == nil, let visit = game.rivalVisit else { return }
        withAnimation(.easeOut(duration: 0.2)) { talk = RivalTalk(rival: visit.rival, pages: visit.pages) }
    }

    /// The next page; after their last words, what they left you.
    private func advanceTalk() {
        guard var t = talk else { return }
        if t.index + 1 >= t.pages.count, !t.finished {
            t.pages += game.finishRivalVisit()
            t.finished = true
        }
        t.index += 1
        withAnimation(.easeOut(duration: 0.2)) { talk = t.index < t.pages.count ? t : nil }
    }

    private func panel(_ r: RegionLeagueState) -> some View {
        let position = LeagueHierarchy.position(region: region, state: r) ?? 0
        let total = LeagueHierarchy.seats(region: region, state: r).count + 1
        let toGo = max(0, LeagueBalance.promotionPDL - r.pdl)
        let partner = game.activePokemon()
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
                Text("\(game.career.wins)W \(game.career.losses)L").monospacedDigit()
                Spacer(minLength: 2)
                HStack(spacing: 2) {
                    ForEach(Array(r.recent.prefix(5).enumerated()), id: \.offset) { _, res in
                        Text(res.won ? "W" : "L").font(.poke(7.5))
                            .foregroundStyle(.white)
                            .frame(width: 11, height: 11)
                            .background(RoundedRectangle(cornerRadius: 2).fill(res.won ? PokeUI.green.opacity(0.75) : PokeUI.red.opacity(0.8)))
                            .help(res.summary)
                    }
                }
            }
            PartnerRows(partner: partner, startIndex: 3)
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }
}

/// The Partner screen's essentials inside the League: your partner's level and
/// Exp., today's work, and candy to feed it.
private struct PartnerRows: View {
    @EnvironmentObject var game: GameStore
    let partner: OwnedPokemon?
    let startIndex: Int
    private let levels = LevelService()

    var body: some View {
        if let partner {
            let level = partner.level
            let needed = max(1, levels.xpToNext(level: level))
            let isMax = level >= levels.maxLevel
            InfoLine(label: "Partner", index: startIndex) {
                Text(partner.displayName).lineLimit(1).minimumScaleFactor(0.7)
                if partner.isShiny { ShinyStar().fill(PokeUI.gold).frame(width: 8, height: 8) }
                LevelText(level: level, size: 9.5)
                GameBar(fraction: isMax ? 1 : Double(partner.currentXP) / Double(needed), colors: [PokeUI.blue], height: 3)
                    .help(isMax ? "Max level" : "\(partner.currentXP.formatted()) / \(needed.formatted()) Exp.")
            }
            // Put off with "Later"? The Exp. row becomes the way back to it.
            if let evolution = game.deferredEvolution(for: partner) {
                InfoLine(label: "Evolution", index: startIndex + 1) {
                    PokeArrow(color: PokeUI.gold, size: 6)
                    Text(evolution.displayName).foregroundStyle(PokeUI.gold)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 2)
                    Button("Evolve") { Task { await game.resumeEvolution() } }
                        .buttonStyle(PokeMiniButtonStyle())
                        .disabled(game.isBusy)
                        .help("\(partner.displayName) is ready to evolve into \(evolution.displayName)!")
                }
            } else {
                InfoLine(label: "To next Lv.", index: startIndex + 1) {
                    Text(isMax ? "—" : (needed - partner.currentXP).formatted()).monospacedDigit()
                    Text("Exp.").foregroundStyle(PokeUI.dim)
                }
            }
            InfoLine(label: "Today", index: startIndex + 2) {
                let commits = game.todayActivitySnapshot()?.commitCount ?? 0
                Text("\(commits) commit\(commits == 1 ? "" : "s")").monospacedDigit()
                Text("·").foregroundStyle(PokeUI.dim)
                Text("\(game.liveTodayCharacters.formatted()) keys").monospacedDigit()
            }
            InfoLine(label: "Candy", index: startIndex + 3) {
                CandyIcon(size: 9)
                Text("\(game.candy)").monospacedDigit()
                Spacer(minLength: 2)
                if !isMax {
                    Button("Feed · \(game.feedCost(partner))") { game.feedCandy(partner) }
                        .buttonStyle(PokeMiniButtonStyle())
                        .disabled(!game.canFeed(partner))
                        .help(game.canFeed(partner) ? "Spend \(game.feedCost(partner)) candy to give \(partner.displayName) +1 level"
                                                     : "Needs \(game.feedCost(partner)) candy — earn it from daily tasks, battles and Box transfers")
                }
            }
        }
    }
}

/// A striped info row (label cell + value), like the Summary screen.
struct InfoLine<Value: View>: View {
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

/// Your room at your current rank: the gym, the Elite Four room or the Champion's.
struct GymWindow: View {
    @EnvironmentObject var game: GameStore
    let gym: PlayerGym
    let rank: LeagueRank
    let trainerName: String
    let trainerSprite: String
    /// Your team: the first three stand with you.
    let team: [OwnedPokemon]
    let gymLevel: Int
    var onEdit: (() -> Void)?

    var body: some View {
        ZStack {
            LeagueRoomBackdrop(rank: rank, room: gym.room(for: rank), color: TypeArt.color(gym.type))
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    LeagueBadgeIcon(art: gym.badgeArt, tint: gym.badgeTint, size: 18).help(gym.badgeName)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(rank == .gymLeader ? gym.name : "\(trainerName)'s room")
                            .font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                            .lineLimit(1).minimumScaleFactor(0.6)
                        if !gym.title.isEmpty {
                            Text("\(trainerName), \(gym.title)").font(.poke(8)).foregroundStyle(PokeUI.gold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    Spacer(minLength: 2)
                    if let onEdit {
                        Button("Edit", action: onEdit).buttonStyle(PokeMiniButtonStyle())
                    }
                }
                .padding(.horizontal, 8).padding(.top, 6)
                Spacer(minLength: 0)
                lineup
                HStack(spacing: 5) {
                    TypeChip(type: gym.type, height: 12)
                    Text(rank == .champion ? "CHAMPION" : (rank == .eliteFour ? "ELITE FOUR" : "GYM LV \(gymLevel)"))
                        .font(.poke(8.5)).foregroundStyle(rank == .champion ? PokeUI.gold : PokeUI.text.opacity(0.9))
                        .pokeTextShadow()
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).padding(.bottom, 6)
            }
        }
        .pokeWindow()
        .task(id: shown.map(\.pokemonID)) { await game.ensureHeights(shown.map(\.pokemonID)) }
    }

    private var shown: [OwnedPokemon] { Array(team.prefix(3)) }

    /// You and the first three of your team, to scale once their heights are known
    /// (everyone smaller when they don't fit side by side).
    @ViewBuilder
    private var lineup: some View {
        let meters = shown.map { game.heightMeters(pokemonID: $0.pokemonID) }
        if !shown.isEmpty, meters.allSatisfy({ $0 != nil }) {
            ViewThatFits(in: .horizontal) {
                scaled(meters.compactMap { $0 }, budget: 88)
                scaled(meters.compactMap { $0 }, budget: 74)
                scaled(meters.compactMap { $0 }, budget: 62)
                scaled(meters.compactMap { $0 }, budget: 50)
                scaled(meters.compactMap { $0 }, budget: 40)
            }
        } else {
            HStack(alignment: .bottom, spacing: -8) {
                TrainerSprite(id: trainerSprite, size: 80)
                ForEach(Array(shown.enumerated()), id: \.offset) { i, mon in
                    SpriteImage(path: mon.spriteLocalPath, size: 42, grounded: true)
                        .scaleEffect(x: -1, y: 1)
                        .pokemonIdle(amplitude: 1.2, period: 1.6 + Double(i) * 0.2)
                        .padding(.bottom, 3)
                }
            }
        }
    }

    private func scaled(_ meters: [Double], budget: CGFloat) -> some View {
        let h = RealSize.heights([RealSize.trainerMeters] + meters, budget: budget)
        return HStack(alignment: .bottom, spacing: 3) {
            TrainerSprite(id: trainerSprite, figureHeight: h[0])
            ForEach(Array(shown.enumerated()), id: \.offset) { i, mon in
                HeightSprite(path: mon.spriteLocalPath, height: h[i + 1], maxWidth: 64, flipped: true)
                    .pokemonIdle(amplitude: 1.2, period: 1.6 + Double(i) * 0.2)
            }
        }
        .padding(.bottom, 3)
    }
}

/// Your badge: the official artwork, optionally recolored (BadgeTint).
struct LeagueBadgeIcon: View {
    let art: Int
    var tint: Int = 0
    var size: CGFloat = 20
    @State private var loaded: String?

    var body: some View {
        Group {
            if let path = loaded ?? BadgeArt.cachedPath(art) {
                if let hex = BadgeTint(rawValue: tint)?.hex {
                    SpriteImage(path: path, size: size)
                        .grayscale(1)
                        .brightness(0.18)
                        .colorMultiply(Color(hex: UInt(hex)))
                } else {
                    SpriteImage(path: path, size: size)
                }
            } else {
                Circle().fill((BadgeTint(rawValue: tint)?.hex).map { Color(hex: UInt($0)) } ?? PokeUI.gold.opacity(0.6))
                    .frame(width: size * 0.8, height: size * 0.8)
            }
        }
        .frame(width: size, height: size)
        .task(id: art) {
            guard BadgeArt.cachedPath(art) == nil else { return }
            loaded = await BadgeArt.ensure(art)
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
            Text("Reputation \(r.reputation) · badges given \(r.badgesGiven)\(r.rank == .champion ? " · \(r.titleDefenses) title defenses" : "")")
                .font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim).lineLimit(1)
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
    @State private var showsFriends = false

    var body: some View {
        if showsFriends { FriendsScreen(region: region) { showsFriends = false } } else { waiting }
    }

    private var waiting: some View {
        let r = game.regionLeague(region)
        let pending = r.pending.sorted { order($0.kind) < order($1.kind) }
        return VStack(alignment: .leading, spacing: 4) {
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
                Spacer(minLength: 4)
                Button(game.friends.isEmpty ? "Battle a friend" : "Friends · \(game.friends.count)") { showsFriends = true }
                    .buttonStyle(PokeMiniButtonStyle())
                    .help("Battle your friends' teams with a code")
            }
            .frame(height: 16)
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
                    Text(tagText).font(.poke(7.5).monospacedDigit()).foregroundStyle(.white)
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
                Text(foe.rivalID == nil ? foe.line : "“\(foe.line)”").font(.poke(8)).foregroundStyle(PokeUI.dim)
                    .lineLimit(1).minimumScaleFactor(0.7)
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

    /// "RIVAL", with the score between you once you've fought.
    private var tagText: String {
        let label = challenge.kind.label.uppercased()
        guard let rival = game.rival(challenge.foe.rivalID), rival.meetings > 0 else { return label }
        return "\(label) \(rival.playerWins)–\(rival.rivalWins)"
    }

    private var tagColor: Color {
        switch challenge.kind {
        case .promotion: PokeUI.gold.opacity(0.85)
        case .permanence, .title: PokeUI.red
        case .rival: RivalColors.fill
        default: PokeUI.blue.opacity(0.8)
        }
    }

    /// What losing costs, with your healing room.
    private var lossPDL: Int {
        -GymBuilding.pdl(LeagueBalance.pdlDelta(kind: challenge.kind, won: false), build: game.regionLeague(region).build)
    }

    private var stakes: String {
        switch challenge.kind {
        case .promotion: "win: move up"
        case .permanence: "lose: step down"
        default: "+\(LeagueBalance.hardWinPDL) / −\(lossPDL) · \(GymBuilding.money(game.gymPrize(region, kind: challenge.kind, won: true)))"
        }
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
