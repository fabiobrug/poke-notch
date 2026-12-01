//
//  RealSizeTests.swift
//  PokeNotchTests
//
//  Trainers and Pokémon drawn to scale by their real heights.
//

import Foundation
import Testing
@testable import PokeNotch

struct RealSizeTests {
    @Test func theTallestFillsTheSceneAndTheRestKeepTheRealRatio() {
        // A 1.8 m trainer next to a 6.5 m Gyarados and a 0.4 m Marill.
        let h = RealSize.heights([RealSize.trainerMeters, 6.5, 0.4], budget: 100)
        #expect(h[1] == 100)
        #expect(h[0] == 28 && h[2] == 9)                     // 6 pt would vanish: clamped to 9
        // You stand a little taller than Sceptile (1.7 m).
        let card = RealSize.heights([RealSize.trainerMeters, 1.7], budget: 92)
        #expect(card[0] == 92 && card[1] == 87)
    }

    @Test func spritePathsCarryThePokemonID() {
        #expect(RealSize.pokemonID(fromSpritePath: "/x/Sprites/normal/254.png") == 254)
        #expect(RealSize.pokemonID(fromSpritePath: "/x/Sprites/shiny/10100.png") == 10100)
        #expect(RealSize.pokemonID(fromSpritePath: "/x/Sprites/trainers/n.png") == nil)
        #expect(RealSize.pokemonID(fromSpritePath: nil) == nil)
    }
}

struct WanderTests {
    @Test func walkersStayInsideAndSometimesRest() {
        var rests = 0
        for seed in [1, 101, 138, 175] {
            for tick in Int64(1_000)..<Int64(1_400) {
                let x = Wander.spot(seed: seed, tick: tick)
                #expect(x >= 0.06 && x <= 0.94)
                #expect((0..<1).contains(Wander.depth(seed: seed, tick: tick)))
                #expect(Wander.spot(seed: seed, tick: tick) == x)          // same step, same spot
                if Wander.spot(seed: seed, tick: tick - 1) == x { rests += 1 }
            }
        }
        // About a third of the steps are rests.
        #expect(rests > 1600 / 5 && rests < 1600 / 2)
    }

    @Test func thePartnerWalksFirstThenUpToThreeOfTheTeam() throws {
        let mons = (1...5).map { OwnedPokemon(pokemonID: $0, speciesID: $0, name: "P\($0)", level: 5, types: ["grass"]) }
        let walkers = GymScene.walkers(partner: mons[2], team: mons)
        #expect(walkers.map(\.speciesID) == [3, 1, 2, 4])
        #expect(GymScene.walkers(partner: nil, team: Array(mons.prefix(2))).count == 2)
    }
}
