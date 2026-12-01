//
//  RegionalFormsTests.swift
//  PokeNotchTests
//
//  Regional forms: slug parsing, encounter roll, names, form-aware evolution
//  (trimmed real PokéAPI chains), and the services end to end over a stubbed
//  PokéAPI — never the network, never the real save.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

private enum RegionalFixtures {
    // Trimmed from the live PokéAPI (2026-11): only the fields PokeNotch reads.
    static let vulpixChain = """
    {"id":15,"chain":{"is_baby":false,"species":{"name":"vulpix","url":"/pokemon-species/37/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"ninetales","url":"/pokemon-species/38/"},"evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"fire-stone","url":""}},{"trigger":{"name":"use-item","url":""},"item":{"name":"ice-stone","url":""},"required_pokemon_form":{"name":"vulpix-alola","url":""},"evolved_pokemon_form":{"name":"ninetales-alola","url":""}}],"evolves_to":[]}]}}
    """

    static let meowthChain = """
    {"id":22,"chain":{"is_baby":false,"species":{"name":"meowth","url":"/pokemon-species/52/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"persian","url":"/pokemon-species/53/"},"evolution_details":[{"min_level":28,"trigger":{"name":"level-up","url":""}},{"min_happiness":160,"trigger":{"name":"level-up","url":""},"required_pokemon_form":{"name":"meowth-alola","url":""},"evolved_pokemon_form":{"name":"persian-alola","url":""}}],"evolves_to":[]},{"is_baby":false,"species":{"name":"perrserker","url":"/pokemon-species/863/"},"evolution_details":[{"min_level":28,"trigger":{"name":"level-up","url":""},"required_pokemon_form":{"name":"meowth-galar","url":""}}],"evolves_to":[]}]}}
    """

    static let wooperChain = """
    {"id":96,"chain":{"is_baby":false,"species":{"name":"wooper","url":"/pokemon-species/194/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"quagsire","url":"/pokemon-species/195/"},"evolution_details":[{"min_level":20,"trigger":{"name":"level-up","url":""}}],"evolves_to":[]},{"is_baby":false,"species":{"name":"clodsire","url":"/pokemon-species/980/"},"evolution_details":[{"min_level":20,"trigger":{"name":"level-up","url":""},"required_pokemon_form":{"name":"wooper-paldea","url":""}}],"evolves_to":[]}]}}
    """

    /// Pikachu → Raichu, plus the Alola-only path into Alolan Raichu (`region`).
    static let pikachuChain = """
    {"id":10,"chain":{"is_baby":true,"species":{"name":"pichu","url":"/pokemon-species/172/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"pikachu","url":"/pokemon-species/25/"},"evolution_details":[{"min_happiness":220,"trigger":{"name":"level-up","url":""}}],"evolves_to":[{"is_baby":false,"species":{"name":"raichu","url":"/pokemon-species/26/"},"evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"thunder-stone","url":""},"required_pokemon_form":{"name":"pikachu","url":""}},{"trigger":{"name":"use-item","url":""},"item":{"name":"thunder-stone","url":""},"required_pokemon_form":{"name":"pikachu","url":""},"evolved_pokemon_form":{"name":"raichu-alola","url":""},"region":{"name":"alola","url":""}}],"evolves_to":[]}]}]}}
    """

    static let slowpokeChain = """
    {"id":33,"chain":{"is_baby":false,"species":{"name":"slowpoke","url":"/pokemon-species/79/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"slowbro","url":"/pokemon-species/80/"},"evolution_details":[{"min_level":37,"trigger":{"name":"level-up","url":""}},{"trigger":{"name":"use-item","url":""},"item":{"name":"galarica-cuff","url":""},"required_pokemon_form":{"name":"slowpoke-galar","url":""},"evolved_pokemon_form":{"name":"slowbro-galar","url":""}}],"evolves_to":[]},{"is_baby":false,"species":{"name":"slowking","url":"/pokemon-species/199/"},"evolution_details":[{"trigger":{"name":"trade","url":""},"held_item":{"name":"kings-rock","url":""}},{"trigger":{"name":"use-item","url":""},"item":{"name":"galarica-wreath","url":""},"required_pokemon_form":{"name":"slowpoke-galar","url":""},"evolved_pokemon_form":{"name":"slowking-galar","url":""}}],"evolves_to":[]}]}}
    """

