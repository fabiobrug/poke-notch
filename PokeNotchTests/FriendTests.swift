//
//  FriendTests.swift
//  PokeNotchTests
//
//  Battling friends by code: what travels inside it, what a hand-made code can't
//  get away with, the list of friends and what a friendly battle changes.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private nonisolated func pass(id: String = "ABCDE23456", name: String = "Ana", team: [FriendMon]? = nil, made: Int = 0) -> FriendPass {
    var gym = PlayerGym(name: "Ana's Ice Gym", type: "ice", badgeName: "Frost Badge", badgeArt: 4, look: 6, foundedAt: now, replacedLeaderID: "")
    gym.title = "the Ice Queen"
    gym.introLine = "Está frio aqui dentro, né?"
    let mons = team ?? [FriendMon(id: 448, level: 62, moves: ["close-combat", "flash-cannon"], nickname: "Aço", shiny: true, prestige: 2, mega: "lucario-mega"),
                        FriendMon(id: 10_100, level: 48)]
    return FriendPass(id: id, name: name, look: "dawn", gym: gym, region: .sinnoh, rank: .gymLeader, stars: 3, wins: 41, losses: 7, team: mons, made: made)
}

struct FriendCodeTests {
    @Test func everythingSurvivesTheTrip() throws {
        let sent = try #require(pass().checked)
        let code = try #require(FriendCode.encode(sent))
        #expect(code.hasPrefix("POKENOTCH1-") && code.count < 700)
        #expect(code.dropFirst(11).allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) })
        #expect(FriendCode.decode(code) == .success(sent))
        // Inside a whole chat message, with whatever else is around it.
        let message = "[12:01] Ana: \(FriendRules.message(code: code, gym: sent.gym))\n[12:02] Ana: e aí?"
        #expect(FriendCode.decode(message) == .success(sent))
        print("CODE \(code.count) letters")
    }

    @Test func brokenCodesSayWhatHappened() throws {
        let sent = try #require(pass().checked)
        let code = try #require(FriendCode.encode(sent))
        #expect(FriendCode.decode("") == .failure(.notFound))
        #expect(FriendCode.decode("oi, tudo bem?") == .failure(.notFound))
        #expect(FriendCode.decode(String(code.dropLast(3))) == .failure(.broken))
        var typo = Array(code)
        typo[40] = typo[40] == "a" ? "b" : "a"
        #expect(FriendCode.decode(String(typo)) == .failure(.broken))
        #expect(FriendCode.decode(code.replacingOccurrences(of: "POKENOTCH1-", with: "POKENOTCH2-")) == .failure(.newer))
        #expect(FriendCode.decode("POKENOTCH1-" + String(repeating: "z", count: 4_001)) == .failure(.broken))
        #expect(FriendCode.decode(String(repeating: "x", count: 30_000) + code) == .failure(.notFound))
        #expect(FriendCode.decode("POKENOTCH1-0") == .failure(.broken))
    }

    @Test func base62KeepsEveryByte() {
        for data in [Data(), Data([0]), Data([0, 0, 0, 7]), Data(0...255), Data(repeating: 255, count: 90)] {
            #expect(Base62.decode(Base62.encode(data)) == data)
        }
        #expect(Base62.decode("não") == nil)
    }

