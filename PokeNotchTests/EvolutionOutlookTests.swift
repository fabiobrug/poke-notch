//
//  EvolutionOutlookTests.swift
//  PokeNotchTests
//
//  The evolution screen says what else a Pokémon could become if you wait.
//

import Testing
@testable import PokeNotch

struct EvolutionOutlookTests {
    private func evolution(_ name: String, id: Int, level: Int = 1, affection: Int? = nil,
                           time: String? = nil, form: String? = nil) -> EvolutionCandidate {
        EvolutionCandidate(toSpeciesID: id, toSpeciesName: name, requiredLevel: level, originalTrigger: nil,
                           wasConverted: true, minAffection: affection, timeOfDay: time, toFormName: form)
    }

    private func outlook(_ candidates: [EvolutionCandidate], level: Int, affection: Int = 50,
                         time: TimeOfDay = .day) -> EvolutionOutlook {
        EvolutionOutlook(candidates, level: level, affection: affection, timeOfDay: time)
    }

    private var scyther: [EvolutionCandidate] {
        [evolution("scizor", id: 212, level: 36), evolution("kleavor", id: 900, level: 30)]
    }

    private var eevee: [EvolutionCandidate] {
        [evolution("vaporeon", id: 134, level: 30), evolution("jolteon", id: 135, level: 30),
         evolution("flareon", id: 136, level: 30), evolution("espeon", id: 196, affection: 160, time: "day"),
         evolution("umbreon", id: 197, affection: 160, time: "night"), evolution("leafeon", id: 470, level: 40),
         evolution("glaceon", id: 471, level: 40), evolution("sylveon", id: 700, affection: 160)]
    }

    @Test func scytherIsToldAboutScizor() {
        let o = outlook(scyther, level: 30)
        #expect(o.ready.map(\.toSpeciesName) == ["kleavor"])
        #expect(o.wait == "Scizor at Lv 36")
    }

    @Test func onceBothAreReadyThereIsNothingToWaitFor() {
        let o = outlook(scyther, level: 36)
        #expect(o.ready.map(\.toSpeciesName) == ["scizor", "kleavor"])
        #expect(o.wait == nil)
    }

    @Test func evolutionsWithTheSameRuleShareOneLine() {
        #expect(outlook(eevee, level: 12, affection: 160).wait
            == "Umbreon at night · Vaporeon, Jolteon or Flareon at Lv 30 · Leafeon or Glaceon at Lv 40")
    }

    @Test func onlyWhatIsStillMissingIsListed() {
        #expect(outlook(eevee, level: 40, affection: 160).wait == "Umbreon at night")
        #expect(outlook(eevee, level: 40, affection: 160, time: .night).wait == "Espeon by day")
        #expect(outlook(eevee, level: 40, affection: 159, time: .night).wait
            == "Espeon by day with friendship 160 · Umbreon or Sylveon with friendship 160")
    }

    @Test func aRegionalFormKeepsItsName() {
        let o = outlook([evolution("slowbro", id: 80, level: 30),
                         evolution("slowking", id: 199, level: 36, form: "slowking-galar")], level: 30)
        #expect(o.wait == "Galarian Slowking at Lv 36")
    }

    @Test func oneEvolutionOrNoneHasNothingToWaitFor() {
        #expect(outlook([evolution("raichu", id: 26, level: 30)], level: 30).wait == nil)
        #expect(outlook([], level: 30) == EvolutionOutlook())
    }
}