    /// The Vulpix chain as cached before form support (no form fields at all).
    static let vulpixChainWithoutForms = """
    {"id":15,"chain":{"is_baby":false,"species":{"name":"vulpix","url":"/pokemon-species/37/"},"evolution_details":[],"evolves_to":[{"is_baby":false,"species":{"name":"ninetales","url":"/pokemon-species/38/"},"evolution_details":[{"trigger":{"name":"use-item","url":""},"item":{"name":"fire-stone","url":""}},{"trigger":{"name":"use-item","url":""},"item":{"name":"ice-stone","url":""}}],"evolves_to":[]}]}}
    """

    /// One JSON that decodes as both PokemonSpeciesDTO and PokemonSpeciesDetailsDTO.
    static func species(id: Int, slug: String, name: String, chain: Int, regional: (String, Int)?) -> String {
        var varieties = #"{"is_default":true,"pokemon":{"name":"\#(slug)","url":"/pokemon/\#(id)/"}}"#
        if let regional {
            varieties += #",{"is_default":false,"pokemon":{"name":"\#(regional.0)","url":"/pokemon/\#(regional.1)/"}}"#
        }
        return """
        {"id":\(id),"name":"\(slug)","is_legendary":false,"is_mythical":false,"is_baby":false,"capture_rate":190,
         "base_happiness":50,"hatch_counter":20,"egg_groups":[{"name":"ground","url":""}],"genera":[],
         "flavor_text_entries":[],"generation":{"name":"generation-i","url":""},
         "evolution_chain":{"url":"/evolution-chain/\(chain)/"},"evolves_from_species":null,
         "names":[{"name":"\(name)","language":{"name":"en","url":""}}],
         "varieties":[\(varieties)]}
        """
    }

