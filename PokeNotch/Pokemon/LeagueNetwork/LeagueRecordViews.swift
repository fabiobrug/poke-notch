//
//  LeagueRecordViews.swift
//  PokeNotch
//
//  Your career as a fighter: the card (record, fame, world ranking, titles) and,
//  next to it, every fight, your rivals, the world ranking, your story and numbers.
//  The fights are read from disk a page at a time, only while this is open.
//

import SwiftUI

struct RecordScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @State private var page: Page
    @State private var fights: [LeagueFight] = []
    @State private var limit = Self.pageSize
    @State private var world: [WorldRanking.Row] = []

    enum Page: Hashable { case fights, rivals, world, story, stats }
    private static let pageSize = 40

    init(region: GymRegion, page: Page = .fights) {
        self.region = region
        _page = State(initialValue: page)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            FighterCard(region: region, world: world.first(where: \.isPlayer)?.position, worldCount: world.count)
                .frame(width: 226)
            VStack(spacing: 4) {
                PokeSegmentBar(items: [.init(id: Page.fights, title: "Fights"), .init(id: .rivals, title: "Rivals"),
                                       .init(id: .world, title: "World"),
                                       .init(id: .story, title: "Story"), .init(id: .stats, title: "Stats")],
                               selection: $page, height: 20)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .pokeWindow()
            }
        }
        // Again after each fight (and for more of them when you reach the end).
        .task(id: [game.career.wins, game.career.losses, limit]) {
            let log = game.fightLog, limit = limit
            fights = await Task.detached(priority: .userInitiated) { log.newest(limit) }.value
        }
        .task(id: game.regionLeague(region).pdl) {
            let network = game.network, name = game.trainerName, sprite = game.trainerSpriteID, region = region
            world = await Task.detached(priority: .userInitiated) {
                WorldRanking.rows(network, career: region, playerName: name, playerSprite: sprite)
            }.value
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .fights: fightList
        case .rivals: RivalsPage()
        case .world: WorldList(rows: WorldRanking.shown(world))
        case .story: story
        case .stats: RecordStats()
        }
    }

    private var fightList: some View {
        let total = game.career.wins + game.career.losses
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 2) {
                if total == 0 {
                    Text("Your first fight will show up here.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                        .padding(.top, 8)
                }
                ForEach(fights) { FightRow(fight: $0) }
                if fights.count == limit, fights.count < total {
                    Button("Older fights") { limit += Self.pageSize }.buttonStyle(PokeMiniButtonStyle()).padding(.vertical, 3)
                } else if !fights.isEmpty, fights.count < total {
                    Text("\(total - fights.count) older fight\(total - fights.count == 1 ? "" : "s") happened before the record was kept.")
                        .font(.poke(8)).foregroundStyle(PokeUI.dim).padding(.vertical, 3)
                }
            }
            .padding(5)
        }
    }

    private var story: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 4) {
                if game.network.legacy.isEmpty {
                    Text("Your story starts when you found your first gym.").font(.poke(9)).foregroundStyle(PokeUI.dim)
                }
                ForEach(Array(game.network.legacy.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(entry.date.formatted(.dateTime.day().month(.abbreviated).year())) · \((GymRegion(rawValue: entry.region)?.name ?? entry.region).uppercased())")
                            .font(.poke(7.5)).foregroundStyle(PokeUI.gold)
                        Text(entry.text).font(.poke(9)).foregroundStyle(PokeUI.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - The card

/// You in your room: your record, how famous you are, and where you stand.
private struct FighterCard: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    /// Your place among every League member of every region (nil while it's counted).
    let world: Int?
    let worldCount: Int

    var body: some View {
        let r = game.regionLeague(region)
        let career = game.career
        let tier = career.tier
        ZStack(alignment: .bottomTrailing) {
            if let gym = r.gym {
                LeagueRoomBackdrop(rank: r.rank, room: gym.room(for: r.rank), color: TypeArt.color(gym.type))
            }
            LinearGradient(colors: [PokeUI.ink.opacity(0.92), PokeUI.ink.opacity(0.6), PokeUI.ink.opacity(0.1)],
                           startPoint: .leading, endPoint: .trailing)
            TrainerSprite(id: game.trainerSpriteID, size: 96)
                .padding(.trailing, 4).padding(.bottom, 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(game.trainerName).font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("\(region.name) \(r.rank.title)").font(.poke(8.5)).foregroundStyle(PokeUI.dim).pokeTextShadow()
                    .lineLimit(1)
                Text("\(career.wins)–\(career.losses)").font(.poke(30).monospacedDigit()).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.top, 1)
                    .help("Every League fight you've had, in every region")
                facts(career)
                Spacer(minLength: 0)
                fame(career, tier: tier)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxHeight: .infinity)
        .clipped()
        .pokeStage()
    }

    private func facts(_ career: CareerRecord) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            fact(world.map { "World #\($0)" } ?? "World …", color: PokeUI.gold)
                .help(worldCount > 0 ? "Out of \(worldCount): every Gym Leader, Elite Four and Champion, and you" : "")
            if career.streak > 1 { fact("\(career.streak) wins in a row", color: PokeUI.green) }
            if career.upsets > 0 { fact("\(career.upsets) upset\(career.upsets == 1 ? "" : "s")", color: PokeUI.text) }
            if career.worldTitles > 0 {
                fact(career.worldTitles == 1 ? "World Champion" : "World Champion ×\(career.worldTitles)", color: PokeUI.gold)
            }
            if !career.belts.isEmpty {
                let names = GymRegion.allCases.filter { career.belts[$0.rawValue] != nil }.map(\.name)
                fact(names.count == 1 ? "\(names[0]) title" : "\(names.count) region titles", color: PokeUI.gold)
                    .help("Titles won: \(names.joined(separator: ", "))")
            }
        }
    }

    private func fact(_ text: String, color: Color) -> some View {
        Text(text).font(.poke(9).monospacedDigit()).foregroundStyle(color).pokeTextShadow().lineLimit(1)
    }

    /// "ROOKIE ▓▓▓░░ 24/40" and, past Sensation, what your rank still has to show.
    private func fame(_ career: CareerRecord, tier: FameTier) -> some View {
        let next = tier.next
        let blocked = next.flatMap { career.fame >= $0.fame ? $0.requirement : nil }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Text(tier.title.uppercased()).font(.poke(11)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                Spacer(minLength: 2)
                if let next {
                    Text(blocked.map { "\(next.title): \($0)" } ?? "\(career.fame)/\(next.fame) to \(next.title)")
                        .font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text("\(career.fame) fame").font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.text).pokeTextShadow()
                }
            }
            GameBar(fraction: next.map { min(1, Double(career.fame - tier.fame) / Double(max(1, $0.fame - tier.fame))) } ?? 1,
                    colors: [PokeUI.gold], height: 5)
        }
        .help("Fame comes from winning: harder foes are worth more, and losing costs some. From Star on, your rank has to back it up.")
    }
}

