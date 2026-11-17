//
//  GymsView.swift
//  PokeNotch
//
//  Gyms tab, styled after Sword/Shield's VS screens: the selected gym is a split
//  arena — your best three versus the leader's team — under a slanted "GYM LEADER"
//  banner, with ‹ › to step through gyms. Regions are game-style tabs and the
//  region's eight badges sit in a badge case below. Defaults to your next gym.
//

import SwiftUI

struct GymsView: View {
    @EnvironmentObject var game: GameStore
    @State private var selectedID: String?
    @State private var rosterSprites: [Int: String] = [:]

    /// Every stop in order: each region's eight gyms, then its League.
    private static let sequence: [String] = GymRegion.allCases.flatMap { region in
        GymCatalog.gyms(in: region).map(\.id) + [LeagueCatalog.league(for: region)?.id].compactMap { $0 }
    }

    /// Where you are in the journey: an unfinished League run, else the next gym,
    /// else the first League not yet conquered.
    private var nextID: String {
        if let run = game.leagueRun, let league = LeagueCatalog.all.first(where: { $0.region.rawValue == run.region }) {
            return league.id
        }
        if let gym = GymCatalog.all.first(where: { !game.badges.contains($0.id) }) {
            if let league = LeagueCatalog.all.first(where: { game.leagueUnlocked($0.region) && !game.isChampion($0.region)
                                                                && $0.region.levelOffset < gym.region.levelOffset }) {
                return league.id
            }
            return gym.id
        }
        return LeagueCatalog.all.first { !game.isChampion($0.region) }?.id ?? GymCatalog.all.last!.id
    }

    var body: some View {
        let id = selectedID ?? nextID
        let league = LeagueCatalog.league(id: id)
        let gym = GymCatalog.gym(id: id)
        let region = league?.region ?? gym?.region ?? .kanto
        ScrollView {
            VStack(spacing: 7) {
                RegionTabs(selected: region) { region in
                    let gyms = GymCatalog.gyms(in: region)
                    let target = gyms.first { !game.badges.contains($0.id) }?.id
                        ?? (game.isChampion(region) ? gyms.first?.id : LeagueCatalog.league(for: region)?.id)
                    select(target)
                }
                if let league {
                    LeagueStage(league: league, rosterSprites: rosterSprites,
                                onPrevious: { step(id, by: -1) }, onNext: { step(id, by: 1) })
                } else if let gym {
                    VersusStage(gym: gym, rosterSprites: rosterSprites,
                                onPrevious: { step(id, by: -1) }, onNext: { step(id, by: 1) })
                }
                BadgeCase(region: region, selectedID: id, nextID: nextID) { select($0) }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .task(id: id + "-\(game.leagueRun?.stage ?? -1)") {
            if let league {
                let stage = game.leagueRun(for: league.region)?.stage ?? 0
                await loadRoster(league.members[min(stage, league.finalStage)].roster)
            } else if let gym {
                await loadRoster(gym.roster)
            }
        }
    }

    private func select(_ id: String?) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { selectedID = id }
    }

    private func step(_ id: String, by delta: Int) {
        guard let index = Self.sequence.firstIndex(of: id) else { return }
        select(Self.sequence[(index + delta + Self.sequence.count) % Self.sequence.count])
    }

    private func loadRoster(_ ids: [Int]) async {
        for id in ids where rosterSprites[id] == nil {
            if let resolved = try? await game.repository.resolve(idOrName: String(id), shiny: false),
               let path = resolved.spriteLocalPath {
                rosterSprites[id] = path
            }
        }
    }
}

// MARK: - Region tabs

private struct RegionTabs: View {
    @EnvironmentObject var game: GameStore
    let selected: GymRegion
    let onSelect: (GymRegion) -> Void