    static func pokemon(id: Int, slug: String, types: [String], speciesSlug: String, speciesID: Int) -> String {
        let slots = types.enumerated()
            .map { #"{"slot":\#($0.offset + 1),"type":{"name":"\#($0.element)","url":""}}"# }
            .joined(separator: ",")
        return """
        {"id":\(id),"name":"\(slug)","base_experience":60,"height":6,"weight":99,
         "sprites":{"front_default":null,"front_shiny":null},"types":[\(slots)],
         "species":{"name":"\(speciesSlug)","url":"/pokemon-species/\(speciesID)/"}}
        """
    }

    static func type(_ name: String, pokemon: [String]) -> String {
        let entries = pokemon.map { #"{"pokemon":{"name":"\#($0)","url":"/pokemon/1/"}}"# }.joined(separator: ",")
        return #"{"name":"\#(name)","pokemon":[\#(entries)]}"#
    }

    /// A stubbed PokéAPI that knows the Vulpix line in both forms.
    static func vulpixRepository() -> PokemonRepository {
        let stub = StubTransport([
            "pokemon-species/37": species(id: 37, slug: "vulpix", name: "Vulpix", chain: 15, regional: ("vulpix-alola", 10103)),
            "pokemon-species/38": species(id: 38, slug: "ninetales", name: "Ninetales", chain: 15,
                                          regional: ("ninetales-alola", 10104)),
            "evolution-chain/15": vulpixChain,
            "pokemon/vulpix-alola": pokemon(id: 10103, slug: "vulpix-alola", types: ["ice"], speciesSlug: "vulpix", speciesID: 37),
            "pokemon/ninetales-alola": pokemon(id: 10104, slug: "ninetales-alola", types: ["ice", "fairy"],
                                               speciesSlug: "ninetales", speciesID: 38),
            "type/fire": type("fire", pokemon: ["vulpix", "ninetales"]),
            "type/ice": type("ice", pokemon: ["vulpix-alola", "ninetales-alola"]),
            "pokemon-species/25": species(id: 25, slug: "pikachu", name: "Pikachu", chain: 10, regional: nil),
            "pokemon-species/26": species(id: 26, slug: "raichu", name: "Raichu", chain: 10, regional: ("raichu-alola", 10100)),
            "evolution-chain/10": pikachuChain,
        ])
        let cache = PokeAPICache(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("pokenotch-regional-\(UUID().uuidString)", isDirectory: true))
        return PokemonRepository(api: PokeAPIClient(transport: stub, cache: cache), sprites: SpriteCache(transport: stub))
    }
}

private func graph(_ json: String) throws -> EvolutionGraph {
    EvolutionGraph(chain: try JSONDecoder().decode(EvolutionChainDTO.self, from: Data(json.utf8)))
}

// MARK: - Pure rules

struct RegionalFormRulesTests {
    @Test func regionFromSlug() {
        #expect(RegionalForms.region(ofForm: "vulpix-alola") == .alola)
        #expect(RegionalForms.region(ofForm: "meowth-galar") == .galar)
        #expect(RegionalForms.region(ofForm: "growlithe-hisui") == .hisui)
        #expect(RegionalForms.region(ofForm: "wooper-paldea") == .paldea)
        #expect(RegionalForms.region(ofForm: "mr-mime-galar") == .galar)
        #expect(RegionalForms.region(ofForm: "darmanitan-galar-standard") == .galar)
        #expect(RegionalForms.region(ofForm: "tauros-paldea-blaze-breed") == .paldea)
        // Default forms and look-alikes that aren't catchable regional forms.
        #expect(RegionalForms.region(ofForm: nil) == nil)
        #expect(RegionalForms.region(ofForm: "vulpix") == nil)
        #expect(RegionalForms.region(ofForm: "darmanitan-standard") == nil)
        #expect(RegionalForms.region(ofForm: "darmanitan-galar-zen") == nil)
        #expect(RegionalForms.region(ofForm: "raticate-totem-alola") == nil)
        #expect(RegionalForms.region(ofForm: "pikachu-alola-cap") == nil)
        #expect(RegionalForms.region(ofForm: "meowth-gmax") == nil)
        #expect(RegionalForms.region(ofForm: "basculin-white-striped") == nil)
    }

    @Test func regionalVarietiesOfASpecies() {
        #expect(RegionalForms.regionalVarieties(["meowth", "meowth-alola", "meowth-galar", "meowth-gmax"])
                == ["meowth-alola", "meowth-galar"])
        #expect(RegionalForms.regionalVarieties(["pikachu", "pikachu-alola-cap", "pikachu-gmax"]).isEmpty)
        #expect(RegionalForms.regionalVarieties(["darmanitan-standard", "darmanitan-zen",
                                                 "darmanitan-galar-standard", "darmanitan-galar-zen"])
                == ["darmanitan-galar-standard"])
        #expect(RegionalForms.regionalVarieties(["tauros", "tauros-paldea-combat-breed",
                                                 "tauros-paldea-blaze-breed", "tauros-paldea-aqua-breed"]).count == 3)
    }

    @Test func spawnRollPicksARegionalFormSometimes() {
        let meowth = ["meowth", "meowth-alola", "meowth-galar", "meowth-gmax"]
        // Under the chance: the pick roll chooses among the regional forms only.
        #expect(RegionalForms.spawnForm(varieties: meowth, roll: 0, pickRoll: 0) == "meowth-alola")
        #expect(RegionalForms.spawnForm(varieties: meowth, roll: 0.39, pickRoll: 0.99) == "meowth-galar")
        // At or above the chance: the default form.
        #expect(RegionalForms.spawnForm(varieties: meowth, roll: RegionalForms.spawnChance, pickRoll: 0) == nil)
        #expect(RegionalForms.spawnForm(varieties: meowth, roll: 0.99, pickRoll: 0) == nil)
        // Species without regional forms never change.
        #expect(RegionalForms.spawnForm(varieties: ["pikachu", "pikachu-alola-cap"], roll: 0, pickRoll: 0) == nil)
        #expect(RegionalForms.spawnForm(varieties: [], roll: 0, pickRoll: 0) == nil)
        #expect(RegionalForms.spawnChance >= 0.3 && RegionalForms.spawnChance <= 0.5)
    }

    @Test func displayNames() {
        #expect(RegionalForms.displayName(speciesName: "Vulpix", formName: "vulpix-alola") == "Alolan Vulpix")
        #expect(RegionalForms.displayName(speciesName: "Meowth", formName: "meowth-galar") == "Galarian Meowth")
        #expect(RegionalForms.displayName(speciesName: "Growlithe", formName: "growlithe-hisui") == "Hisuian Growlithe")
        #expect(RegionalForms.displayName(speciesName: "Wooper", formName: "wooper-paldea") == "Paldean Wooper")
        #expect(RegionalForms.displayName(speciesName: "Mr. Mime", formName: "mr-mime-galar") == "Galarian Mr. Mime")
        #expect(RegionalForms.displayName(speciesName: "Darmanitan", formName: "darmanitan-galar-standard")
                == "Galarian Darmanitan")
        #expect(RegionalForms.displayName(speciesName: "Vulpix", formName: "vulpix") == "Vulpix")
        #expect(RegionalForms.displayName(speciesName: "Vulpix", formName: nil) == "Vulpix")
        #expect(RegionalForms.displayName(speciesName: "Alolan Vulpix", formName: "vulpix-alola") == "Alolan Vulpix")
    }

    @Test func alternateFormIDs() {
        #expect(!RegionalForms.isAlternateForm(pokemonID: 37))
        #expect(!RegionalForms.isAlternateForm(pokemonID: 1025))
        #expect(RegionalForms.isAlternateForm(pokemonID: 10103))
    }
}

