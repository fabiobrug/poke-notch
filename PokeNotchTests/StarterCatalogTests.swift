//
//  StarterCatalogTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct StarterCatalogTests {
    @Test func hasAllGenerationsPlusPartners() {
        // 9 generations * 3 + Pikachu + Eevee.
        #expect(StarterCatalog.all.count == 29)
        #expect(StarterCatalog.partners.map(\.id) == [25, 133])
    }

    @Test func idsAreUnique() {
        let ids = StarterCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func sectionsGroupedPartnersFirstThenGenerations() {
        let sections = StarterCatalog.sections
        #expect(sections.first?.title == "Partners")
        #expect(sections.first?.options.count == 2)
        // Gen I..IX each contribute a trio.
        let genSections = sections.dropFirst()
        #expect(genSections.count == 9)
        #expect(genSections.allSatisfy { $0.options.count == 3 })
    }

    @Test func lookupById() {
        #expect(StarterCatalog.option(id: 906)?.name == "Sprigatito")
        #expect(StarterCatalog.option(id: 9999) == nil)
    }
}