// MARK: - Rows

private struct FightRow: View {
    let fight: LeagueFight

    var body: some View {
        HStack(spacing: 5) {
            Text(fight.won ? "W" : "L").font(.poke(10)).foregroundStyle(.white)
                .frame(width: 16, height: 24)
                .background(RoundedRectangle(cornerRadius: 3).fill(fight.won ? PokeUI.green.opacity(0.75) : PokeUI.red.opacity(0.8)))
            TrainerSprite(id: fight.sprite, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(fight.foe).font(.poke(9.5)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.7)
                    if fight.kind != .regular, !(fight.kind == .rival && fight.foe.hasPrefix("Rival")) { tag(fight.kind.label.uppercased(), color: PokeUI.gold) }
                    if fight.isUpset { tag("UPSET", color: PokeUI.green) }
                }
                Text(fight.detail).font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 1) {
                Text(fight.pdl == 0 ? " " : "\(fight.pdl > 0 ? "+" : "−")\(abs(fight.pdl))")
                    .font(.poke(8.5).monospacedDigit()).foregroundStyle(fight.pdl < 0 ? PokeUI.red : PokeUI.green)
                Text(fight.date.formatted(.dateTime.day().month(.abbreviated)))
                    .font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panelAlt))
        .help("\(GymRegion(rawValue: fight.region)?.name ?? fight.region), as \(fight.rank.title) · \(fight.manual ? "you fought" : "your gym defended")\(fight.chance.map { " (\($0)% to win)" } ?? "")")
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text).font(.poke(7)).foregroundStyle(PokeUI.ink).fixedSize()
            .padding(.horizontal, 3).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 2).fill(color))
    }
}