// MARK: - Form-aware evolution graph

struct RegionalEvolutionGraphTests {
    @Test func alolanVulpixEvolvesIntoAlolanNinetales() throws {
        let g = try graph(RegionalFixtures.vulpixChain)

        let normal = g.options(fromSpeciesID: 37, form: nil)
        #expect(normal.count == 1)
        #expect(normal.first?.toSpeciesID == 38)
        #expect(normal.first?.toFormName == nil)
        #expect(normal.first?.requiresItem == true)
        #expect(g.options(fromSpeciesID: 37) == normal)
        // The default form's own slug behaves like the default form.
        #expect(g.options(fromSpeciesID: 37, form: "vulpix") == normal)

        let alolan = g.options(fromSpeciesID: 37, form: "vulpix-alola")
        #expect(alolan.count == 1)
        #expect(alolan.first?.toSpeciesID == 38)
        #expect(alolan.first?.toFormName == "ninetales-alola")
        #expect(alolan.first?.requiresItem == true)
    }

    @Test func meowthLinesNeverCross() throws {
        let g = try graph(RegionalFixtures.meowthChain)

        // Kanto Meowth: Persian only (no Perrserker, never Alolan Persian).
        let kanto = g.options(fromSpeciesID: 52, form: nil)
        #expect(kanto.map(\.toSpeciesName) == ["persian"])
        #expect(kanto.first?.minLevel == 28)
        #expect(kanto.first?.toFormName == nil)

        // Alolan Meowth: Alolan Persian by friendship.
        let alolan = g.options(fromSpeciesID: 52, form: "meowth-alola")
        #expect(alolan.map(\.toSpeciesName) == ["persian"])
        #expect(alolan.first?.toFormName == "persian-alola")
        #expect(alolan.first?.minHappiness == 160)

        // Galarian Meowth: Perrserker only (a separate species, default form).
        let galarian = g.options(fromSpeciesID: 52, form: "meowth-galar")
        #expect(galarian.map(\.toSpeciesID) == [863])
        #expect(galarian.first?.toFormName == nil)
        #expect(galarian.first?.minLevel == 28)
    }

    @Test func paldeanWooperBecomesClodsire() throws {
        let g = try graph(RegionalFixtures.wooperChain)
        #expect(g.options(fromSpeciesID: 194, form: nil).map(\.toSpeciesName) == ["quagsire"])
        let paldean = g.options(fromSpeciesID: 194, form: "wooper-paldea")
        #expect(paldean.map(\.toSpeciesName) == ["clodsire"])
        #expect(paldean.first?.minLevel == 20)
        #expect(paldean.first?.toFormName == nil)
    }

    @Test func regionOnlyPathsBecomeAChance() throws {
        let g = try graph(RegionalFixtures.pikachuChain)
        // Pikachu → Raichu; Alolan Raichu (evolving in Alola) is offered as a chance.
        let raichu = g.options(fromSpeciesID: 25, form: nil)
        #expect(raichu.count == 1)
        #expect(raichu.first?.toFormName == nil)
        #expect(raichu.first?.regionalFormName == "raichu-alola")
        #expect(raichu.first?.requiresItem == true)
        // Lines without such a path offer nothing.
        #expect(try graph(RegionalFixtures.vulpixChain).options(fromSpeciesID: 37, form: nil).first?.regionalFormName == nil)
    }

    @Test func theRegionalEvolutionRollIsFixedPerPokemon() {
        let id = UUID()
        let first = RegionalForms.roll(id: id, salt: "raichu-alola")
        #expect(RegionalForms.roll(id: id, salt: "raichu-alola") == first)
        #expect((0..<1).contains(first))
        // About 40% of Pikachu become Alolan Raichu.
        let hits = (0..<4000).filter { _ in RegionalForms.evolvesRegionally(pokemon: UUID(), into: "raichu-alola") }.count
        #expect((1400...1800).contains(hits))
    }

