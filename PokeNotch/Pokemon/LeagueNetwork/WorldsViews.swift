//
//  WorldsViews.swift
//  PokeNotch
//
//  The Worlds page (League): until it starts, who would be in it and where you are;
//  while it's on, the bracket with your battle in the middle.
//

import SwiftUI

struct WorldsScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    /// Fixed for pictures of the screen.
    var fixedNow: Date?

    var body: some View {
        let now = fixedNow ?? Date()
        if let edition = game.worlds, !edition.isOver || edition.id == WorldsRules.editionID(now) {
            WorldsBracket(region: region, edition: edition, now: now)
        } else {
            WorldsWaiting(region: region, now: now)
        }
    }
}

// MARK: - Before it starts

private struct WorldsWaiting: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let now: Date
    @State private var rows: [WorldRanking.Row] = []

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            panel.frame(width: 190)
            field
        }
        .frame(maxHeight: .infinity)
        .task(id: game.regionLeague(region).pdl) {
            let network = game.network, name = game.trainerName, sprite = game.trainerSpriteID, region = region
            rows = await Task.detached(priority: .userInitiated) {
                WorldRanking.rows(network, career: region, playerName: name, playerSprite: sprite)
            }.value
        }
    }

    private var panel: some View {
        let start = WorldsRules.nextStart(after: now)
        let you = rows.first(where: \.isPlayer)
        let inside = WorldsRules.qualifies(you?.position)
        return VStack(alignment: .leading, spacing: 0) {
            Text("World Championship").font(.poke(11.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
            Text("Starts \(WorldsRules.wait(until: start, now: now)), on \(WorldsRules.day(start))")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 1)
            Spacer(minLength: 2)
            HStack(alignment: .bottom, spacing: 5) {
                TrainerSprite(id: game.trainerSpriteID, size: 52)
                VStack(alignment: .leading, spacing: 0) {
                    Text(you.map { "#\($0.position)" } ?? " ").font(.poke(26).monospacedDigit())
                        .foregroundStyle(inside ? PokeUI.green : PokeUI.text).pokeTextShadow()
                    Text("in the world ranking").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                }
            }
            Text(need(you, inside: inside)).font(.poke(9)).foregroundStyle(inside ? PokeUI.green : PokeUI.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            Spacer(minLength: 2)
            if let last = game.network.worlds.champions.first {
                HStack(spacing: 5) {
                    TrainerSprite(id: last.sprite, size: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Last champion").font(.poke(8)).foregroundStyle(PokeUI.dim)
                        Text("\(last.name), \(WorldsRules.name(last.id))").font(.poke(9)).foregroundStyle(PokeUI.gold)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private func need(_ you: WorldRanking.Row?, inside: Bool) -> String {
        guard you != nil, rows.count >= WorldsRules.size else { return " " }
        if inside { return "You're in if you're still in the top \(WorldsRules.size) that day." }
        return "Only the top \(WorldsRules.size) play. Pass \(rows[WorldsRules.size - 1].name) to get in."
    }

    private var field: some View {
        let entrants = WorldsRules.field(rows, rivals: game.network.rivals)
        return VStack(alignment: .leading, spacing: 0) {
            Text("IF IT STARTED TODAY").font(.poke(8.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                .padding(.leading, 3).frame(height: 14)
            HStack(alignment: .top, spacing: 8) {
                ForEach(0..<2, id: \.self) { column in
                    VStack(spacing: 0) {
                        ForEach(Array(entrants.enumerated().dropFirst(column * 8).prefix(8)), id: \.element.id) { i, e in
                            row(i + 1, e)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private func row(_ seed: Int, _ e: WorldsEntrant) -> some View {
        HStack(spacing: 4) {
            Text("\(seed)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim).frame(width: 14, alignment: .trailing)
            TrainerSprite(id: e.sprite, size: 17)
            Text(e.name).font(.poke(9.5)).foregroundStyle(e.isYou ? PokeUI.gold : PokeUI.text)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text(e.isRival ? "Wild card" : (GymRegion(rawValue: e.region)?.name ?? ""))
                .font(.poke(8)).foregroundStyle(e.isRival ? RivalColors.tag : (e.rank == .champion ? PokeUI.gold : PokeUI.dim))
                .fixedSize()
        }
        .frame(height: 17)
        .padding(.trailing, 3)
        .background(e.isYou ? PokeUI.cell.opacity(0.7) : Color.clear)
        .help(e.isRival ? "Your best rivals are invited: up to \(WorldsRules.wildCards) of them" : e.title)
    }
}

// MARK: - The bracket

private struct WorldsBracket: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let edition: WorldsEdition
    let now: Date

    var body: some View {
        HStack(spacing: 6) {
            BracketSide(edition: edition, right: false)
            WorldsCenter(region: region, edition: edition, now: now)
            BracketSide(edition: edition, right: true)
        }
        .frame(maxHeight: .infinity)
    }
}

/// Half of the bracket: eight names, then who went through, toward the middle.
private struct BracketSide: View {
    let edition: WorldsEdition
    let right: Bool

    private static let row: CGFloat = 20
    private static let height: CGFloat = row * 8
    private static let names: CGFloat = 92
    private static let gap: CGFloat = 8
    private static let cell: CGFloat = 24

    var body: some View {
        let sixteen = half(.sixteen), quarter = half(.quarter), semi = half(.semi)
        HStack(spacing: 0) {
            if right { column(semi, round: .semi); lines(from: 4); column(quarter, round: .quarter); lines(from: 8) }
            VStack(spacing: 0) {
                ForEach(Array(sixteen.enumerated()), id: \.offset) { i, e in
                    if let e { name(e, below: !i.isMultiple(of: 2)) }
                }
            }
            .frame(width: Self.names, height: Self.height)
            if !right { lines(from: 8); column(quarter, round: .quarter); lines(from: 4); column(semi, round: .semi) }
        }
        .frame(height: Self.height)
    }

    /// The players of a round on this side.
    private func half(_ round: WorldsRound) -> [WorldsEntrant?] {
        let all = edition.players(round)
        return Array(right ? all.suffix(all.count / 2) : all.prefix(all.count / 2))
    }

    /// They lost a battle that's already decided.
    private func isOut(_ e: WorldsEntrant) -> Bool {
        WorldsRound.allCases.contains { round in
            edition.matches(round).contains { ($0.a.id == e.id || $0.b.id == e.id) && $0.winner != nil && $0.winner != e.id }
        }
    }

    private func name(_ e: WorldsEntrant, below: Bool) -> some View {
        let out = isOut(e)
        return HStack(spacing: 3) {
            Text("\(edition.seedNumber(e.id))").font(.poke(7.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
                .frame(width: 11, alignment: .trailing)
            TrainerSprite(id: e.sprite, size: 16)
            Text(e.name).font(.poke(9)).foregroundStyle(e.isYou ? PokeUI.gold : (e.isRival ? RivalColors.tag : PokeUI.text))
                .lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength: 0)
        }
        .opacity(out ? 0.4 : 1)
        .padding(.horizontal, 3)
        .frame(width: Self.names, height: 18)
        .background(Rectangle().fill(e.isYou ? PokeUI.cell : PokeUI.panel))
        .overlay(Rectangle().strokeBorder(e.isYou ? PokeUI.gold.opacity(0.8) : PokeUI.keyline, lineWidth: 1))
        .frame(height: Self.row, alignment: below ? .top : .bottom)
        .help("\(e.name), \(e.title)")
    }

    /// Who went through to a round, each level with the two it came from.
    private func column(_ players: [WorldsEntrant?], round: WorldsRound) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.offset) { _, e in
                cell(e).frame(height: Self.height / CGFloat(players.count))
            }
        }
        .frame(width: Self.cell, height: Self.height)
    }

    private func cell(_ e: WorldsEntrant?) -> some View {
        ZStack {
            Rectangle().fill(e == nil ? PokeUI.ink.opacity(0.5) : (e?.isYou == true ? PokeUI.cell : PokeUI.panel))
            if let e { TrainerSprite(id: e.sprite, size: 22).opacity(isOut(e) ? 0.4 : 1) }
        }
        .frame(width: Self.cell, height: Self.cell)
        .overlay(Rectangle().strokeBorder(e?.isYou == true ? PokeUI.gold.opacity(0.8) : PokeUI.keyline, lineWidth: 1))
        .help(e.map { "\($0.name), \($0.title)" } ?? "To be decided")
    }

    /// From `count` trainers to half as many.
    private func lines(from count: Int) -> some View {
        Canvas { context, size in
            let step = Self.height / CGFloat(count)
            for i in 0..<(count / 2) {
                var p = Path()
                let top = (CGFloat(i * 2) + 0.5) * step, bottom = (CGFloat(i * 2) + 1.5) * step
                let near: CGFloat = right ? size.width : 0, far: CGFloat = right ? 0 : size.width, mid = size.width / 2
                p.move(to: CGPoint(x: near, y: top)); p.addLine(to: CGPoint(x: mid, y: top))
                p.addLine(to: CGPoint(x: mid, y: bottom)); p.addLine(to: CGPoint(x: near, y: bottom))
                p.move(to: CGPoint(x: mid, y: (top + bottom) / 2)); p.addLine(to: CGPoint(x: far, y: (top + bottom) / 2))
                context.stroke(p, with: .color(PokeUI.dim.opacity(0.6)), lineWidth: 1)
            }
        }
        .frame(width: Self.gap, height: Self.height)
        .accessibilityHidden(true)
    }
}

// MARK: - The middle

private struct WorldsCenter: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let edition: WorldsEdition
    let now: Date

    var body: some View {
        VStack(spacing: 2) {
            Text("World Championship").font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .fixedSize()
            Text(subtitle).font(.poke(8.5)).foregroundStyle(PokeUI.dim).fixedSize()
            Spacer(minLength: 0)
            content
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pokeWindow()
    }

    private var subtitle: String {
        let month = WorldsRules.name(edition.id)
        return edition.round.map { "\(month) · \($0.name)" } ?? month
    }

    @ViewBuilder
    private var content: some View {
        if let champion = edition.champion {
            champ(champion)
        } else if let match = edition.yourMatch, let foe = match.foe {
            versus(match, foe)
        } else {
            status
        }
    }

    private func champ(_ e: WorldsEntrant) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .bottom, spacing: 6) {
                TrainerSprite(id: e.sprite, size: 62)
                PixelArtView(art: GymArt.trophy, tint: 0xF5CB5C, scale: 1.5)
            }
            Text(e.isYou ? "You're the World Champion!" : "\(e.name) is the World Champion")
                .font(.poke(10)).foregroundStyle(PokeUI.gold).pokeTextShadow().lineLimit(1).minimumScaleFactor(0.7)
            Text(e.isYou ? "The trophy is in your gym." : yourEnd).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
    }

    private func versus(_ match: WorldsMatch, _ foe: WorldsEntrant) -> some View {
        let open = now >= WorldsRules.opens(edition.id, match.round)
        let last = WorldsRules.closes(edition.id, match.round).addingTimeInterval(-1)
        let block = game.leagueBattleBlockReason(region)
        let team = game.worldsFoe(match)
        return VStack(spacing: 3) {
            HStack(alignment: .bottom, spacing: 4) {
                TrainerSprite(id: game.trainerSpriteID, size: 46, flipped: true)
                Text("VS").font(.poke(12)).foregroundStyle(PokeUI.red).pokeTextShadow().padding(.bottom, 14)
                TrainerSprite(id: foe.sprite, size: 46)
            }
            Text(foe.name).font(.poke(10.5)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
            HStack(spacing: 3) {
                Text(foe.title).font(.poke(8.5)).foregroundStyle(foe.isRival ? RivalColors.tag : PokeUI.dim).lineLimit(1)
                if let team {
                    ForEach(0..<team.team.count, id: \.self) { _ in PokeballView(size: 8) }
                    Text("Lv\(team.level)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.text)
                }
            }
            if open {
                Button("Battle") { Task { await game.startWorldsBattle() } }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(block != nil || game.isBusy)
                    .help(block ?? "No gym bonus here: it's neutral ground")
                    .padding(.top, 2)
                Text("Open until \(WorldsRules.day(last)). Then your team fights on its own.")
                    .font(.poke(8)).foregroundStyle(PokeUI.dim).multilineTextAlignment(.center)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("You battle \(WorldsRules.wait(until: WorldsRules.opens(edition.id, match.round), now: now)).")
                    .font(.poke(9)).foregroundStyle(PokeUI.gold).padding(.top, 2)
            }
        }
    }

    /// Waiting for a result, out, or never in.
    private var status: some View {
        VStack(spacing: 4) {
            if edition.youAreIn {
                TrainerSprite(id: game.trainerSpriteID, size: 56)
                Text("You're still in!").font(.poke(10.5)).foregroundStyle(PokeUI.green).pokeTextShadow()
            } else {
                PixelArtView(art: GymArt.trophy, tint: 0xF5CB5C, scale: 1.5)
            }
            Text(edition.youAreIn ? "Waiting for the others to finish." : yourEnd)
                .font(.poke(9)).foregroundStyle(PokeUI.text)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let round = edition.round {
                let opens = WorldsRules.opens(edition.id, round)
                Text(now < opens ? "\(round.name) \(WorldsRules.wait(until: opens, now: now))"
                     : "Results come in \(WorldsRules.wait(until: WorldsRules.results(edition.id, round), now: now))")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            }
        }
    }

    /// How it went for you.
    private var yourEnd: String {
        if let loss = edition.yourLoss, let foe = loss.foe { return "\(foe.name) beat you in the \(loss.round.match)." }
        return "Only the top \(WorldsRules.size) of the world ranking play. Climb for the next one!"
    }
}
