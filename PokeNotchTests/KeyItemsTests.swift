//
//  KeyItemsTests.swift
//  PokeNotchTests
//
//  The Bag: where Key Items come from, what they do, and that a fused Pokémon is
//  never lost.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

// MARK: - Catalog

struct KeyItemCatalogTests {
    @Test func everyFormComesFromAnItemInTheBag() {
        for form in ItemForms.all {
            #expect(KeyItems.item(form.item) != nil, "\(form.id)")
            #expect(form.sharesID == !RegionalForms.isAlternateForm(pokemonID: form.pokemonID), "\(form.id)")
        }
        #expect(Set(ItemForms.all.map(\.id)).count == ItemForms.all.count)
        let ids = ItemForms.all.filter { !$0.sharesID }.map(\.pokemonID)
        #expect(Set(ids).count == ids.count)
    }

    @Test func everyItemDoesSomething() {
        for item in KeyItems.all where item.id != KeyItems.lightStone {
            #expect(!ItemForms.users(of: item.id).isEmpty, "\(item.id)")
            #expect(!item.hint.isEmpty && !item.text.isEmpty)
        }
        #expect(ItemForms.users(of: "red-nectar") == [741])
        #expect(ItemForms.users(of: "reveal-glass") == [641, 642, 645, 905])
    }

    @Test func everyUserCanBeFoundInTheGame() {
        let pool = PokemonPool(maxGeneration: 9)
        let wild = Set(pool.allowed + pool.legendary)
        #expect(ItemForms.species.isSubset(of: wild))
        #expect(Set(ItemForms.all.compactMap(\.partner)).isSubset(of: wild))
    }

    @Test func everySourceExists() {
        for item in KeyItems.all {
            switch item.source {
            case .gym(let id): #expect(GymCatalog.gym(id: id) != nil, "\(item.id)")
            case .title(let region, _): #expect(LeagueCatalog.league(for: region) != nil, "\(item.id)")
            case .trainers(let classes):
                for id in classes { #expect(TrainerCatalog.classes.contains { $0.id == id }, "\(id)") }
            case .raid(let species): #expect(SpecialRaid.all.contains { $0.speciesID == species })
            case .badges, .tower, .plates: break
            }
        }
        // Every Plate has a Gym Leader to give it.
        #expect(Set(KeyItems.plateNames.keys).isSubset(of: Set(GymCatalog.all.map(\.type))))
        #expect(Set(KeyItems.plateNames.keys) == Set(TypeChart.allTypes).subtracting(["normal"]))
    }

    @Test func choicesFollowTheGames() {
        let black = ItemForms.form(pokemonID: 10022)
        #expect(ItemForms.choices(item: "dna-splicers", species: 646, current: nil).compactMap { $0?.id }
                == ["kyurem-black", "kyurem-white"])
        // Fused: only separating, and only with the same item.
        #expect(ItemForms.choices(item: "dna-splicers", species: 646, current: black) == [nil])
        #expect(ItemForms.choices(item: "n-solarizer", species: 800, current: ItemForms.form(pokemonID: 10156)).isEmpty)
        #expect(ItemForms.choices(item: "gracidea", species: 492, current: ItemForms.form(pokemonID: 10006)) == [nil])
        #expect(ItemForms.choices(item: "rotom-catalog", species: 479, current: ItemForms.form(pokemonID: 10008)).count == 5)
        #expect(ItemForms.choices(item: "dna-splicers", species: 25, current: nil).isEmpty)
    }

    @Test func nectarsGoOneWay() {
        let pomPom = ItemForms.form(pokemonID: 10123)
        #expect(ItemForms.choices(item: "red-nectar", species: 741, current: nil).isEmpty)
        #expect(ItemForms.choices(item: "red-nectar", species: 741, current: pomPom) == [nil])
        #expect(ItemForms.choices(item: "yellow-nectar", species: 741, current: pomPom).isEmpty)
        #expect(ItemForms.choices(item: "pink-nectar", species: 741, current: pomPom).map { $0?.id } == ["oricorio-pau"])
    }

    @Test func platesOnlyOfTheTypesYouHave() {
        let choices = ItemForms.choices(item: "plates", species: 493, current: nil, types: ["fire", "rock"])
        #expect(Set(choices.compactMap { $0?.type }) == ["fire", "rock"])
        #expect(ItemForms.choices(item: "memories", species: 773, current: nil, types: []).count == 17)
    }