    @Test func galarianSlowpokeBranchesIntoGalarianForms() throws {
        let g = try graph(RegionalFixtures.slowpokeChain)
        let normal = g.options(fromSpeciesID: 79, form: nil)
        #expect(Set(normal.map(\.toSpeciesName)) == ["slowbro", "slowking"])
        #expect(normal.allSatisfy { $0.toFormName == nil })
        #expect(normal.first { $0.toSpeciesName == "slowbro" }?.minLevel == 37)

        let galarian = g.options(fromSpeciesID: 79, form: "slowpoke-galar")
        #expect(Set(galarian.compactMap(\.toFormName)) == ["slowbro-galar", "slowking-galar"])
        #expect(galarian.allSatisfy { $0.requiresItem })
    }

    @Test func chainsWithoutFormDataKeepRegionalFormsPut() throws {
        // An old cached chain: default forms evolve as always, regional forms
        // find no path rather than sliding into the default line.
        let g = try graph(RegionalFixtures.vulpixChainWithoutForms)
        #expect(g.options(fromSpeciesID: 37, form: nil).count == 1)
        #expect(g.options(fromSpeciesID: 37, form: "vulpix-alola").isEmpty)

        // A child listed without any details still evolves the default form
        // (synthesized level, as before) — but not a regional form.
        let bare = try graph("""
        {"id":1,"chain":{"is_baby":false,"species":{"name":"grimer","url":"/pokemon-species/88/"},"evolution_details":[],
         "evolves_to":[{"is_baby":false,"species":{"name":"muk","url":"/pokemon-species/89/"},"evolution_details":[],"evolves_to":[]}]}}
        """)
        #expect(bare.options(fromSpeciesID: 88, form: nil).map(\.toSpeciesID) == [89])
        #expect(bare.options(fromSpeciesID: 88, form: "grimer-alola").isEmpty)
    }

    @Test func candidateNamesAndResolveKeys() {
        let alolan = EvolutionCandidate(toSpeciesID: 38, toSpeciesName: "ninetales", requiredLevel: 30,
                                        originalTrigger: "item", wasConverted: true, toFormName: "ninetales-alola")
        #expect(alolan.displayName == "Alolan Ninetales")
        #expect(alolan.resolveKey == "ninetales-alola")

        let kanto = EvolutionCandidate(toSpeciesID: 38, toSpeciesName: "ninetales", requiredLevel: 30,
                                       originalTrigger: "item", wasConverted: true)
        #expect(kanto.displayName == "Ninetales")
        #expect(kanto.resolveKey == "38")
    }
}

// MARK: - Services over a stubbed PokéAPI

@MainActor
struct RegionalFormServiceTests {
    @Test func resolvingARegionalFormNamesItAfterItsRegion() async throws {
        let repository = RegionalFixtures.vulpixRepository()
        let resolved = try await repository.resolve(idOrName: "vulpix-alola")
        #expect(resolved.pokemonID == 10103)
        #expect(resolved.speciesID == 37)
        #expect(resolved.name == "Alolan Vulpix")
        #expect(resolved.types == ["ice"])
        #expect(resolved.evolutionChainID == 15)
        #expect(await repository.regionalVarieties(speciesID: 37) == ["vulpix-alola"])
        #expect(await repository.formName(pokemonID: 10103, speciesID: 37) == "vulpix-alola")
    }

    @Test func alolanVulpixEvolvesIntoAlolanNinetales() async throws {
        let (store, context) = try makeStore()
        defer { withExtendedLifetime(store) {} }
        let repository = RegionalFixtures.vulpixRepository()
        let service = EvolutionService(repository: repository)
        let mon = OwnedPokemon(pokemonID: 10103, speciesID: 37, name: "Alolan Vulpix", level: 30, types: ["ice"])
        context.insert(mon)

        let eligible = await service.eligibleCandidates(for: mon)
        #expect(eligible.count == 1)
        let candidate = try #require(eligible.first)
        #expect(candidate.toFormName == "ninetales-alola")
        #expect(candidate.displayName == "Alolan Ninetales")

        #expect(await service.evolve(mon, to: candidate, in: context))
        #expect(mon.pokemonID == 10104)
        #expect(mon.speciesID == 38)
        #expect(mon.name == "Alolan Ninetales")
        #expect(mon.types == ["ice", "fairy"])
        #expect(mon.currentEvolutionStage == 1)
    }

