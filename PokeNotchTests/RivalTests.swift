//
//  RivalTests.swift
//  PokeNotchTests
//
//  The rivals: who they are, what they say and when, how you get closer, and
//  their visits.
//

import Foundation
import Testing
@testable import PokeNotch

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private nonisolated func context(_ moments: Set<RivalMoment> = [], record: String = "8–0") -> RivalContext {
    RivalContext(you: "Kizz", gym: "Kizz's Steel Gym", region: "Johto", type: "Steel", record: record, lead: "Metagross",
                 moments: moments, now: now)
}

struct RivalCastTests {
    @Test func everyoneIsComplete() {
        #expect(RivalCast.all.count == 8 && Set(RivalCast.all.map(\.id)).count == 8)
        #expect(Set(RivalCast.all.map(\.name)).isSuperset(of: ["Marco", "Fabio", "Ren"]))
        for c in RivalCast.all {
            #expect(c.team.count == 6 && Set(c.team).count == 6, "\(c.name)'s team")
            #expect(c.team.allSatisfy { LeaguePool.byID[$0] != nil }, "\(c.name) has a species outside the offline table")
            #expect(c.team.contains { LeaguePool.types(of: $0)?.contains(c.type) == true })
            #expect(!c.first.isEmpty && c.visits.count == RivalRules.scenePoints.count && c.dropIns.count == 2)
            #expect([c.afterYouWon, c.afterTheyWon, c.losing, c.winning].allSatisfy { $0.count == 3 }, "\(c.name)'s lines")
            #expect(c.moments[.champion] != nil && c.moments[.moved] != nil && c.moments[.unbeaten] != nil)
            #expect(TrainerArt.isValidID(c.sprite) && c.grownSprite.map(TrainerArt.isValidID) != false)
            #expect(!LeagueChallengers.names.contains(c.name))
        }
    }

    @Test func linesFitTheBoxAndHaveNoLooseEnds() {
        var seen = Set<String>()
        for c in RivalCast.all {
            let rival = LeagueRival(c)
            let lines = c.first + c.afterYouWon + c.afterTheyWon + [c.longTime] + c.moments.values + c.losing + c.winning
                + c.visits.flatMap { $0 } + c.dropIns
            for line in lines {
                let text = RivalVoice.fill(line, context(), rival)
                #expect(!text.contains("{") && !text.contains("}"), "\(c.name): \(text)")
                #expect(text.count <= 110, "\(c.name): \(text.count) letters: \(text)")
                #expect(seen.insert(line).inserted, "said twice: \(line)")
            }
        }
        #expect(seen.count > 220)
    }

    @Test func youMeetThemForAReason() {
        var career = CareerRecord()
        func open() -> Set<String> { Set(RivalCast.all.filter { $0.unlock.isOpen(career, gymsFounded: 1) }.map(\.name)) }
        #expect(open() == ["Ren"])
        career.wins = 8
        #expect(open() == ["Ren", "Lívia", "Mira"])
        career.fame = 40
        career.losses = 1
        #expect(open() == ["Ren", "Lívia", "Mira", "Marco", "Kaito"])
        career.highestRank = .eliteFour
        #expect(open().contains("Zara"))
        #expect(RivalCast.fabio.unlock.isOpen(career, gymsFounded: 2))
    }
}

struct RivalVoiceTests {
    private func ren(meetings: Int, scenes: Int = 0, lastWon: Bool? = true) -> LeagueRival {
        var r = LeagueRival(RivalCast.ren)
        r.meetings = meetings
        r.scenes = scenes
        r.lastWon = lastWon
        r.lastMet = now.addingTimeInterval(-86_400)
        return r
    }

    @Test func bondsGrow() {
        #expect(RivalBond.at(0) == .newcomer && RivalBond.at(1) == .newcomer && RivalBond.at(2) == .rival)
        #expect(RivalBond.at(4) == .worthy && RivalBond.at(7) == .lifelong && RivalBond.at(99) == .lifelong)
        #expect(ren(meetings: 3, scenes: 1).bond == .worthy)
        // Lívia grows up.
        var livia = LeagueRival(RivalCast.livia)
        #expect(livia.look == "schoolkidf-gen4")
        livia.meetings = 4
        #expect(livia.look == "acetrainersnowf")
    }

    @Test func theySayTheRightThing() {
        #expect(RivalVoice.intro(ren(meetings: 0), context()).pages.count == 2)
        #expect(RivalVoice.intro(ren(meetings: 1), context()).pages == [RivalCast.ren.afterYouWon[0]])
        #expect(RivalVoice.intro(ren(meetings: 1, lastWon: false), context()).pages == [RivalCast.ren.afterTheyWon[0]])
        #expect(RivalVoice.intro(ren(meetings: 7), context()).pages == [RivalCast.ren.afterYouWon[2]])
        #expect(RivalVoice.closing(ren(meetings: 1), playerWon: true, context()) == RivalCast.ren.losing[0])
        #expect(RivalVoice.closing(ren(meetings: 4), playerWon: false, context()) == RivalCast.ren.winning[1])
        var away = ren(meetings: 3)
        away.lastMet = now.addingTimeInterval(-9 * 86_400)
        #expect(RivalVoice.intro(away, context()).pages == [RivalCast.ren.longTime])
        var beaten = ren(meetings: 2)
        beaten.lastMVP = "Metagross"
        #expect(RivalVoice.intro(beaten, context()).pages[0].contains("your Metagross"))
    }

