//
//  LeagueRecordTests.swift
//  PokeNotchTests
//
//  The fight record: every League fight kept in its own light file, totals that
//  survive moving region, and fame.
//

import Foundation
import Testing
@testable import PokeNotch

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private nonisolated func fight(_ i: Int = 0, kind: LeagueChallengeKind = .regular, won: Bool = true, stars: Int? = 2,
                               rank: LeagueRank = .gymLeader, region: String = "kanto") -> LeagueFight {
    var f = LeagueFight(date: now.addingTimeInterval(Double(i) * 3_600), region: region, foe: "Ace Trainer Rick",
                        sprite: "acetrainer-gen4dp", kind: kind, won: won, manual: false, pdl: won ? 15 : -20, rank: rank)
    f.foeLevel = 50
    f.teamLevel = 55
    f.stars = stars
    f.chance = 60
    f.reason = "by type matchup"
    return f
}

struct FightLogTests {
    private func tempLog() -> FightLog {
        FightLog(url: FileManager.default.temporaryDirectory.appendingPathComponent("fights-\(UUID().uuidString).jsonl"))
    }

    @Test func keepsEveryFightNewestFirst() {
        let log = tempLog()
        defer { log.remove() }
        #expect(log.newest(5).isEmpty)
        for i in 0..<30 { log.append([fight(i)]) }
        #expect(log.newest(5) == (25..<30).reversed().map { fight($0) })
        #expect(log.all() == (0..<30).map { fight($0) })
        log.replace(with: [fight(1)])
        #expect(log.all() == [fight(1)])
    }