    var body: some View {
        HStack(spacing: 3) {
            ForEach(GymRegion.allCases, id: \.self) { region in
                let gyms = GymCatalog.gyms(in: region)
                let earned = gyms.filter { game.badges.contains($0.id) }.count
                let isSelected = region == selected
                Button { onSelect(region) } label: {
                    HStack(spacing: 3) {
                        Text(region.name).font(.system(size: 9, weight: .heavy))
                        Text("\(earned)").font(.system(size: 8, weight: .bold).monospacedDigit())
                            .foregroundStyle(isSelected ? Color.black.opacity(0.5)
                                             : (earned == gyms.count ? Color(hex: 0xFACC15) : Color.white.opacity(0.4)))
                    }
                    .foregroundStyle(isSelected ? Color(hex: 0x111111) : .white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .frame(height: 18)
                    .background(SlantedShape(slant: 0.5).fill(isSelected ? Color(hex: 0xF4F4F5) : Color.white.opacity(0.07)))
                    .overlay(alignment: .bottom) {
                        if isSelected {
                            SlantedShape(slant: 0.5).fill(PokeGameColors.fight).frame(height: 3)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(region.name): \(earned)/\(gyms.count) badges")
            }
        }
    }
}

// MARK: - VS stage

private struct VersusStage: View {
    @EnvironmentObject var game: GameStore
    let gym: Gym
    let rosterSprites: [Int: String]
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        let color = TypePalette.color(gym.type)
        let lineup = game.gymLineup(for: gym)
        let earned = game.badges.contains(gym.id)
        let blocked = game.gymBlockReason(gym)
        let matchup = matchupLabel(lineup)

        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack {
                    background(color: color, width: w, height: h)

                    // Your three (left, facing right).
                    HStack(alignment: .bottom, spacing: -8) {
                        ForEach(lineup, id: \.uuid) { mon in
                            PokemonStage(path: mon.spriteLocalPath, types: mon.types, size: 40, flipped: true, glow: false)
                        }
                        if lineup.isEmpty {
                            Text("Add Pokémon to your team").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }
                    .position(x: w * 0.22, y: h * 0.66)

                    // Leader's team (right, facing left).
                    HStack(alignment: .bottom, spacing: -8) {
                        ForEach(gym.roster, id: \.self) { id in
                            PokemonStage(path: rosterSprites[id], types: [gym.type], size: 40, glow: false)
                        }
                    }
                    .position(x: w * 0.78, y: h * 0.66)

                    // VS in the middle.
                    Text("VS")
                        .font(.system(size: 24, weight: .black).italic())
                        .foregroundStyle(.white)
                        .shadow(color: color.opacity(0.9), radius: 6)
                        .shadow(color: .black, radius: 1, y: 1)
                        .position(x: w * 0.5, y: h * 0.62)

                    // Leader banner (top right) and your matchup (top left).
                    leaderBanner(color: color, earned: earned)
                        .position(x: w - 104, y: 20)
                    matchupTag(matchup)
                        .position(x: 60, y: 16)

                    // ‹ › step through gyms.
                    arrow("chevron.left", action: onPrevious).position(x: 12, y: h * 0.6)
                    arrow("chevron.right", action: onNext).position(x: w - 12, y: h * 0.6)
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .frame(height: 94)

            // Action bar.
            HStack(spacing: 8) {
                EnergyPips(energy: game.battleEnergy)
                if let next = game.charactersToNextEnergy() {
                    Text("+1 in \(next.formatted()) chars or a commit")
                        .font(.system(size: 8)).foregroundStyle(.tertiary)
                }
                Spacer()
                Text(earned ? "Rematch · +\(gym.rematchCandy) candy · +\(gym.rematchXP) XP"
                            : "Win the \(gym.badgeName): +\(Int(gym.perk.amount * 100))% \(gym.perk.label)")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .lineLimit(1)
                Button {
                    Task { await game.startGymBattle(gym) }
                } label: {
                    Label(earned ? "Rematch" : "Challenge", systemImage: "bolt.fill")
                }
                .buttonStyle(.game(color, compact: true))
                .disabled(blocked != nil || game.isBusy)
                .help(blocked ?? "Costs 1 energy")
            }
            .padding(.top, 6)
        }
    }

    /// Diagonal split: your side dark, the gym's side in its type color, with the
    /// type emblem as a big watermark.
    private func background(color: Color, width w: CGFloat, height h: CGFloat) -> some View {
        ZStack {
            Color(hex: 0x0B0B0F)
            Path { p in
                p.move(to: CGPoint(x: w * 0.58, y: 0))
                p.addLine(to: CGPoint(x: w, y: 0))
                p.addLine(to: CGPoint(x: w, y: h))
                p.addLine(to: CGPoint(x: w * 0.42, y: h))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [color.opacity(0.32), color.opacity(0.12)], startPoint: .topTrailing, endPoint: .bottomLeading))
            // Bright seam along the split.
            Path { p in
                p.move(to: CGPoint(x: w * 0.58, y: 0))
                p.addLine(to: CGPoint(x: w * 0.42, y: h))
            }
            .stroke(Color.white.opacity(0.35), lineWidth: 1.5)
            Image(systemName: TypePalette.icon(gym.type))
                .font(.system(size: 90, weight: .black))
                .foregroundStyle(color.opacity(0.1))
                .position(x: w * 0.82, y: h * 0.5)
        }
        .allowsHitTesting(false)
    }

    private func leaderBanner(color: Color, earned: Bool) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("GYM LEADER").font(.system(size: 7, weight: .black)).tracking(0.8).opacity(0.7)
                Text(gym.leader).font(.system(size: 14, weight: .black).italic()).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 1) {
                TypeChip(type: gym.type)
                Text("Lv \(gym.level)").font(.system(size: 9, weight: .heavy).monospacedDigit())
            }
            BadgeIcon(gym: gym, earned: earned, size: 24)
        }
        .foregroundStyle(Color(hex: 0x111111))
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 3)
        .frame(width: 196)
        .background(SlantedShape(slant: 0.35).fill(Color(hex: 0xF4F4F5)))
        .overlay(alignment: .bottom) { SlantedShape(slant: 0.35).fill(color).frame(height: 3) }
        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }

