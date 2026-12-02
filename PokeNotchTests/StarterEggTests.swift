//
//  StarterEggTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

struct StarterEggRuleTests {
    @Test func everyRegionHasItsThreeStarters() {
        for region in GymRegion.allCases {
            let options = StarterEggs.options(region)
            #expect(options.count == 3, "\(region)")
            #expect(options.map(StarterEggs.type) == ["grass", "fire", "water"])
            #expect(options.allSatisfy { PokedexRegion.region(of: $0.speciesID)?.rawValue == region.rawValue })
            #expect(StarterEggs.region(id: StarterEggs.id(region)) == region)
            #expect(GymCatalog.gym(id: StarterEggs.id(region)) == nil)
            #expect(LeagueCatalog.league(id: StarterEggs.id(region)) == nil)
        }
        #expect(StarterEggs.options(.kanto).map(\.name) == ["Bulbasaur", "Charmander", "Squirtle"])
        #expect(StarterEggs.options(.galar).map(\.name) == ["Grookey", "Scorbunny", "Sobble"])
        #expect(StarterEggs.professor(.kanto) == "Professor Oak")
    }

    @Test func itTakesAllEightBadgesOfTheSameRegion() {
        let kanto = Set(GymCatalog.gyms(in: .kanto).map(\.id))
        #expect(StarterEggs.isWaiting(.kanto, badges: kanto, given: []))
        #expect(!StarterEggs.isWaiting(.kanto, badges: kanto.subtracting(["kanto-giovanni"]), given: []))
        #expect(!StarterEggs.isWaiting(.kanto, badges: kanto, given: ["kanto"]))
        #expect(!StarterEggs.isWaiting(.johto, badges: kanto, given: []))
    }
}

@MainActor
struct StarterEggStoreTests {
    private let kanto = Set(GymCatalog.gyms(in: .kanto).map(\.id))

    @Test func youTakeOnePerRegion() throws {
        let (store, _) = try makeStore()
        let options = StarterEggs.options(.kanto)
        #expect(!store.takeStarterEgg(.kanto, options[1]))
        #expect(store.nextStarterEgg == nil)

        store.extras.update { $0.badges = kanto }
        #expect(store.nextStarterEgg == .kanto)
        // Another region's starter isn't on offer.
        #expect(!store.takeStarterEgg(.kanto, StarterEggs.options(.johto)[0]))
        #expect(store.takeStarterEgg(.kanto, options[1]))
        #expect(store.nursery.eggs.map(\.speciesID) == [4])
        #expect(store.nursery.eggs.first?.origin == "starter")
        #expect(!store.starterEggWaiting(.kanto))
        #expect(!store.takeStarterEgg(.kanto, options[0]))
        #expect(store.nursery.eggs.count == 1)
    }

    @Test func withThreeEggsItWaitsForYou() throws {
        let (store, _) = try makeStore()
        store.extras.update { $0.badges = kanto }
        for _ in 0..<BreedingRules.maxEggs { store.giveEgg(species: 25, origin: "mystery") }
        #expect(store.starterEggBlockReason != nil)
        #expect(store.nextStarterEgg == nil)
        #expect(!store.takeStarterEgg(.kanto, StarterEggs.options(.kanto)[0]))
        #expect(store.starterEggWaiting(.kanto))
        store.extras.update { $0.nursery.eggs.removeLast() }
        #expect(store.takeStarterEgg(.kanto, StarterEggs.options(.kanto)[0]))
        #expect(store.nursery.eggs.count == BreedingRules.maxEggs)
    }

    @Test func savedAndGoneWithANewGame() throws {
        var state = GameExtrasState()
        state.starterEggs = ["kanto"]
        let again = try JSONDecoder().decode(GameExtrasState.self, from: JSONEncoder().encode(state))
        #expect(again.starterEggs == ["kanto"])
        #expect(state.newGame().starterEggs.isEmpty)
        #expect(try JSONDecoder().decode(GameExtrasState.self, from: Data("{}".utf8)).starterEggs.isEmpty)
    }
}