    @Test func aHandMadeCodeStaysInsideTheGame() throws {
        var bad = pass(team: [FriendMon(id: 150, level: 9_000, moves: ["instant-win", "psychic", "surf", "ember", "tackle"],
                                        nickname: String(repeating: "M", count: 400), prestige: 99_999, mega: "../../etc"),
                              FriendMon(id: -4, level: 50), FriendMon(id: 5_000, level: 50), FriendMon(id: 25, level: -8)])
        bad.name = "Li\nne\u{202E}\u{0007}"
        bad.look = "../../secret"
        bad.type = "chaos"
        bad.gym = "  "
        bad.badgeArt = 40_404
        bad.badgeTint = -1
        bad.region = "atlantis"
        bad.stars = 900
        bad.wins = -5
        bad.intro = String(repeating: "a", count: 5_000)
        let p = try #require(bad.checked)
        #expect(p.name == "Line" && p.look == "acetrainer-gen4dp" && p.type == "normal" && p.gym == "Line's Normal Gym")
        #expect(p.badgeArt == 1 && p.badgeTint == 0 && p.region == "kanto" && p.stars == 5 && p.wins == 0)
        #expect(p.intro.count == GymPresets.maxLine)
        #expect(p.team.map(\.id) == [150, 25] && p.team.map(\.level) == [100, 1])
        #expect(p.team[0].moves == ["psychic", "surf", "ember"] && p.team[0].mega == "" && p.team[0].nickname.count == 14)
        #expect(p.team[0].prestige == FriendRules.maxPrestige)
        // Nobody to battle, or no id: not a friend.
        #expect(pass(team: []).checked == nil && pass(id: "").checked == nil && pass(id: "a/b").checked == nil)
        #expect(pass(team: Array(repeating: FriendMon(id: 25, level: 5), count: 60)).checked?.team.count == 6)
        // Checking twice changes nothing.
        #expect(p.checked == p)
    }

    @Test func aZipBombIsRefused() throws {
        let huge = try (Data(repeating: 32, count: 3_000_000) as NSData).compressed(using: .zlib) as Data
        #expect(huge.count < 4_000)
        var hash: UInt32 = 0x811C_9DC5
        for byte in huge { hash = (hash ^ UInt32(byte)) &* 0x0100_0193 }
        let code = "POKENOTCH1-" + Base62.encode(huge + Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: hash >> $0) }))
        #expect(FriendCode.decode(code) == .failure(.broken))
    }
}

@MainActor
struct FriendStoreTests {
    private func makeCareer() throws -> GameStore {
        let (store, ctx) = try makeStore()
        let charizard = addMon(ctx, level: 50, speciesID: 6, types: ["fire", "flying"], active: true)
        store.extras.update { s in
            s.champions = ["kanto"]
            s.baseStats[6] = .fallback
            s.learnsetCache[6] = [LearnEntry(move: "flamethrower", level: 30)]
            s.mega.forms[6] = []
        }
        store.foundGym(region: .kanto, name: "Fire Gym", type: "fire", badgeName: "B", badgeArt: 1, look: 0, now: now)
        _ = store.setInTeam(charizard, true)
        return store
    }

    private func code(_ p: FriendPass) throws -> String {
        let checked = try #require(p.checked)
        return try #require(FriendCode.encode(checked))
    }

    @Test func friendsAreAddedOnceAndUpdated() throws {
        let store = try makeCareer()
        #expect(store.addFriend(from: try code(pass()), now: now).contains("2 Pokémon"))
        #expect(store.friends.count == 1 && store.friends[0].score == "No battles yet")
        #expect(store.regionLeague(.kanto).news.first?.text.contains("Ana") == true)
        #expect(store.addFriend(from: try code(pass()), now: now).contains("hasn't changed"))
        #expect(store.addFriend(from: try code(pass(team: [FriendMon(id: 25, level: 70)])), now: now).contains("updated"))
        #expect(store.friends.count == 1 && store.friends[0].pass.level == 70)
        #expect(store.addFriend(from: "nothing", now: now) == FriendCode.Problem.notFound.text)
        store.extras.update { $0.leagueNetwork.friends.myID = "ME23456789" }
        #expect(store.addFriend(from: try code(pass(id: "ME23456789")), now: now).contains("your own code"))
        for i in 0..<40 { _ = store.addFriend(from: try code(pass(id: "F\(i)")), now: now) }
        #expect(store.friends.count == FriendRules.maxFriends)
        store.removeFriend("ABCDE23456")
        #expect(!store.friends.contains { $0.id == "ABCDE23456" })
    }

