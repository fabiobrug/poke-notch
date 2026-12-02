//
//  GameStore+Friends.swift
//  PokeNotch
//
//  Battling your friends' teams: your code, the friends whose codes you pasted, and
//  the battles. A friend's team fights on your Mac exactly as they sent it. These
//  battles are friendly: they never touch your PDL, prize money, record or fame.
//

import AppKit
import Combine
import Foundation

extension GameStore {
    var friends: [LeagueFriend] { network.friends.list }

    func friend(_ id: String) -> LeagueFriend? { friends.first { $0.id == id } }

    private func updateFriends(_ change: (inout FriendsState) -> Void) {
        extras.update { change(&$0.leagueNetwork.friends) }
        objectWillChange.send()
    }

    func setEvenLevels(_ on: Bool) { updateFriends { $0.evenLevels = on } }

    // MARK: Your code

    /// Your gym and team as they are now (nil without a gym or a team).
    func friendPass(now: Date = Date()) async -> FriendPass? {
        guard let region = leagueCareer, let gym = regionLeague(region).gym else { return nil }
        if network.friends.myID.isEmpty { updateFriends { $0.myID = FriendRules.newID() } }
        var team: [FriendMon] = []
        for mon in teamMembers() {
            let mega = await battleMegaTransform(for: mon, level: mon.level) == nil ? nil : megaForm(for: mon)?.formName
            team.append(FriendMon(id: mon.pokemonID, level: mon.level, moves: await battleMoves(for: mon).map(\.id),
                                  nickname: mon.nickname ?? "", shiny: mon.isShiny, prestige: mon.prestige, mega: mega ?? ""))
        }
        let r = regionLeague(region)
        return FriendPass(id: network.friends.myID, name: trainerName, look: trainerSpriteID, gym: gym, region: region,
                          rank: r.rank, stars: r.build.stars, wins: career.wins, losses: career.losses, team: team,
                          made: Int(now.timeIntervalSince1970)).checked
    }

    /// Copies the message with your code in it. Returns what to tell you.
    func copyFriendCode() async -> String {
        guard let pass = await friendPass(), let code = FriendCode.encode(pass) else {
            return teamMembers().isEmpty ? "Put someone in your party first." : "Your code couldn't be made."
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(FriendRules.message(code: code, gym: pass.gym), forType: .string)
        return "Copied. Send it to your friend, and copy it again when your team changes."
    }

    // MARK: Adding a friend

    /// Reads a friend's code out of what you copied. Returns what to tell you.
    func addFriend(from text: String, now: Date = Date()) -> String {
        guard let region = leagueCareer else { return "Found your gym first." }
        let pass: FriendPass
        switch FriendCode.decode(text) {
        case .failure(let problem): return problem.text
        case .success(let found): pass = found
        }
        if pass.id == network.friends.myID { return "That's your own code. Send it to a friend!" }
        if let i = friends.firstIndex(where: { $0.id == pass.id }) {
            let known = friends[i].pass
            if pass.made < known.made { return "That code is older than the one you have from \(pass.name)." }
            updateFriends { $0.list[i].pass = pass }
            return known.sameTeam(as: pass) ? "\(pass.name)'s team hasn't changed."
                : "\(pass.name)'s team was updated. The score between you stays."
        }
        guard friends.count < FriendRules.maxFriends else {
            return "You have \(FriendRules.maxFriends) friends here already. Remove someone first."
        }
        updateFriends { $0.list.insert(LeagueFriend(pass: pass, addedAt: now), at: 0) }
        Task { _ = await TrainerArt.ensure(pass.look) }
        addNews(region, "\(pass.name) of \(pass.gym) came to battle you.", personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: "\(pass.name) came to battle!", sprite: pass.look, tone: .info))
        return "\(pass.name) is here with \(pass.team.count) Pokémon. Good luck!"
    }

    func pasteFriendCode() -> String {
        addFriend(from: NSPasteboard.general.string(forType: .string) ?? "")
    }

    func removeFriend(_ id: String) {
        updateFriends { $0.list.removeAll { $0.id == id } }
    }

    // MARK: Battles