    @Test func aBrokenLineNeverLosesTheRest() throws {
        let log = tempLog()
        defer { log.remove() }
        log.append([fight(0)])
        // Cut short by a crash: no newline at the end.
        let handle = try FileHandle(forWritingTo: log.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"d":1,"n":"Ha"#.utf8))
        try handle.close()
        log.append([fight(1)])
        #expect(log.all() == [fight(0), fight(1)])
    }

    @Test func readOnlyNeverWrites() {
        var log = tempLog()
        log.readOnly = true
        log.append([fight()])
        #expect(!FileManager.default.fileExists(atPath: log.url.path))
    }

    /// Five thousand fights: years of play.
    @Test func staysLight() throws {
        let log = tempLog()
        defer { log.remove() }
        log.append((0..<5_000).map { fight($0) })
        let size = try #require(try FileManager.default.attributesOfItem(atPath: log.url.path)[.size] as? Int)
        #expect(size < 1_600_000)
        let clock = ContinuousClock()
        let append = clock.measure { log.append([fight(5_001)]) }
        let read = clock.measure { #expect(log.newest(40).count == 40) }
        print("WEIGHT \(size) bytes, append \(append), read 40 \(read)")
        #expect(append < .milliseconds(50) && read < .milliseconds(100))
    }

    @Test func linesFromOtherVersionsLoad() throws {
        let f = try JSONDecoder().decode(LeagueFight.self, from: Data(#"{"d":0,"w":true,"k":"somethingNew"}"#.utf8))
        #expect(f.won && f.kind == .regular && f.foe == "Trainer" && f.detail == "gym defense")
    }

    @Test func losingAFightYouShouldWinSaysSo() {
        var f = fight(won: false)
        #expect(!f.isShock && f.detail.hasSuffix("by type matchup"))
        f.chance = 99
        #expect(f.isShock && f.detail.hasSuffix("a shock loss"))
    }
}

struct FameTests {
    @Test func harderFightsAreWorthMore() {
        #expect(Fame.points(fight(stars: 1)) == 2 && Fame.points(fight(stars: 5)) == 6)
        #expect(Fame.points(fight(kind: .tough)) > Fame.points(fight()))
        #expect(Fame.points(fight(kind: .rival)) > Fame.points(fight(kind: .tough)))
        #expect(Fame.points(fight(kind: .promotion)) == 60)
        #expect(Fame.points(fight(kind: .promotion, rank: .eliteFour)) == 150)
        #expect(LeagueChallengeKind.allFightKinds.allSatisfy { Fame.points(fight(kind: $0, won: false)) < 0 })
        var upset = fight()
        upset.chance = 20
        #expect(upset.isUpset && Fame.points(upset) == Fame.points(fight()) + 10)
    }

    @Test func fameAloneStopsAtSensation() {
        #expect(FameTier.at(fame: 0, highestRank: .gymLeader, belts: 0) == .rookie)
        #expect(FameTier.at(fame: 40, highestRank: .gymLeader, belts: 0) == .prospect)
        #expect(FameTier.at(fame: 9_999, highestRank: .gymLeader, belts: 0) == .sensation)
        #expect(FameTier.at(fame: 9_999, highestRank: .eliteFour, belts: 0) == .star)
        #expect(FameTier.at(fame: 9_999, highestRank: .champion, belts: 1) == .worldStar)
        #expect(FameTier.at(fame: 9_999, highestRank: .champion, belts: 3) == .legend)
        #expect(FameTier.at(fame: 100, highestRank: .champion, belts: 3) == .prospect)
    }

    @Test func fameNeverGoesBelowZero() {
        var c = CareerRecord()
        for i in 0..<5 { c.add(fight(i, kind: .title, won: false)) }
        #expect(c.fame == 0 && c.losses == 5 && c.streak == 0)
    }
}

private extension LeagueChallengeKind {
    nonisolated static let allFightKinds: [LeagueChallengeKind] = [.regular, .tough, .rival, .title, .promotion, .permanence,
                                                                     .worlds, .worldsFinal]
}

@MainActor
struct LeagueRecordStoreTests {
    private func makeCareer() throws -> (GameStore, OwnedPokemon) {
        let (store, ctx) = try makeStore()
        let gengar = addMon(ctx, level: 60, speciesID: 94, types: ["ghost", "poison"], active: true)
        store.extras.update { s in
            s.champions = ["kanto", "johto"]
            for id in [94] + LeaguePool.all.map(\.id) { s.baseStats[id] = .fallback }
        }
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        _ = store.setInTeam(gengar, true)
        return (store, gengar)
    }

    private func foe(_ name: String = "Rick", stars: Int = 2) -> LeagueFoe {
        LeagueFoe(name: name, title: "Ace Trainer", sprite: "acetrainer-gen4dp", archetype: .balanced,
                  team: [FoeMon(species: 128, level: 50)], training: 0, stars: stars, line: "")
    }

    @Test func everyFightIsKeptAndTheRecordSurvivesMoving() throws {
        let (store, _) = try makeCareer()
        for i in 0..<12 {
            store.applyLeagueResult(.kanto, foe: foe("N\(i)"), kind: .regular, won: i != 3, manual: false, summary: "",
                                    now: now.addingTimeInterval(Double(i)))
        }
        #expect(store.regionLeague(.kanto).recent.count == LeagueBalance.maxRecent)   // the region forgets
        #expect(store.fightLog.all().count == 12)                                     // the record doesn't
        #expect(store.career.wins == 11 && store.career.losses == 1 && store.career.streak == 8)
        #expect(store.fightLog.newest(1).first?.foe == "Ace Trainer N11")

        let draft = try #require(store.regionLeague(.kanto).gym)
        store.moveLeagueCareer(to: .johto, draft: draft, now: now.addingTimeInterval(100))
        #expect(store.leagueCareer == .johto && store.regionLeague(.johto).wins == 0)
        #expect(store.career.wins == 11 && store.career.losses == 1)
        store.applyLeagueResult(.johto, foe: foe(), kind: .regular, won: true, manual: false, summary: "",
                                now: now.addingTimeInterval(200))
        #expect(store.career.wins == 12 && store.fightLog.newest(1).first?.region == "johto")
        store.fightLog.remove()
    }

    @Test func rankFightsCountToo() throws {
        let (store, gengar) = try makeCareer()
        func fightTop(_ won: Bool, detail: FightDetail? = nil) {
            let c = store.regionLeague(.kanto).pending.first!
            _ = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: won,
                                                fighters: [gengar.uuid.uuidString], detail: detail, now: now)
        }
        func ready(_ pdl: Int) {
            store.updateRegion(.kanto) { $0.pdl = pdl }
            store.checkLeagueThresholds(.kanto, now: now)
        }
        ready(1000)
        fightTop(true, detail: FightDetail(left: 3, team: 6, mvp: "Gengar", knockouts: 4))
        #expect(store.career.wins == 1 && store.career.highestRank == .eliteFour && store.career.fame >= 60)
        let first = try #require(store.fightLog.newest(1).first)
        #expect(first.kind == .promotion && first.rank == .gymLeader && first.detail.contains("3/6 left · Gengar 4 KOs"))
        ready(1000)
        fightTop(true)
        #expect(store.career.belts == ["kanto": 1] && store.career.highestRank == .champion)
        #expect(store.career.bestWin?.foe.hasSuffix("Blue") == true)
        ready(0)
        fightTop(false)                                             // the title is gone…
        #expect(store.regionLeague(.kanto).rank == .eliteFour && store.career.losses == 1)
        #expect(store.career.belts == ["kanto": 1])                 // …but you did win it
        #expect(store.fightLog.all().count == 3)
        #expect(store.career.wins + store.career.losses == 3)
        store.fightLog.remove()
    }

    @Test func reachingATierIsNewsOnce() throws {
        let (store, _) = try makeCareer()
        func stories() -> Int { store.network.legacy.filter { $0.text.contains("Prospect") }.count }
        for i in 0..<5 {
            store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: true, manual: true, summary: "",
                                    now: now.addingTimeInterval(Double(i)))
        }
        #expect(store.career.tier == .prospect && stories() == 1)
        // Dropping back and returning isn't news again.
        store.extras.update { $0.leagueNetwork.career.fame = 39 }
        store.applyLeagueResult(.kanto, foe: foe(), kind: .regular, won: true, manual: false, summary: "", now: now)
        #expect(store.career.tier == .prospect && stories() == 1)
        store.fightLog.remove()
    }

    @Test func fightsFromBeforeTheRecordAreKept() throws {
        let (store, _) = try makeCareer()
        store.updateRegion(.kanto) { r in
            r.wins = 20
            r.losses = 2
            r.streak = 7
            r.recent = (0..<8).map { i in
                LeagueResult(date: now.addingTimeInterval(-Double(i) * 60), foeName: "Old \(i)", foeSprite: "x", kind: .regular,
                             won: i != 7, pdlDelta: 15, manual: false, summary: "")
            }
        }
        store.extras.update { $0.leagueNetwork.career = CareerRecord() }
        store.fightLog.remove()
        store.importFightHistoryIfNeeded()
        #expect(store.career.wins == 20 && store.career.losses == 2 && store.career.streak == 7 && store.career.imported)
        #expect(store.fightLog.newest(1).first?.foe == "Old 0" && store.fightLog.all().count == 8)
        store.importFightHistoryIfNeeded()
        #expect(store.fightLog.all().count == 8)

        // An older app version dropped the totals: rebuilt, with nothing twice.
        store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: true, manual: true, summary: "", now: now.addingTimeInterval(60))
        let before = store.career
        store.extras.update { $0.leagueNetwork.career = CareerRecord() }
        store.importFightHistoryIfNeeded()
        #expect(store.fightLog.all().count == 9)
        #expect(store.career.wins == before.wins && store.career.losses == before.losses)
        store.fightLog.remove()
    }

    @Test func savesCarryTheRecord() throws {
        let (store, _) = try makeCareer()
        store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: true, manual: true, summary: "", now: now)
        let archive = try SaveArchive.decode(store.makeSaveArchive().encoded())
        let (other, _) = try makeStore()
        other.importSave(archive)
        #expect(other.career.wins == 1 && other.fightLog.newest(1).first?.foe == "Ace Trainer Rick")
        // A save from before fights were kept still loads.
        var old = archive
        old.fights = nil
        other.importSave(old)
        #expect(other.fightLog.all().isEmpty)
        store.resetAccount()
        #expect(store.fightLog.all().isEmpty && store.career == CareerRecord())
        other.fightLog.remove()
    }
}
