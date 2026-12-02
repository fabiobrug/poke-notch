//
//  LeaderMoveTests.swift
//  PokeNotchTests
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

struct LeaderMoveRuleTests {
    @Test func everyLeaderGivesADifferentMoveBattlesKnow() {
        #expect(Set(LeaderMoves.byGym.keys) == Set(GymCatalog.all.map(\.id)))
        #expect(LeaderMoves.all.count == GymCatalog.all.count)
        for gym in GymCatalog.all {
            let move = LeaderMoves.move(of: gym)
            #expect(move != nil, "\(gym.id)")
            // Always of the leader's own type.
            #expect(move?.type == gym.type, "\(gym.id)")
            #expect(move.flatMap { LeaderMoves.gym(for: $0.id) }?.id == gym.id)
        }
        #expect(LeaderMoves.byGym["kanto-brock"] == "rock-tomb")
        #expect(LeaderMoves.byGym["kanto-blaine"] == "fire-blast")
    }

    @Test func lessonsNeedTheBadgeAndAPokemonThatCanLearnThem() {
        let tackle = MoveCatalog.move("tackle")!, tomb = MoveCatalog.move("rock-tomb")!
        #expect(LeaderMoves.lessons(badges: [], teachable: ["rock-tomb"], learned: [tackle]).isEmpty)
        #expect(LeaderMoves.lessons(badges: ["kanto-brock"], teachable: [], learned: [tackle]).isEmpty)
        #expect(LeaderMoves.lessons(badges: ["kanto-brock", "kanto-misty"], teachable: ["rock-tomb", "surf"],
                                    learned: [tackle]).map(\.id) == ["rock-tomb"])
        // Already learned by itself: nothing to teach.
        #expect(LeaderMoves.lessons(badges: ["kanto-brock"], teachable: ["rock-tomb"], learned: [tomb]).isEmpty)
        #expect(!LeaderMoves.isEarned("rock-tomb", badges: ["kanto-misty"]))
        #expect(LeaderMoves.isEarned("rock-tomb", badges: ["kanto-brock"]))
        #expect(!LeaderMoves.isEarned("tackle", badges: ["kanto-brock"]))
    }

    @Test @MainActor func theLeaderTellsYouAboutTheMove() {
        let brock = GymCatalog.gym(id: "kanto-brock")!
        let first = GameStore.outcomeDialog(gym: brock, won: true, firstWin: true, xpEach: 10, candy: 6)
        #expect(first.badgePage == 1)
        #expect(first.pages[1] == "Brock gave you the Boulder Badge!")
        #expect(first.pages.filter { $0.contains("Rock Tomb") }.count == 2)
        // Only with the badge: not on a rematch, not when you lose.
        for (won, firstWin) in [(true, false), (false, false)] {
            let pages = GameStore.outcomeDialog(gym: brock, won: won, firstWin: firstWin, xpEach: 10, candy: 2).pages
            #expect(!pages.contains { $0.contains("Rock Tomb") })
        }
    }

    @Test func taughtMovesAreOnlyUsedWhenPicked() {
        let learnset = [LearnEntry(move: "tackle", level: 1), LearnEntry(move: "ember", level: 7)]
        let blast = [MoveCatalog.move("fire-blast")!]
        #expect(MoveCatalog.moveset(learnset: learnset, level: 20, types: ["fire"], chosen: [], taught: blast).map(\.id)
                == ["ember", "tackle"])
        #expect(MoveCatalog.moveset(learnset: learnset, level: 20, types: ["fire"], chosen: ["fire-blast"], taught: blast).map(\.id)
                == ["fire-blast", "ember", "tackle"])
        // Not taught: skipped, as before.
        #expect(MoveCatalog.moveset(learnset: learnset, level: 20, types: ["fire"], chosen: ["fire-blast"]).map(\.id)
                == ["ember", "tackle"])
    }

    @Test func teachableMovesComeFromAnyMainGame() throws {
        func slot(_ move: String, _ method: String, _ group: String) -> String {
            """
            {"move":{"name":"\(move)","url":""},"version_group_details":[{"level_learned_at":0,
            "move_learn_method":{"name":"\(method)","url":""},"version_group":{"name":"\(group)","url":""}}]}
            """
        }
        let json = """
        {"id":74,"stats":[],"moves":[\(slot("rock-tomb", "machine", "firered-leafgreen")),
        \(slot("earthquake", "level-up", "scarlet-violet")), \(slot("ancient-power", "tutor", "platinum")),
        \(slot("hyper-voice", "xd-shadow", "xd")), \(slot("tackle", "level-up", "scarlet-violet"))]}
        """
        let dto = try JSONDecoder().decode(PokemonBattleDTO.self, from: Data(json.utf8))
        #expect(Set(dto.teachableMoves) == ["rock-tomb", "earthquake", "ancient-power", "tackle"])
        // Level-up moves didn't change.
        #expect(Set(dto.levelUpMoves.map(\.name)) == ["earthquake", "tackle"])
    }
}