    func startFriendBattle(_ id: String) async {
        guard let region = leagueCareer, leagueBattleBlockReason(region) == nil, let friend = friend(id) else { return }
        isBusy = true
        defer { isBusy = false }
        let pass = friend.pass
        let even = network.friends.evenLevels ? FriendRules.evenLevel : nil

        var players: [Combatant] = []
        for mon in teamMembers() { players.append(await combatant(for: mon, atLevel: even)) }
        var opponents: [Combatant] = []
        for (i, m) in pass.team.enumerated() { opponents.append(await combatant(for: m, slot: i, atLevel: even)) }
        guard battle == nil, !players.isEmpty, !opponents.isEmpty, self.friend(id) != nil else { return }

        let level = even ?? pass.level
        let room = LeagueRoomBackdrop.art(rank: pass.rank, room: pass.room)
        let arena = Gym(region: region, leader: pass.name, type: pass.type, badge: "", aceLevel: 0,
                        roster: pass.team.map(\.id), title: "Friend", fixedLevel: level, isTower: true, scenery: room)
        var intro = ["\(pass.name) of \(pass.gym) wants to battle!"]
        if !pass.intro.isEmpty { intro.append("\(pass.speaker): \(pass.intro)") }
        if let gym = regionLeague(region).gym { intro.append("\(leagueSpeaker(gym)): \(gym.intro)") }
        intro.append(even.map { "It's an even match: everyone battles at level \($0)." } ?? "It's a friendly battle: both teams fight exactly as they are.")
        let session = BattleSession(gym: arena, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000), opponentVariety: 0.1, intro: intro)
        let fighters = players.map(\.id)
        session.onFinish = { [weak self] won in
            self?.finishFriendBattle(id, won: won, fighters: fighters) ?? GymBattleOutcome(pages: [], badgePage: nil)
        }
        battle = session
        session.start()
    }

    /// One of yours, at its own level or at everyone's.
    private func combatant(for mon: OwnedPokemon, atLevel level: Int?) async -> Combatant {
        guard let level else { return await combatant(for: mon) }
        let base = await baseStats(pokemonID: mon.pokemonID)
        let moves = await moveset(pokemonID: mon.pokemonID, level: max(level, mon.level), types: mon.types, chosen: chosenMoves(for: mon))
        return Combatant(id: mon.uuid.uuidString, name: mon.displayName, types: mon.types, level: level,
                         stats: BattleStats.compute(base: base, level: level), spritePath: mon.spriteLocalPath,
                         moves: moves, mega: await battleMegaTransform(for: mon, level: level))
    }

    /// One of theirs. Only moves it can really know are used.
    private func combatant(for m: FriendMon, slot: Int, atLevel even: Int?) async -> Combatant {
        let resolved = try? await repository.resolve(idOrName: String(m.id), shiny: m.shiny)
        let level = even ?? m.level
        let types = resolved?.types ?? LeaguePool.types(of: m.id) ?? ["normal"]
        let name = resolved?.name ?? "#\(m.id)"
        let prestige = even == nil ? m.prestige : 0
        let base = await baseStats(pokemonID: m.id)
        let moves = await moveset(pokemonID: m.id, level: max(level, m.level), types: types, chosen: m.moves)
        var mega: MegaTransform?
        if !m.mega.isEmpty, let species = resolved?.speciesID, !RegionalForms.isAlternateForm(pokemonID: m.id),
           let form = await loadMegaForms(speciesID: species, name: name).first(where: { $0.formName == m.mega }) {
            mega = MegaTransform(name: form.displayName, types: form.types,
                                 stats: BattleStats.compute(base: form.stats, level: level, prestige: prestige),
                                 spritePath: megaSpritePath(form, shiny: m.shiny))
        }
        return Combatant(id: "friend-\(slot)", name: m.nickname.isEmpty ? name : m.nickname, types: types, level: level,
                         stats: BattleStats.compute(base: base, level: level, prestige: prestige),
                         spritePath: resolved?.spriteLocalPath, moves: moves, mega: mega)
    }

    /// Books the score between you two and returns the closing dialog pages.
    func finishFriendBattle(_ id: String, won: Bool, fighters: [String], now: Date = Date()) -> GymBattleOutcome {
        guard let i = friends.firstIndex(where: { $0.id == id }) else { return GymBattleOutcome(pages: [], badgePage: nil) }
        updateFriends { s in
            if won { s.list[i].wins += 1 } else { s.list[i].losses += 1 }
            s.list[i].lastFought = now
        }
        let friend = friends[i], pass = friend.pass
        var pages = [won ? "You defeated \(pass.name)!" : "You're out of usable Pokémon!"]
        let line = won ? pass.onLose : pass.onWin
        if !line.isEmpty { pages.append("\(pass.speaker): \(line)") }
        let today = DayKey.string(for: now)
        if won, network.friends.paidDay != today {
            updateFriends { $0.paidDay = today }
            let ids = Set(fighters)
            let exp = pass.level * FriendRules.expPerLevel
            for mon in allOwned() where ids.contains(mon.uuid.uuidString) {
                xp.grant(xp: exp, to: mon)
                addAffection(BondRules.battleWinGain, to: mon)
            }
            extras.update { $0.candy += FriendRules.candy }
            pages.append("Your first win over a friend today! Your team gained \(exp) Exp. Points each and you got \(FriendRules.candy) candy.")
        }
        pages.append("\(friend.score).")
        objectWillChange.send()
        Task { await checkEvolution() }
        return GymBattleOutcome(pages: pages, badgePage: nil)
    }
}