    @Test func spriteNames() throws {
        #expect(ItemForms.spriteName(try #require(ItemForms.form(id: "arceus-fire"))) == "493-fire")
        #expect(ItemForms.spriteName(try #require(ItemForms.form(id: "genesect-burn"))) == "649-burn")
        #expect(RealSize.pokemonID(fromSpritePath: "/x/Sprites/normal/493-fire.png") == 493)
        #expect(BackSpriteArt.key(forFrontPath: "/x/normal/493-fire.png")?.id == "493-fire")
        #expect(BackSpriteArt.key(forFrontPath: "/x/shiny/10022.png")?.shiny == true)
        #expect(BackSpriteArt.key(forFrontPath: "/x/normal/n.png") == nil)
    }
}

// MARK: - Where items come from

struct BagProgressTests {
    private func found(_ progress: BagProgress) -> Set<String> { Set(progress.newItems(have: []).map(\.id)) }

    @Test func nothingAtTheStart() { #expect(found(BagProgress()).isEmpty) }

    @Test func badgesAndGyms() {
        var p = BagProgress()
        p.badges = ["sinnoh-gardenia"]
        #expect(found(p) == ["gracidea", "plates"])
        #expect(p.plateTypes == ["grass"])
        p.badges = Set(GymCatalog.gyms(in: .unova).map(\.id))
        #expect(found(p).contains("reveal-glass"))
        p.badges.removeFirst()
        #expect(!found(p).contains("reveal-glass"))
    }

    @Test func titlesAndDefenses() {
        var p = BagProgress()
        p.champions = ["sinnoh"]
        p.titles = ["sinnoh": 1]
        #expect(found(p) == ["griseous-core"])
        p.titles["sinnoh"] = 2
        #expect(found(p) == ["griseous-core", "adamant-crystal"])
        p.titles["sinnoh"] = 3
        #expect(found(p) == ["griseous-core", "adamant-crystal", "lustrous-globe"])
        // Champions from before the Hall of Fame was kept.
        p.champions = ["hoenn"]
        p.titles = [:]
        #expect(found(p) == ["meteorite"])
    }

    @Test func raidsNeedTheCatchToo() {
        var p = BagProgress()
        p.raidsWon = [646]
        #expect(found(p).isEmpty)
        p.caught = [646]
        #expect(found(p) == ["dna-splicers"])
        p.raidsWon = []
        #expect(found(p).isEmpty)
    }

    @Test func theTower() {
        var p = BagProgress()
        p.towerBest = 7
        #expect(found(p) == ["memories"])
        p.towerBest = 14
        #expect(found(p) == ["memories", "prison-bottle"])
    }

    @Test func gifts() {
        #expect(BagProgress.gift(from: "scientist", have: [], chanceRoll: 0.1, pickRoll: 0)?.id == "burn-drive")
        #expect(BagProgress.gift(from: "scientist", have: [], chanceRoll: 0.1, pickRoll: 0.999)?.id == "shock-drive")
        #expect(BagProgress.gift(from: "scientist", have: [], chanceRoll: 0.9, pickRoll: 0) == nil)
        #expect(BagProgress.gift(from: "hiker", have: [], chanceRoll: 0, pickRoll: 0) == nil)
        let all = Set(KeyItems.all.map(\.id))
        #expect(BagProgress.gift(from: "lass", have: all, chanceRoll: 0, pickRoll: 0) == nil)
        #expect(BagProgress.gift(from: "lass", have: all.subtracting(["pink-nectar"]), chanceRoll: 0, pickRoll: 0.5)?.id == "pink-nectar")
    }

    @Test func specialRaidsOpenWithTheOtherHalf() {
        #expect(SpecialRaid.open(owned: [], items: []).isEmpty)
        #expect(SpecialRaid.open(owned: [644], items: []).map(\.speciesID) == [646])
        #expect(SpecialRaid.open(owned: [644, 646], items: []).map(\.speciesID) == [646])
        #expect(SpecialRaid.open(owned: [644, 646], items: ["dna-splicers"]).isEmpty)
        #expect(SpecialRaid.open(owned: [792, 896], items: []).map(\.speciesID) == [800, 898])
    }

    @Test func aDayOfWork() {
        #expect(!LightStoneRules.counts(characters: 999, commits: 0))
        #expect(LightStoneRules.counts(characters: 1_000, commits: 0))
        #expect(LightStoneRules.counts(characters: 0, commits: 1))
    }
}

// MARK: - Saves

struct BagStateTests {
    @Test func oldSavesOpen() throws {
        let state = try JSONDecoder().decode(GameExtrasState.self, from: Data(#"{"candy":5}"#.utf8))
        #expect(state.bag == BagState())
        #expect(state.candy == 5)
    }

    @Test func roundTripAndBrokenFields() throws {
        var state = GameExtrasState()
        state.bag.items["gracidea"] = Date(timeIntervalSince1970: 1_000)
        state.bag.fusions = ["a": "b"]
        state.bag.forms = ["c": "arceus-fire"]
        state.bag.raidsWon = [646]
        let back = try JSONDecoder().decode(GameExtrasState.self, from: JSONEncoder().encode(state))
        #expect(back.bag == state.bag)
        let odd = try JSONDecoder().decode(BagState.self, from: Data(#"{"fusions":3,"used":["x"]}"#.utf8))
        #expect(odd.fusions.isEmpty)
        #expect(odd.used == ["x"])
    }

    @Test func aPokemonIsOnlyAwayWhileItsHostIsFused() {
        var bag = BagState()
        bag.fusions = ["kyurem": "zekrom"]
        #expect(bag.stored(hosts: ["kyurem": 10022, "zekrom": 644]) == ["zekrom"])
        #expect(bag.stored(hosts: ["kyurem": 646, "zekrom": 644]).isEmpty)
        #expect(bag.stored(hosts: ["zekrom": 644]).isEmpty)
        #expect(bag.stored(hosts: ["kyurem": 10008, "zekrom": 644]).isEmpty)
        bag.fusions = ["kyurem": "kyurem"]
        #expect(bag.stored(hosts: ["kyurem": 10022]).isEmpty)
    }

    @Test func aNewGameHasAnEmptyBag() {
        var state = GameExtrasState()
        state.bag.items["gracidea"] = Date()
        #expect(state.newGame().bag == BagState())
    }
}

// MARK: - Moves

struct FormMoveTests {
    @Test func movesTakeThePokemonsType() throws {
        let judgment = try #require(MoveCatalog.move("judgment"))
        #expect(FormMoves.adapt(judgment, pokemonID: 493, types: ["fire"]).type == "fire")
        let cudgel = try #require(MoveCatalog.move("ivy-cudgel"))
        #expect(FormMoves.adapt(cudgel, pokemonID: 10274, types: ["grass", "fire"]).type == "fire")
        #expect(FormMoves.adapt(cudgel, pokemonID: 1017, types: ["grass"]).type == "grass")
        let blast = try #require(MoveCatalog.move("techno-blast"))
        #expect(FormMoves.adapt(blast, pokemonID: 649, types: ["bug", "steel"],
                                form: ItemForms.form(id: "genesect-chill")).type == "ice")
        #expect(FormMoves.adapt(blast, pokemonID: 649, types: ["bug", "steel"]).type == "normal")
        let geyser = try #require(MoveCatalog.move("photon-geyser"))
        #expect(FormMoves.adapt(geyser, pokemonID: 10155, types: ["psychic", "steel"]).physical)
        #expect(!FormMoves.adapt(geyser, pokemonID: 10156, types: ["psychic", "ghost"]).physical)
        let tackle = try #require(MoveCatalog.move("tackle"))
        #expect(FormMoves.adapt(tackle, pokemonID: 493, types: ["fire"]) == tackle)
    }

    @Test func theSameTypeIsCountedAfterTheChange() {
        let learnset = [LearnEntry(move: "judgment", level: 1), LearnEntry(move: "tackle", level: 1)]
        let moves = MoveCatalog.moveset(learnset: learnset, level: 50, types: ["water"], chosen: ["judgment"],
                                        adapt: { FormMoves.adapt($0, pokemonID: 493, types: ["water"]) })
        #expect(moves.first?.id == "judgment")
        #expect(moves.first?.type == "water")
    }

    @Test func signatureMovesStayWithTheirPokemon() {
        for type in TypeChart.allTypes {
            for level in [5, 30, 80] {
                for move in MoveCatalog.fallback(types: [type], level: level) {
                    #expect(!["judgment", "fusion-flare", "fusion-bolt", "glacial-lance", "behemoth-blade", "moongeist-beam",
                              "astral-barrage", "sacred-sword", "lands-wrath", "techno-blast"].contains(move.id))
                }
            }
        }
        for moves in FormMoves.gained.values { for id in moves { #expect(MoveCatalog.move(id) != nil, "\(id)") } }
        #expect(MoveRules.data(for: "freeze-shock").special == .charge(semiInvulnerable: false, boost: nil))
    }
}

// MARK: - In play

@MainActor
struct BagInPlayTests {
    private static func species(_ name: String, _ id: Int) -> String {
        """
        {"id":\(id),"name":"\(name)","is_legendary":true,"is_mythical":false,"is_baby":false,"capture_rate":3,
         "base_happiness":0,"hatch_counter":120,"egg_groups":[],"genera":[],"flavor_text_entries":[],
         "generation":{"name":"generation-v","url":""},"evolution_chain":{"url":"/evolution-chain/\(id)/"},
         "evolves_from_species":null,"names":[{"name":"\(name.capitalized)","language":{"name":"en","url":""}}],"varieties":[]}
        """
    }

    private static func pokemon(_ name: String, _ id: Int, species: String, _ speciesID: Int, types: [String]) -> String {
        let list = types.enumerated().map { #"{"slot":\#($0 + 1),"type":{"name":"\#($1)","url":""}}"# }.joined(separator: ",")
        return """
        {"id":\(id),"name":"\(name)","base_experience":60,"height":30,"weight":3250,
         "sprites":{"front_default":"https://img/\(id)-front.png","front_shiny":"https://img/\(id)-shiny.png"},
         "types":[\(list)],"species":{"name":"\(species)","url":"/pokemon-species/\(speciesID)/"}}
        """
    }

    private static func repository(online: Bool = true) -> PokemonRepository {
        let stub = StubTransport(online ? [
            "pokemon-species/646": species("kyurem", 646),
            "pokemon-species/644": species("zekrom", 644),
            "pokemon-species/643": species("reshiram", 643),
            "pokemon-species/493": species("arceus", 493),
            "pokemon/646": pokemon("kyurem", 646, species: "kyurem", 646, types: ["dragon", "ice"]),
            "pokemon/643": pokemon("reshiram", 643, species: "reshiram", 643, types: ["dragon", "fire"]),
            "pokemon/493": pokemon("arceus", 493, species: "arceus", 493, types: ["normal"]),
            "pokemon/10022": pokemon("kyurem-black", 10022, species: "kyurem", 646, types: ["dragon", "ice"]),
            "pokemon/10023": pokemon("kyurem-white", 10023, species: "kyurem", 646, types: ["dragon", "ice"]),
            "img/": "png",
        ] : [:])
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pokenotch-bag-\(UUID().uuidString)", isDirectory: true)
        let cache = PokeAPICache(directory: folder.appendingPathComponent("api", isDirectory: true))
        return PokemonRepository(api: PokeAPIClient(transport: stub, cache: cache),
                                 sprites: SpriteCache(transport: stub, root: folder.appendingPathComponent("sprites", isDirectory: true)))
    }

    private func game(online: Bool = true, extras: GameExtrasStore? = nil, context: ModelContext? = nil) throws -> (GameStore, ModelContext) {
        let ctx: ModelContext
        if let context { ctx = context } else {
            ctx = ModelContext(try Persistence.makeContainer(inMemory: true))
            ctx.insert(GameSettings())
            ctx.insert(PlayerProgress())
            try ctx.save()
        }
        return (GameStore(context: ctx, repository: Self.repository(online: online), extras: extras ?? makeTestExtras(),
                          defaults: makeTestDefaults()), ctx)
    }

    private func give(_ store: GameStore, _ item: String) -> KeyItem {
        store.extras.update { $0.bag.items[item] = Date() }
        return KeyItems.item(item)!
    }

    /// A partner, a Kyurem and a Zekrom (in the team), and the DNA Splicers.
    private func dragons(online: Bool = true) throws -> (store: GameStore, ctx: ModelContext, kyurem: OwnedPokemon, zekrom: OwnedPokemon, item: KeyItem) {
        let (store, ctx) = try game(online: online)
        let partner = addMon(ctx, speciesID: 1)
        store.setActive(partner)
        let kyurem = addMon(ctx, level: 60, speciesID: 646, types: ["dragon", "ice"])
        let zekrom = addMon(ctx, level: 70, speciesID: 644, types: ["dragon", "electric"])
        zekrom.nickname = "Sparky"
        zekrom.isShiny = true
        zekrom.inTeam = true
        try ctx.save()
        return (store, ctx, kyurem, zekrom, give(store, "dna-splicers"))
    }

    private var black: ItemForm { ItemForms.form(id: "kyurem-black")! }

    @Test func fuseAndSeparate() async throws {
        let (store, ctx, kyurem, zekrom, item) = try dragons()
        #expect(store.itemUsers(item).map(\.uuid) == [kyurem.uuid])
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom))

        #expect(kyurem.pokemonID == 10022)
        #expect(kyurem.speciesID == 646)
        #expect(kyurem.name == "Black Kyurem")
        #expect(kyurem.level == 60)
        #expect(kyurem.spriteLocalPath?.hasSuffix("normal/10022.png") == true)
        #expect(!store.allOwned().contains { $0.uuid == zekrom.uuid })
        #expect(store.everyOwned().contains { $0.uuid == zekrom.uuid })
        #expect(!store.teamMembers().contains { $0.uuid == zekrom.uuid })
        #expect(store.fusedPartner(of: kyurem)?.uuid == zekrom.uuid)
        // It can't be released with Zekrom inside.
        #expect(!store.canTransfer(kyurem))

        #expect(await store.use(item, on: kyurem, form: nil))
        #expect(kyurem.pokemonID == 646)
        #expect(kyurem.name == "Kyurem")
        let back = try #require(store.allOwned().first { $0.uuid == zekrom.uuid })
        #expect(back.level == 70)
        #expect(back.displayName == "Sparky")
        #expect(back.isShiny)
        #expect(!back.inTeam)
        #expect(store.bag.fusions.isEmpty)
        #expect(store.canTransfer(kyurem))
        _ = ctx
    }

    @Test func needsTheRightPartner() async throws {
        let (store, ctx, kyurem, zekrom, item) = try dragons()
        let white = ItemForms.form(id: "kyurem-white")!
        // No Reshiram.
        #expect(store.formBlock(white, for: kyurem) == "You need Reshiram.")
        #expect(await store.use(item, on: kyurem, form: white, partner: zekrom) == false)
        // Zekrom is the partner in the notch.
        store.setActive(zekrom)
        #expect(store.formBlock(black, for: kyurem)?.contains("your partner") == true)
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom) == false)
        #expect(kyurem.pokemonID == 646)
        #expect(store.allOwned().count == 3)
        _ = ctx
    }

