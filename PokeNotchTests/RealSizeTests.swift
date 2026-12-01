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
    @Test func walkersStrollInsideTurnOnlyWhenWalkingAndSometimesStop() {
        var walking = 0, total = 0
        for seed in [1, 101, 138, 175] {
            for tick in Int64(1_000)..<Int64(1_400) {
                total += 1
                let x = Wander.spot(seed: seed, tick: tick)
                #expect(x >= 0.06 && x <= 0.94)
                #expect((0...1).contains(Wander.depth(seed: seed, tick: tick)))
                if Wander.isWalking(seed: seed, tick: tick) {
                    walking += 1
                    // Short steps: never a dash across the room.
                    #expect(abs(x - Wander.spot(seed: seed, tick: tick - 1)) < 0.12)
                } else {
                    // Standing still never turns it around.
                    #expect(Wander.facesRight(seed: seed, tick: tick) == Wander.facesRight(seed: seed, tick: tick - 1))
                }
            }
        }
        let share = Double(walking) / Double(total)
        #expect(share > 0.55 && share < 0.8)
    }

    @Test func thePartnerWalksFirstThenUpToThreeOfTheTeam() throws {
        let mons = (1...5).map { OwnedPokemon(pokemonID: $0, speciesID: $0, name: "P\($0)", level: 5, types: ["grass"]) }
        let walkers = GymScene.walkers(partner: mons[2], team: mons)
        #expect(walkers.map(\.speciesID) == [3, 1, 2, 4])
        #expect(GymScene.walkers(partner: nil, team: Array(mons.prefix(2))).count == 2)
    }
}