@MainActor
struct LeaderMoveStoreTests {
    private func geodude(_ store: GameStore, _ ctx: ModelContext, level: Int = 20) -> OwnedPokemon {
        let mon = addMon(ctx, level: level, speciesID: 74, types: ["rock", "ground"])
        store.extras.update {
            $0.learnsetCache[74] = [LearnEntry(move: "tackle", level: 1), LearnEntry(move: "rock-throw", level: 10)]
            $0.leaderMoveCache[74] = ["earthquake", "rock-tomb"]
            $0.baseStats[74] = .fallback
        }
        return mon
    }

    @Test func aBadgeLetsYouTeachItsMoveAnyTime() async throws {
        let (store, ctx) = try makeStore()
        let mon = geodude(store, ctx)
        #expect(await store.leaderLessons(for: mon).isEmpty)
        // Picked without the badge: it isn't used.
        store.setChosenMoves(["rock-tomb"], for: mon)
        #expect(await store.battleMoves(for: mon).map(\.id) == ["rock-throw", "tackle"])

        store.extras.update { $0.badges = ["kanto-brock", "kanto-misty"] }
        #expect(await store.leaderLessons(for: mon).map(\.id) == ["rock-tomb"])
        #expect(await store.battleMoves(for: mon).map(\.id) == ["rock-tomb", "rock-throw", "tackle"])
        #expect(await store.combatant(for: mon).moves.first?.id == "rock-tomb")
        // Battles at a set level (the Tower, friends) use it too.
        #expect(await store.battleMoves(for: mon, level: 50).first?.id == "rock-tomb")

        // Any number of Pokémon, and you can take it back.
        let other = addMon(ctx, level: 5, speciesID: 74, types: ["rock", "ground"])
        store.setChosenMoves(["rock-tomb", "tackle"], for: other)
        #expect(await store.battleMoves(for: other).map(\.id) == ["rock-tomb", "tackle"])
        store.setChosenMoves([], for: mon)
        #expect(await store.battleMoves(for: mon).map(\.id) == ["rock-throw", "tackle"])
    }

    @Test func aPokemonThatCantLearnItIsLeftAlone() async throws {
        let (store, ctx) = try makeStore()
        let mon = geodude(store, ctx)
        store.extras.update { $0.badges = ["kanto-misty"] }
        store.setChosenMoves(["water-pulse"], for: mon)
        #expect(await store.leaderLessons(for: mon).isEmpty)
        #expect(await store.battleMoves(for: mon).map(\.id) == ["rock-throw", "tackle"])
    }

    @Test func aFriendsTeamKeepsTheMovesTheyTaught() async throws {
        let (store, ctx) = try makeStore()
        _ = geodude(store, ctx)
        // You have no badges; they do. Only moves the Pokémon can learn count.
        let moves = await store.moveset(pokemonID: 74, level: 20, types: ["rock"], chosen: ["earthquake", "water-pulse"])
        #expect(moves.map(\.id) == ["earthquake", "rock-throw", "tackle"])
    }

    @Test func oldSavesOpenAndAlreadyHaveTheirMoves() throws {
        let old = Data(#"{"candy":3,"badges":["kanto-brock"]}"#.utf8)
        let state = try JSONDecoder().decode(GameExtrasState.self, from: old)
        #expect(state.leaderMoveCache.isEmpty)
        #expect(LeaderMoves.earned(badges: state.badges).map(\.id) == ["rock-tomb"])
        let again = try JSONDecoder().decode(GameExtrasState.self, from: JSONEncoder().encode(state))
        #expect(again.badges == ["kanto-brock"])
    }
}