    private func matchupTag(_ matchup: (text: String, color: Color)) -> some View {
        Text(matchup.text)
            .font(.system(size: 8, weight: .black))
            .tracking(0.6)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(SlantedShape(slant: 0.5).fill(matchup.color.opacity(0.85)))
            .foregroundStyle(.white)
    }

    private func arrow(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 18, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Rough read of your lineup vs this gym (level gap + type matchup).
    private func matchupLabel(_ lineup: [OwnedPokemon]) -> (text: String, color: Color) {
        guard !lineup.isEmpty else { return ("NO TEAM", .gray) }
        let avgLevel = Double(lineup.reduce(0) { $0 + $1.level }) / Double(lineup.count)
        let typeEdge = lineup.reduce(0.0) {
            $0 + TypeChart.bestMove(attackerTypes: $1.types, defender: [gym.type]).multiplier
        } / Double(lineup.count)
        let score = (avgLevel / Double(gym.level)) * (0.7 + 0.3 * typeEdge)
        if score >= 1.15 { return ("FAVORED", Color(hex: 0x16A34A)) }
        if score >= 0.85 { return ("EVEN FIGHT", Color(hex: 0xCA8A04)) }
        return ("TOUGH", Color(hex: 0xDC2626))
    }
}

private struct EnergyPips: View {
    let energy: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<BattleEnergy.cap, id: \.self) { i in
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(i < energy ? Color(hex: 0xCA8A04) : Color.white.opacity(0.12))
            }
        }
        .help("Battle energy: 1 per \(BattleEnergy.charactersPerEnergy.formatted()) characters or per commit (max \(BattleEnergy.cap))")
    }
}

// MARK: - Badge case