    @Test func oneFusionPerItem() async throws {
        let (store, ctx, kyurem, zekrom, item) = try dragons()
        let second = addMon(ctx, speciesID: 646)
        _ = addMon(ctx, speciesID: 644)
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom))
        #expect(store.formBlock(black, for: second)?.contains("separated first") == true)
        #expect(await store.use(item, on: second, form: black, partner: store.fusionPartners(for: black).first) == false)
    }

    @Test func offlineNothingChanges() async throws {
        let (store, _, kyurem, zekrom, item) = try dragons(online: false)
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom) == false)
        #expect(kyurem.pokemonID == 646)
        #expect(zekrom.inTeam)
        #expect(store.bag.fusions.isEmpty)
        #expect(store.allOwned().count == 3)
    }

    @Test func withoutTheItemNothingHappens() async throws {
        let (store, _, kyurem, zekrom, item) = try dragons()
        store.extras.update { $0.bag.items = [:] }
        #expect(store.formChoices(item, for: kyurem).isEmpty)
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom) == false)
    }

    @Test func aLostRecordBringsThePokemonBack() async throws {
        let (store, _, kyurem, zekrom, item) = try dragons()
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom))
        store.extras.update { $0.bag.fusions = [:] }
        #expect(store.allOwned().contains { $0.uuid == zekrom.uuid })
        // And Kyurem can still go back to being itself.
        #expect(await store.use(item, on: kyurem, form: nil))
        #expect(kyurem.pokemonID == 646)
    }

    @Test func backupsKeepTheOneInside() async throws {
        let (store, _, kyurem, zekrom, item) = try dragons()
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom))
        let archive = store.makeSaveArchive()
        #expect(archive.pokemon.count == 3)

        let (other, _) = try game()
        other.importSave(archive)
        #expect(other.allOwned().count == 2)
        #expect(other.everyOwned().count == 3)
        let host = try #require(other.allOwned().first { $0.speciesID == 646 })
        #expect(other.fusedPartner(of: host)?.displayName == "Sparky")
        #expect(await other.use(item, on: host, form: nil))
        #expect(other.allOwned().count == 3)

        // Importing again replaces everyone, the one inside included.
        other.importSave(archive)
        #expect(other.everyOwned().count == 3)
    }

    @Test func aNewGameStartsEmpty() async throws {
        let (store, _, kyurem, zekrom, item) = try dragons()
        #expect(await store.use(item, on: kyurem, form: black, partner: zekrom))
        #expect(store.resetAccount())
        #expect(store.everyOwned().isEmpty)
        #expect(store.bag == BagState())
    }

    @Test func arceusTakesAPlatesType() async throws {
        let (store, ctx) = try game()
        let arceus = addMon(ctx, level: 80, speciesID: 493, types: ["normal"])
        let item = give(store, "plates")
        #expect(store.formChoices(item, for: arceus).isEmpty)
        store.extras.update { $0.badges = ["kanto-blaine"] }
        let fire = ItemForms.form(id: "arceus-fire")!
        #expect(store.formChoices(item, for: arceus) == [fire])
        #expect(await store.use(item, on: arceus, form: fire))
        #expect(arceus.types == ["fire"])
        #expect(arceus.pokemonID == 493)
        #expect(arceus.spriteLocalPath?.hasSuffix("493-fire.png") == true)
        #expect(store.currentForm(of: arceus) == fire)
        #expect(await store.use(item, on: arceus, form: nil))
        #expect(arceus.types == ["normal"])
        #expect(arceus.spriteLocalPath?.hasSuffix("/493.png") == true)
        #expect(store.currentForm(of: arceus) == nil)
    }

    @Test func itemsArriveOnceAndAreNew() throws {
        let (store, _) = try game()
        store.extras.update { $0.badges = ["sinnoh-gardenia"] }
        #expect(Set(store.findKeyItems().map(\.id)) == ["gracidea", "plates"])
        #expect(store.findKeyItems().isEmpty)
        #expect(store.bag.unseen == ["gracidea", "plates"])
        store.markBagSeen("gracidea")
        #expect(store.bag.unseen == ["plates"])
        #expect(store.keyItems().count == 2)
        #expect(store.missingKeyItems().count == KeyItems.all.count - 2)
    }

    @Test func eachNewPlateIsTold() throws {
        let (store, _) = try game()
        store.extras.update { $0.badges = ["kanto-brock"] }
        #expect(store.keyItemPages(platesBefore: []) == ["You got the Stone Plate! It's in your Bag."])
        let before = store.plateTypes()
        store.extras.update { $0.badges.insert("kanto-misty") }
        #expect(store.keyItemPages(platesBefore: before) == ["You got the Splash Plate! It's in your Bag."])
        #expect(store.keyItemPages(platesBefore: store.plateTypes()).isEmpty)
    }

    @Test func threeDaysWakeReshiramOnce() async throws {
        let (store, ctx) = try game()
        let now = Date()
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -2, to: now)!)
        store.extras.update { $0.bag.items[KeyItems.lightStone] = start.addingTimeInterval(3_600) }
        #expect(store.lightStoneDays(now: now) == 0)
        // The day before it was found doesn't count.
        ctx.insert(DailyActivity(date: calendar.date(byAdding: .day, value: -1, to: start)!, characterCount: 9_000))
        ctx.insert(DailyActivity(date: start, characterCount: 1_200))
        ctx.insert(DailyActivity(date: calendar.date(byAdding: .day, value: 1, to: start)!, characterCount: 10, commitCount: 1))
        try ctx.save()
        #expect(store.lightStoneDays(now: now) == 2)
        await store.wakeReshiram(now: now)
        #expect(store.pendingEncounters().isEmpty)

        ctx.insert(DailyActivity(date: calendar.date(byAdding: .day, value: 2, to: start)!, characterCount: 5_000))
        try ctx.save()
        await store.wakeReshiram(now: now)
        await store.wakeReshiram(now: now)
        let encounters = store.pendingEncounters().filter { $0.speciesID == 643 }
        #expect(encounters.count == 1)
        #expect(store.isChampionPrize(encounters.first))
        #expect(store.keyItems().isEmpty)
    }

    @Test func aSpecialRaidIsItsOwnBoss() async throws {
        let (store, _, _, _, _) = try dragons()
        store.extras.update { $0.bag.items = [:] }
        #expect(store.specialRaids().map(\.speciesID) == [646])
        // Special raids are 5★: closed until you're a Champion somewhere.
        await store.startRaid(stars: SpecialRaid.stars, boss: 646)
        #expect(store.raid == nil)
        store.extras.update { $0.champions = ["unova"] }
        await store.startRaid(stars: SpecialRaid.stars, boss: 646)
        #expect(store.raid?.bossSpeciesID == 646)
        #expect(store.raid?.bossLevel == 65)
        #expect(store.raid?.stars == 5)
        store.extras.update { $0.raid?.status = .won }
        await store.claimRaid()
        #expect(store.bag.raidsWon == [646])
    }
}