/// The world's best three, then the seats around you.
private struct WorldList: View {
    let rows: [WorldRanking.Row]

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                    if i > 0, row.position > rows[i - 1].position + 1 {
                        Text("· · ·").font(.poke(8)).foregroundStyle(PokeUI.dim).frame(height: 12)
                    }
                    line(row)
                }
            }
            .padding(5)
        }
    }

    private func line(_ row: WorldRanking.Row) -> some View {
        HStack(spacing: 4) {
            Text("\(row.position)").font(.poke(8.5).monospacedDigit())
                .foregroundStyle(row.position == 1 ? PokeUI.gold : PokeUI.dim).frame(width: 22, alignment: .trailing)
            if row.isPlayer { PokeArrow(size: 6) } else { Color.clear.frame(width: 5) }
            TrainerSprite(id: row.sprite, size: 17)
            Text(row.name).font(.poke(9.5)).foregroundStyle(row.isPlayer ? PokeUI.gold : PokeUI.text)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text(row.title).font(.poke(8.5))
                .foregroundStyle(row.rank == .champion ? PokeUI.gold : (row.isRival ? RivalColors.tag : PokeUI.dim)).lineLimit(1)
        }
        .padding(.trailing, 3)
        .frame(height: 18)
        .background(row.isPlayer ? PokeUI.cell.opacity(0.7) : Color.clear)
    }
}

private struct RecordStats: View {
    @EnvironmentObject var game: GameStore

    var body: some View {
        let n = game.network
        let c = n.career
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                InfoLine(label: "Fame", index: 0) { Text(c.fame.formatted()).monospacedDigit() }
                InfoLine(label: "Best win", index: 1) {
                    if let best = c.bestWin {
                        Text(best.foe).minimumScaleFactor(0.7)
                        if let level = best.level { Text("Lv \(level)").foregroundStyle(PokeUI.dim).monospacedDigit() }
                    } else {
                        Text("—")
                    }
                }
                InfoLine(label: "You fought", index: 2) { Text("\(c.handWins)–\(c.handLosses)").monospacedDigit() }
                InfoLine(label: "Upsets", index: 3) { Text("\(c.upsets)").monospacedDigit() }
                InfoLine(label: "Best streak", index: 4) { Text("\(max(c.bestStreak, n.bestStreak)) wins").monospacedDigit() }
                InfoLine(label: "Best PDL", index: 5) { Text("\(n.bestPDL)").monospacedDigit() }
                InfoLine(label: "Gyms founded", index: 6) { Text("\(n.gymsFounded)").monospacedDigit() }
                InfoLine(label: "Promotions", index: 7) { Text("\(n.promotions)").monospacedDigit() }
                InfoLine(label: "Titles won", index: 8) {
                    Text("\(n.titlesWon)").monospacedDigit()
                    if n.titlesReclaimed > 0 { Text("(\(n.titlesReclaimed) won back)").foregroundStyle(PokeUI.dim) }
                }
                InfoLine(label: "World titles", index: 9) { Text("\(c.worldTitles)").monospacedDigit() }
                InfoLine(label: "Defenses", index: 10) { Text("\(c.defenses)").monospacedDigit() }
                InfoLine(label: "Best reign", index: 11) { Text("\(max(n.longestReignDays, currentReignDays())) days").monospacedDigit() }
                InfoLine(label: "Rivals", index: 12) {
                    Text(n.rivals.isEmpty ? "none yet" : n.rivals.map { "\($0.name) \($0.playerWins)–\($0.rivalWins)" }.joined(separator: "  "))
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.vertical, 5)
        }
    }

    private func currentReignDays() -> Int {
        guard let region = game.leagueCareer else { return 0 }
        let s = game.regionLeague(region)
        guard s.rank == .champion, let since = s.rankSince else { return 0 }
        return Int(Date().timeIntervalSince(since) / 86_400)
    }
}