    @Test func somePikachuBecomeAlolanRaichu() async throws {
        let service = EvolutionService(repository: RegionalFixtures.vulpixRepository())
        func pikachu(regional: Bool) -> OwnedPokemon {
            var mon: OwnedPokemon
            repeat {
                mon = OwnedPokemon(pokemonID: 25, speciesID: 25, name: "Pikachu", level: 40, types: ["electric"])
            } while RegionalForms.evolvesRegionally(pokemon: mon.uuid, into: "raichu-alola") != regional
            return mon
        }
        let alolan = await service.candidates(for: pikachu(regional: true))
        #expect(alolan.first?.toFormName == "raichu-alola" && alolan.first?.displayName == "Alolan Raichu")
        #expect(alolan.first?.resolveKey == "raichu-alola")
        let kanto = await service.candidates(for: pikachu(regional: false))
        #expect(kanto.first?.toFormName == nil && kanto.first?.displayName == "Raichu")
    }

    @Test func kantoVulpixStaysOnTheKantoLine() async throws {
        let service = EvolutionService(repository: RegionalFixtures.vulpixRepository())
        let mon = OwnedPokemon(pokemonID: 37, speciesID: 37, name: "Vulpix", level: 30, types: ["fire"])
        let candidates = await service.candidates(for: mon)
        #expect(candidates.map(\.toSpeciesID) == [38])
        #expect(candidates.first?.toFormName == nil)
        #expect(candidates.first?.resolveKey == "38")
    }

    @Test func unknownRegionalFormNeverEvolvesDownTheDefaultLine() async {
        // Offline (nothing cached): the form can't be identified, so no evolution.
        let empty = PokemonRepository(
            api: PokeAPIClient(transport: StubTransport([:]), cache: PokeAPICache(directory: FileManager.default
                .temporaryDirectory.appendingPathComponent("pokenotch-regional-\(UUID().uuidString)", isDirectory: true))),
            sprites: SpriteCache(transport: StubTransport([:])))
        let service = EvolutionService(repository: empty)
        let mon = OwnedPokemon(pokemonID: 10103, speciesID: 37, name: "Alolan Vulpix", level: 50, types: ["ice"])
        #expect(await service.candidates(for: mon).isEmpty)
    }

    @Test func encounterRollRespectsThemesAndEvents() async {
        let encounters = EncounterService(repository: RegionalFixtures.vulpixRepository())
        // Featured event species keep their listed form; a Fire draw can't turn Alolan (Ice).
        for _ in 0..<20 {
            #expect(await encounters.regionalForm(speciesID: 37, filter: .keepDefault) == nil)
            #expect(await encounters.regionalForm(speciesID: 37, filter: .type("fire")) == nil)
        }
        // Free and Ice draws sometimes bring the Alolan form, never anything else.
        var free: Set<String?> = [], ice: Set<String?> = []
        for _ in 0..<200 {
            free.insert(await encounters.regionalForm(speciesID: 37))
            ice.insert(await encounters.regionalForm(speciesID: 37, filter: .type("ice")))
        }
        #expect(free == [nil, "vulpix-alola"])
        #expect(ice == [nil, "vulpix-alola"])
        // Species unknown to the stub (offline) stay default.
        #expect(await encounters.regionalForm(speciesID: 52) == nil)
    }

    @Test func regionalFormsCannotMegaEvolve() throws {
        let (game, context) = try makeStore()
        let mega = MegaForm(formName: "slowbro-mega", pokemonID: 10071, displayName: "Mega Slowbro",
                            types: ["water", "psychic"], stats: .fallback, spritePath: nil, shinySpritePath: nil,
                            stoneName: "Slowbronite", stoneSlug: "slowbronite")
        game.extras.update { $0.mega.forms[80] = [mega] }

        let kanto = OwnedPokemon(pokemonID: 80, speciesID: 80, name: "Slowbro", types: ["water", "psychic"])
        let galarian = OwnedPokemon(pokemonID: 10165, speciesID: 80, name: "Galarian Slowbro", types: ["poison", "psychic"])
        context.insert(kanto)
        context.insert(galarian)

        #expect(game.megaForms(of: kanto) == [mega])
        #expect(game.megaForms(of: galarian).isEmpty)
    }
}