    @Test func bigMomentsAreMentionedOnce() {
        var r = ren(meetings: 2)
        let said = RivalVoice.intro(r, context([.champion, .moved]))
        #expect(said.moment == .champion && said.pages == [RivalCast.ren.moments[.champion]!])
        r.heard = ["champion"]
        #expect(RivalVoice.intro(r, context([.champion, .moved])).moment == .moved)
        r.heard = ["champion", "moved"]
        #expect(RivalVoice.intro(r, context([.champion, .moved])).moment == nil)
    }

    @Test func theirTeamIsTheirs() {
        #expect(RivalRules.team(RivalCast.ren, size: 3, lastSpeciesID: 1025) == [430, 248, 461])
        #expect(RivalRules.team(RivalCast.ren, size: 6, lastSpeciesID: 1025).count == 6)
        #expect(RivalRules.team(RivalCast.ren, size: 6, lastSpeciesID: 151) == [94])     // older generations only
    }

    @Test func savesFromBeforeLoad() throws {
        let old = #"{"id":"rival-ren","name":"Ren","sprite":"acetrainer-gen4dp","archetype":"counter","favoredType":"dark","meetings":1,"playerWins":1}"#
        let r = try JSONDecoder().decode(LeagueRival.self, from: Data(old.utf8))
        #expect(r.meetings == 1 && r.careerWins == 12 && r.careerLosses == 5 && r.scenes == 0 && r.bond == .newcomer)
        #expect(r.look == RivalCast.ren.sprite)
        #expect(try JSONDecoder().decode(LeagueRival.self, from: JSONEncoder().encode(r)) == r)
        // Nobody we know: still works, with the plain lines.
        let stranger = try JSONDecoder().decode(LeagueRival.self, from: Data(#"{"id":"x","name":"Old"}"#.utf8))
        #expect(stranger.look == stranger.sprite && RivalVoice.intro(stranger, context()).pages.count == 1)
    }
}

@MainActor
struct RivalStoreTests {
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

    @discardableResult
    private func fight(_ store: GameStore, _ character: RivalCharacter, won: Bool, at date: Date = now) -> GymBattleOutcome {
        if store.rival(character.id) == nil { store.extras.update { $0.leagueNetwork.rivals.append(LeagueRival(character)) } }
        let foe = LeagueChallengers.make(kind: .rival, rank: .gymLeader, gymType: "ghost", teamLevel: 60,
                                         rival: store.rival(character.id), lastSpeciesID: 1025, seed: 3, now: date)
        let challenge = LeagueChallenge(kind: .rival, foe: foe, createdAt: date, expiresAt: nil)
        store.updateRegion(.kanto) { $0.pending = [challenge] }
        return store.finishLeagueNetworkBattle(region: .kanto, challengeID: challenge.id, won: won, fighters: [],
                                               detail: FightDetail(left: 2, team: 3, mvp: "Gengar", knockouts: 2), now: date)
    }

    @Test func aFightIsRememberedOnBothSides() throws {
        let (store, _) = try makeCareer()
        let first = fight(store, RivalCast.ren, won: true)
        var ren = try #require(store.rival("rival-ren"))
        #expect(first.pages.contains { $0 == "Ren: \(RivalCast.ren.losing[0])" })
        #expect(ren.meetings == 1 && ren.playerWins == 1 && ren.careerLosses == 6 && ren.lastMVP == "Gengar")
        #expect(ren.seenTeam == [430, 248, 461])
        #expect(store.network.legacy.contains { $0.text == "Met Ren, the strategist." })
        let second = fight(store, RivalCast.ren, won: false)
        ren = try #require(store.rival("rival-ren"))
        #expect(second.pages.contains("You and Ren are rivals now!") && ren.bond == .rival)
        #expect(ren.rivalWins == 1 && ren.careerWins == 13 && ren.lastMVP == nil && ren.lastWon == false)
        #expect(store.fightLog.newest(1).first?.rivalID == "rival-ren")
        #expect(WorldRanking.rows(store.network, career: .kanto, playerName: "K", playerSprite: "red").contains { $0.isRival && $0.name == "Ren" })
        store.fightLog.remove()
    }

    @Test func visitsTellTheirStoryAndLeaveSomething() throws {
        let (store, _) = try makeCareer()
        store.rivalVisitTick(now: Date(), seed: 5)
        #expect(store.network.visit == nil)                              // nobody to visit you yet
        fight(store, RivalCast.ren, won: true, at: Date())
        store.rivalVisitTick(now: Date(), seed: 5)
        let visit = try #require(store.rivalVisit)
        #expect(visit.rival.name == "Ren" && visit.pages.count == 3 && visit.pages[0].hasPrefix("Ren: "))
        let candy = store.extras.state.candy
        let gift = store.finishRivalVisit(now: Date())
        #expect(store.extras.state.candy == candy + 8 && gift.contains { $0.contains("8 Candy") })
        #expect(store.rival("rival-ren")?.scenes == 1 && gift.contains("You and Ren are rivals now!"))
        #expect(store.rivalVisit == nil && store.finishRivalVisit().isEmpty)          // never paid twice
        store.rivalVisitTick(now: Date(), seed: 6)
        #expect(store.network.visit == nil)                                           // not again so soon

        // The whole story, one step at a time, and a keepsake at the end.
        for step in 1...2 {
            store.extras.update { s in s.leagueNetwork.rivals[0].meetings = 8 }
            store.rivalVisitTick(now: Date().addingTimeInterval(Double(step) * 20 * 3_600), seed: 7)
            #expect(store.network.visit?.scene == step)
            let left = store.finishRivalVisit(now: Date().addingTimeInterval(Double(step) * 20 * 3_600))
            if step == 2 { #expect(left.contains("Ren gave you their notebook!")) }
        }
        #expect(store.network.legacy.contains { $0.text.contains("notebook") })
        // Afterwards they just drop in, for free.
        store.rivalVisitTick(now: Date().addingTimeInterval(80 * 3_600), seed: 8)
        #expect(store.network.visit?.scene == nil && store.network.visit != nil)
        store.fightLog.remove()
    }

    @Test func missingAVisitKeepsTheStory() throws {
        let (store, _) = try makeCareer()
        fight(store, RivalCast.ren, won: true)
        store.rivalVisitTick(now: now, seed: 5)
        #expect(store.network.visit?.scene == 0)
        store.rivalVisitTick(now: now.addingTimeInterval(25 * 3_600), seed: 5)
        #expect(store.network.visit == nil && store.rival("rival-ren")?.scenes == 0)
        store.rivalVisitTick(now: now.addingTimeInterval(50 * 3_600), seed: 5)
        #expect(store.network.visit?.scene == 0)
        store.fightLog.remove()
    }

    @Test func someoneWaitingIsNeverPickedAgain() throws {
        let (store, _) = try makeCareer()
        var rng = SeededGenerator(seed: 1)
        let ren = try #require(store.nextRival(rng: &rng))
        #expect(ren.name == "Ren" && store.network.rivals.count == 1)
        let foe = LeagueChallengers.make(kind: .rival, rank: .gymLeader, gymType: "ghost", teamLevel: 60, rival: ren,
                                         lastSpeciesID: 1025, seed: 3, now: now)
        store.updateRegion(.kanto) { $0.pending = [LeagueChallenge(kind: .rival, foe: foe, createdAt: now, expiresAt: nil)] }
        #expect(store.nextRival(rng: &rng) == nil)                        // everyone you know is here
        store.updateRegion(.kanto) { $0.pending = [] }
        store.extras.update { $0.leagueNetwork.career.wins = 30; $0.leagueNetwork.career.losses = 1 }
        var met = Set<String>()
        for seed in UInt64(1)...60 {
            var rng = SeededGenerator(seed: seed)
            if let r = store.nextRival(rng: &rng) { met.insert(r.name) }
        }
        #expect(met.isSuperset(of: ["Ren", "Lívia", "Mira", "Kaito", "Yuna", "Fabio"]) && !met.contains("Zara"))
    }

    /// A real battle, played to the end: the knockouts add up.
    @Test func knockoutsAreCountedInARealBattle() async throws {
        func mon(_ id: String, level: Int) -> Combatant {
            Combatant(id: id, name: id, types: ["normal"], level: level, stats: BattleStats.compute(base: .fallback, level: level),
                      spritePath: nil, moves: [MoveCatalog.move("strength")!])
        }
        let arena = Gym(region: .kanto, leader: "Ren", type: "dark", badge: "", aceLevel: 0, roster: [1], title: "Rival",
                        fixedLevel: 20, isTower: true)
        let session = BattleSession(gym: arena, player: [mon("Gengar", level: 90), mon("Snorlax", level: 90)],
                                    opponent: [mon("a", level: 20), mon("b", level: 20), mon("c", level: 20)], seed: 4)
        var result: Bool?
        session.onFinish = { won in result = won; return GymBattleOutcome(pages: [], badgePage: nil) }
        session.skip()
        session.start()
        for _ in 0..<100 where result == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(result == true)
        let detail = FightDetail(session: session)
        #expect(session.knockouts.values.reduce(0, +) == 3)
        #expect(detail.mvp == "Gengar" && detail.knockouts == 3 && detail.left == 2 && detail.team == 2)
    }
}
