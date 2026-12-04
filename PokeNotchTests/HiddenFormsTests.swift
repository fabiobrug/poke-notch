//
//  HiddenFormsTests.swift
//  PokeNotchTests
//
//  Looks the games give by nature (Low Key Toxtricity): a fixed roll per Pokémon.
//

import Foundation
import Testing
@testable import PokeNotch

struct HiddenFormsTests {
    /// Stable ids, so these tests never depend on chance.
    private static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012x", n))!
    }

    private static let toxels = (0..<4000).map(id)

    private static let toToxtricity = EvolutionCandidate(toSpeciesID: 849, toSpeciesName: "toxtricity", requiredLevel: 30,
                                                         originalTrigger: "level-up", wasConverted: false)

    @Test func toxelsSplitLikeNatures() {
        let lowKey = Self.toxels.filter { HiddenForms.form(for: $0, becoming: 849) == "toxtricity-low-key" }
        let share = Double(lowKey.count) / Double(Self.toxels.count)
        // 12 of the 25 natures give Low Key.
        #expect(abs(share - 0.48) < 0.03)
    }

    @Test func eachToxelKeepsItsLook() {
        for toxel in Self.toxels.prefix(50) {
            let first = HiddenForms.form(for: toxel, becoming: 849)
            #expect((0..<5).allSatisfy { _ in HiddenForms.form(for: toxel, becoming: 849) == first })
        }
    }

    @Test func onlyToxtricityHasOne() {
        #expect(Self.toxels.prefix(200).allSatisfy { HiddenForms.form(for: $0, becoming: 26) == nil })
        #expect(HiddenForms.wildForm(speciesID: 25, roll: 0) == nil)
    }

    @Test func theEvolutionShowsTheRolledLook() throws {
        let blue = try #require(Self.toxels.first { HiddenForms.form(for: $0, becoming: 849) != nil })
        let yellow = try #require(Self.toxels.first { HiddenForms.form(for: $0, becoming: 849) == nil })

        let toBlue = try #require(EvolutionService.rolledForms([Self.toToxtricity], pokemon: blue).first)
        #expect(toBlue.resolveKey == "toxtricity-low-key")
        #expect(toBlue.displayName == "Toxtricity")

        let toYellow = try #require(EvolutionService.rolledForms([Self.toToxtricity], pokemon: yellow).first)
        #expect(toYellow.resolveKey == "849")
    }

    @Test func aRegionalLineIsLeftAlone() throws {
        var raichu = EvolutionCandidate(toSpeciesID: 26, toSpeciesName: "raichu", requiredLevel: 30,
                                        originalTrigger: "use-item", wasConverted: true)
        raichu.regionalFormName = "raichu-alola"
        for pikachu in Self.toxels.prefix(100) {
            let rolled = try #require(EvolutionService.rolledForms([raichu], pokemon: pikachu).first)
            let alolan = RegionalForms.evolvesRegionally(pokemon: pikachu, into: "raichu-alola")
            #expect(rolled.toFormName == (alolan ? "raichu-alola" : nil))
        }
    }

    @Test func wildToxtricityRollsToo() {
        #expect(HiddenForms.wildForm(speciesID: 849, roll: 0.1) == "toxtricity-low-key")
        #expect(HiddenForms.wildForm(speciesID: 849, roll: 0.9) == nil)
        #expect(HiddenForms.isForm("toxtricity-low-key", of: 849))
        #expect(!HiddenForms.isForm("toxtricity-low-key", of: 848))
    }
}
