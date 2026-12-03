//
//  PokemonIconTests.swift
//  PokeNotchTests
//
//  A grid slot reused for another Pokémon (the PC Box's 30 slots when you change
//  boxes) must draw the new Pokémon's icon, never the one it downloaded before.
//

import Foundation
import Testing
@testable import PokeNotch

struct PokemonIconTests {
    private let cache = [4: "/icons/4.png", 25: "/icons/25.png"]

    @Test func aDownloadOnlyShowsForItsOwnPokemon() {
        let charmander = PokemonIcon.Downloaded(pokemonID: 4, path: "/icons/4.png")
        // The slot downloaded Charmander's icon, then the box changed to Pikachu.
        #expect(PokemonIcon.iconPath(for: 25, downloaded: charmander) { cache[$0] } == "/icons/25.png")
        #expect(PokemonIcon.iconPath(for: 4, downloaded: charmander) { _ in nil } == "/icons/4.png")
    }

    @Test func noIconYetFallsBackToTheSprite() {
        let charmander = PokemonIcon.Downloaded(pokemonID: 4, path: "/icons/4.png")
        // Pikachu's icon isn't downloaded yet: nil (its sprite stands in), not Charmander.
        #expect(PokemonIcon.iconPath(for: 25, downloaded: charmander) { _ in nil } == nil)
        #expect(PokemonIcon.iconPath(for: 25, downloaded: nil) { cache[$0] } == "/icons/25.png")
    }

    /// The Party's icons step: one frame up, one down, together.
    @Test func iconsStepBetweenTwoFrames() {
        let frames = (0..<6).map { PartyIconStep.isUp(at: Date(timeIntervalSinceReferenceDate: Double($0) * 0.6 + 0.01), step: 0.6) }
        #expect(frames == [false, true, false, true, false, true])
        // On the tick itself, or a hair before it, it's already the next frame.
        #expect(PartyIconStep.isUp(at: Date(timeIntervalSinceReferenceDate: 0.6), step: 0.6))
        #expect(PartyIconStep.isUp(at: Date(timeIntervalSinceReferenceDate: 0.599), step: 0.6))
        #expect(!PartyIconStep.isUp(at: Date(timeIntervalSinceReferenceDate: 0.6), step: nil))
    }
}