    @Test func aNewerCodeOnlyChangesTheTeam() throws {
        let store = try makeCareer()
        let mine = [try #require(store.activePokemon()).uuid.uuidString]
        _ = store.addFriend(from: try code(pass(made: 1_700_000_000)), now: now)
        _ = store.finishFriendBattle("ABCDE23456", won: true, fighters: mine, now: now)
        let newTeam = [FriendMon(id: 25, level: 70)]
        #expect(store.addFriend(from: try code(pass(team: newTeam, made: 1_700_090_000)), now: now).contains("updated"))
        #expect(store.friends.count == 1 && store.friends[0].pass.team.map(\.id) == [25] && store.friends[0].wins == 1)
        // An old message pasted again doesn't bring the old team back.
        #expect(store.addFriend(from: try code(pass(made: 1_700_000_000)), now: now).contains("older"))
        #expect(store.friends[0].pass.team.map(\.id) == [25])
        // Copied again with nothing changed.
        #expect(store.addFriend(from: try code(pass(team: newTeam, made: 1_700_100_000)), now: now).contains("hasn't changed"))
        // A date from the future doesn't lock the friend.
        #expect(try #require(pass(made: .max).checked).made < Int(Date().timeIntervalSince1970) + 100_000)
    }

    @Test func friendlyBattlesNeverTouchYourCareer() throws {
        let store = try makeCareer()
        _ = store.addFriend(from: try code(pass()), now: now)
        let before = store.regionLeague(.kanto), candy = store.candy, career = store.career
        let mine = [try #require(store.activePokemon()).uuid.uuidString]
        let won = store.finishFriendBattle("ABCDE23456", won: true, fighters: mine, now: now)
        #expect(won.pages.first == "You defeated Ana!" && won.pages.last == "You lead 1–0.")
        #expect(store.candy == candy + FriendRules.candy)
        // Only the first win of the day pays.
        _ = store.finishFriendBattle("ABCDE23456", won: true, fighters: mine, now: now.addingTimeInterval(60))
        #expect(store.candy == candy + FriendRules.candy)
        let lost = store.finishFriendBattle("ABCDE23456", won: false, fighters: mine, now: now.addingTimeInterval(90_000))
        #expect(lost.pages.contains { $0.hasPrefix("Ana, the Ice Queen:") })
        #expect(store.candy == candy + FriendRules.candy)
        _ = store.finishFriendBattle("ABCDE23456", won: true, fighters: mine, now: now.addingTimeInterval(90_000))
        #expect(store.candy == candy + 2 * FriendRules.candy)
        #expect(store.friends[0].wins == 3 && store.friends[0].losses == 1)
        let after = store.regionLeague(.kanto)
        #expect(after.pdl == before.pdl && after.wins == before.wins && after.losses == before.losses && after.build.funds == before.build.funds)
        #expect(store.career == career && store.fightLog.all().isEmpty)
        #expect(store.finishFriendBattle("nobody", won: true, fighters: mine, now: now).pages.isEmpty)
    }

    @Test func friendsAreSavedWithTheCareer() throws {
        let store = try makeCareer()
        _ = store.addFriend(from: try code(pass()), now: now)
        store.setEvenLevels(true)
        let data = try JSONEncoder().encode(store.extras.state)
        let back = try JSONDecoder().decode(GameExtrasState.self, from: data)
        #expect(back.leagueNetwork.friends == store.network.friends && back.leagueNetwork.friends.evenLevels)
        // Saves from before friends existed.
        #expect(try JSONDecoder().decode(LeagueNetworkState.self, from: Data("{}".utf8)).friends.list.isEmpty)
    }

    @Test func yourCodeCarriesYourTeam() async throws {
        let store = try makeCareer()
        let mine = try #require(await store.friendPass())
        #expect(mine.team.map(\.id) == [6] && mine.gym == "Fire Gym" && mine.region == "kanto")
        #expect(mine.id.count == 10 && store.network.friends.myID == mine.id)
        #expect(await store.friendPass()?.id == mine.id)
    }
}
