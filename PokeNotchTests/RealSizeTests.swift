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