/// The region's eight real badges plus the League trophy: earned ones shine, the
/// selected one gets the › cursor and a white ring, the next stop is marked.
private struct BadgeCase: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let selectedID: String
    let nextID: String
    let onSelect: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(GymCatalog.gyms(in: region)) { gym in
                let earned = game.badges.contains(gym.id)
                slot(id: gym.id, label: gym.badge, sub: gym.leader, earned: earned,
                     help: "\(gym.leader) · \(gym.badgeName) · \(gym.type.capitalized) · Lv \(gym.level)") {
                    BadgeIcon(gym: gym, earned: earned, size: 28)
                }
            }
            if let league = LeagueCatalog.league(for: region) {
                Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: 40)
                let champion = game.isChampion(region)
                slot(id: league.id, label: league.region == .galar ? "Cup" : "League",
                     sub: champion ? "Champion" : league.champion.name, earned: champion,
                     help: game.leagueUnlocked(region) ? "\(league.name) — Elite Four and Champion \(league.champion.name)"
                                                       : "Earn all 8 \(region.name) badges to enter the League") {
                    ZStack(alignment: .bottomTrailing) {
                        TrophyEmblem(size: 26, earned: champion)
                        if !game.leagueUnlocked(region) {
                            Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
    }

    private func slot<Icon: View>(id: String, label: String, sub: String, earned: Bool, help: String,
                                  @ViewBuilder icon: () -> Icon) -> some View {
        let isSelected = id == selectedID
        return Button { onSelect(id) } label: {
            VStack(spacing: 2) {
                ZStack {
                    if isSelected {
                        Circle().fill(Color.white.opacity(0.1)).frame(width: 36, height: 36)
                        Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5).frame(width: 36, height: 36)
                    }
                    icon()
                }
                .frame(height: 36)
                .overlay(alignment: .leading) {
                    if isSelected { PokeCursor(size: 8).offset(x: -6) }
                }
                Text(label)
                    .font(.system(size: 7.5, weight: .heavy))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(isSelected ? .white : (earned ? Color.white.opacity(0.75) : Color.white.opacity(0.35)))
                if id == nextID && !earned {
                    Text("NEXT").font(.system(size: 6, weight: .black)).tracking(0.5)
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(SlantedShape(slant: 0.5).fill(PokeGameColors.fight))
                        .foregroundStyle(.white)
                } else {
                    Text(sub).font(.system(size: 6.5, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(Color.white.opacity(0.35))
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - League stage

/// The League in VS style: your whole party (with HP carried between battles) vs
/// the current Elite Four member or Champion, and the run's progress.
private struct LeagueStage: View {
    @EnvironmentObject var game: GameStore
    let league: League
    let rosterSprites: [Int: String]
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        let region = league.region
        let run = game.leagueRun(for: region)
        let stage = min(run?.stage ?? 0, league.finalStage)
        let opponent = league.opponent(at: stage)
        let color = TypePalette.color(opponent.type)
        let unlocked = game.leagueUnlocked(region)
        let party = game.leagueParty()
        let blocked = game.leagueBlockReason(region)

        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack {
                    LeagueBackground(color: color, width: w, height: h)

                    // Your party with carried HP.
                    HStack(alignment: .bottom, spacing: -4) {
                        ForEach(party, id: \.uuid) { mon in
                            let hp = game.carriedHP(mon, region: region)
                            VStack(spacing: 1) {
                                SpriteImage(path: mon.spriteLocalPath, size: 30, trimmed: true)
                                    .scaleEffect(x: -1, y: 1)
                                    .opacity(hp <= 0 ? 0.25 : 1)
                                    .saturation(hp <= 0 ? 0 : 1)
                                HPBar(fraction: hp, height: 3).frame(width: 24)
                            }
                        }
                    }
                    .position(x: w * 0.24, y: h * 0.68)

                    // The opponent's team.
                    HStack(alignment: .bottom, spacing: -8) {
                        ForEach(opponent.roster, id: \.self) { id in
                            SpriteImage(path: rosterSprites[id], size: 30, trimmed: true)
                        }
                    }
                    .position(x: w * 0.77, y: h * 0.7)

                    Text("VS")
                        .font(.system(size: 22, weight: .black).italic())
                        .foregroundStyle(.white)
                        .shadow(color: color.opacity(0.9), radius: 6)
                        .position(x: w * 0.5, y: h * 0.62)

                    banner(opponent: opponent, stage: stage)
                        .position(x: w - 104, y: 20)
                    progress(stage: stage, running: run != nil)
                        .position(x: 74, y: 16)

                    if !unlocked {
                        ZStack {
                            Color.black.opacity(0.55)
                            Label(blocked ?? "Locked", systemImage: "lock.fill")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .allowsHitTesting(false)
                    }

                    arrowButton("chevron.left", action: onPrevious).position(x: 12, y: h * 0.6)
                    arrowButton("chevron.right", action: onNext).position(x: w - 12, y: h * 0.6)
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(hex: 0xF59E0B).opacity(0.35), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .frame(height: 94)

            HStack(spacing: 8) {
                if game.isChampion(region) {
                    GameChip(text: "\(region.name) Champion", icon: "crown.fill", color: Color(hex: 0xF59E0B), filled: true)
                }
                Text(run != nil ? "Your Pokémon won't be healed between battles."
                                : "\(league.name) · \(league.members.count) battles in a row, no healing · \(LeagueRules.entryCost) energy")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if run != nil {
                    Button("Retreat") { game.retreatLeague() }
                        .buttonStyle(.gameSecondary(compact: true))
                        .help("Give up this run (the energy is not refunded)")
                }
                Button {
                    Task { await game.startLeagueBattle(region) }
                } label: {
                    Label(run != nil ? "Continue" : "Enter League", systemImage: "trophy.fill")
                }
                .buttonStyle(.game(Color(hex: 0xD97706), compact: true))
                .disabled(blocked != nil || game.isBusy)
                .help(blocked ?? (run != nil ? "Battle \(opponent.title) \(opponent.leader)" : "Costs \(LeagueRules.entryCost) energy"))
            }
            .padding(.top, 6)
        }
    }

    private func banner(opponent: Gym, stage: Int) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(opponent.title.uppercased()).font(.system(size: 7, weight: .black)).tracking(0.8).opacity(0.7)
                Text(opponent.leader).font(.system(size: 14, weight: .black).italic()).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 1) {
                TypeChip(type: opponent.type)
                Text("Lv \(opponent.level)").font(.system(size: 9, weight: .heavy).monospacedDigit())
            }
            if stage == league.finalStage { TrophyEmblem(size: 20) }
        }
        .foregroundStyle(Color(hex: 0x111111))
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 3)
        .frame(width: 196)
        .background(SlantedShape(slant: 0.35).fill(Color(hex: 0xF4F4F5)))
        .overlay(alignment: .bottom) { SlantedShape(slant: 0.35).fill(Color(hex: 0xF59E0B)).frame(height: 3) }
        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
    }

    /// One pip per member; the Champion is a crown.
    private func progress(stage: Int, running: Bool) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<league.members.count, id: \.self) { i in
                let done = running && i < stage
                let current = running && i == stage
                Group {
                    if i == league.finalStage {
                        Image(systemName: "crown.fill").font(.system(size: 9, weight: .bold))
                    } else {
                        Circle().frame(width: 7, height: 7)
                    }
                }
                .foregroundStyle(done ? Color(hex: 0xF59E0B) : (current ? .white : Color.white.opacity(0.25)))
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(SlantedShape(slant: 0.5).fill(Color.black.opacity(0.55)))
    }

    private func arrowButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 18, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Gold-tinged League arena: your side dark, the opponent's side in their type color.
private struct LeagueBackground: View {
    let color: Color
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let w = width, h = height
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A1408), Color(hex: 0x0B0B0F)], startPoint: .top, endPoint: .bottom)
            Path { p in
                p.move(to: CGPoint(x: w * 0.58, y: 0))
                p.addLine(to: CGPoint(x: w, y: 0))
                p.addLine(to: CGPoint(x: w, y: h))
                p.addLine(to: CGPoint(x: w * 0.42, y: h))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [color.opacity(0.3), color.opacity(0.1)], startPoint: .topTrailing, endPoint: .bottomLeading))
            Path { p in
                p.move(to: CGPoint(x: w * 0.58, y: 0))
                p.addLine(to: CGPoint(x: w * 0.42, y: h))
            }
            .stroke(Color(hex: 0xF59E0B).opacity(0.6), lineWidth: 1.5)
            Image(systemName: "trophy.fill")
                .font(.system(size: 80, weight: .black))
                .foregroundStyle(Color(hex: 0xF59E0B).opacity(0.07))
                .position(x: w * 0.82, y: h * 0.5)
        }
        .allowsHitTesting(false)
    }
}
