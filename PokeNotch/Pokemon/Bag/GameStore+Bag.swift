//
//  GameStore+Bag.swift
//  PokeNotch
//
//  Key Items in play: finding them, fusing and separating, changing form, and the
//  Light Stone. A fused Pokémon is kept in the save untouched (allOwned hides it) and
//  comes back exactly as it went in. Rules live in KeyItems.swift and ItemForms.swift.
//

import Combine
import Foundation
import SwiftData
import os

extension GameStore {

    var bag: BagState { extras.state.bag }

    // MARK: - Setup / tick

    func setUpBag() {
        if !bag.movesChecked {
            // Saved move lists from before the forms' moves existed: look them up again.
            extras.update {
                for id in FormMoves.relearn { $0.learnsetCache[id] = nil }
                $0.bag.movesChecked = true
            }
        }
        findKeyItems()
    }

    /// Every minute.
    func bagTick(now: Date = Date()) {
        findKeyItems(now: now)
        guard lightStoneDays(now: now) >= LightStoneRules.days else { return }
        Task { await wakeReshiram(now: now) }
    }

    // MARK: - Finding items

    /// Puts what you've earned in the Bag. Returns the new items.
    @discardableResult
    func findKeyItems(tell: Bool = true, now: Date = Date()) -> [KeyItem] {
        let found = BagProgress(extras.state).newItems(have: bag.have)
        guard !found.isEmpty else { return [] }
        addToBag(found, now: now)
        if tell {
            announce(found.count == 1 ? "You got the \(found[0].name)! It's in your Bag."
                                      : "You got \(found.count) Key Items! They're in your Bag.",
                     icon: "backpack.fill", now: now)
        }
        return found
    }

    private func addToBag(_ items: [KeyItem], now: Date) {
        extras.update {
            for item in items {
                $0.bag.items[item.id] = now
                $0.bag.unseen.insert(item.id)
            }
        }
        objectWillChange.send()
    }

    /// The pages a battle ends with when it earned you something.
    /// `platesBefore`: the Plates you had, to tell which one is new.
    func keyItemPages(platesBefore: Set<String>? = nil) -> [String] {
        var pages: [String] = []
        if let platesBefore {
            for type in BagProgress(extras.state).plateTypes.subtracting(platesBefore).sorted() {
                guard let plate = KeyItems.plateNames[type] else { continue }
                pages.append("You got the \(plate.capitalized) Plate! It's in your Bag.")
            }
        }
        for item in findKeyItems(tell: false) where item.id != "plates" || pages.isEmpty {
            pages.append("You got the \(item.name)! Look in your Bag.")
        }
        return pages
    }

    /// Some trainers carry something for you. `rolls` are in [0, 1).
    func keyItemGift(from challenger: TrainerChallenger, chanceRoll: Double = .random(in: 0..<1),
                     pickRoll: Double = .random(in: 0..<1), now: Date = Date()) -> [String] {
        guard let item = BagProgress.gift(from: challenger.trainerClass.id, have: bag.have,
                                          chanceRoll: chanceRoll, pickRoll: pickRoll) else { return [] }
        addToBag([item], now: now)
        return ["\(challenger.title) gave you the \(item.name)! It's in your Bag."]
    }

    /// Items in the Bag (spent ones are gone), in the Bag's order.
    func keyItems() -> [KeyItem] {
        KeyItems.all.filter { bag.items[$0.id] != nil && !bag.used.contains($0.id) }
    }

    /// Items you haven't found yet.
    func missingKeyItems() -> [KeyItem] { KeyItems.all.filter { bag.items[$0.id] == nil } }

    /// Your Mega Stones, by name.
    func ownedMegaStones() -> [MegaForm] {
        let mega = extras.state.mega
        return mega.forms.values.flatMap { $0 }.filter { mega.stones.contains($0.formName) }
            .sorted { $0.stoneName < $1.stoneName }
    }

    func markBagSeen(_ id: String) {
        guard bag.unseen.contains(id) else { return }
        extras.update { $0.bag.unseen.remove(id) }
        objectWillChange.send()
    }

    /// The Plates in the Bag (types).
    func plateTypes() -> Set<String> { BagProgress(extras.state).plateTypes }

    // MARK: - Special raids

    func specialRaids() -> [SpecialRaid] {
        SpecialRaid.open(owned: Set(allOwned().map(\.speciesID)), items: bag.have)
    }

    // MARK: - Light Stone

    /// Days of work since you got the stone (0 without it, or once it's awake).
    func lightStoneDays(now: Date = Date()) -> Int {
        guard let got = bag.items[KeyItems.lightStone], !bag.used.contains(KeyItems.lightStone) else { return 0 }
        let start = Calendar.current.startOfDay(for: got)
        let descriptor = FetchDescriptor<DailyActivity>(predicate: #Predicate { $0.date >= start })
        let days = (try? context.fetch(descriptor)) ?? []
        return min(LightStoneRules.days, days.filter {
            LightStoneRules.counts(characters: $0.characterCount, commits: $0.commitCount)
        }.count)
    }

    /// Three days later: Reshiram. Waits for the internet, so it always arrives whole.
    func wakeReshiram(now: Date = Date()) async {
        guard let reshiram = try? await repository.resolve(idOrName: String(LightStoneRules.reshiram), shiny: false),
              lightStoneDays(now: now) >= LightStoneRules.days else { return }
        // Spent first, so two ticks never wake two of them.
        extras.update { $0.bag.used.insert(KeyItems.lightStone) }
        addPrizeEncounter(speciesID: LightStoneRules.reshiram, resolved: reshiram)
        announce("The Light Stone woke up: it's Reshiram!", icon: "sparkles", now: now)
        Log.pokemon.info("light stone: reshiram awake")
    }

    // MARK: - Forms

    /// The Key Item form it's in (nil = its usual form).
    func currentForm(of mon: OwnedPokemon) -> ItemForm? {
        if let form = ItemForms.form(pokemonID: mon.pokemonID) { return form }
        guard let id = bag.forms[mon.uuid.uuidString], let form = ItemForms.form(id: id),
              form.speciesID == mon.speciesID, form.sharesID else { return nil }
        return form
    }

    func isFused(_ mon: OwnedPokemon) -> Bool { ItemForms.form(pokemonID: mon.pokemonID)?.isFusion == true }

    /// The Pokémon inside a fused one.
    func fusedPartner(of mon: OwnedPokemon) -> OwnedPokemon? {
        guard isFused(mon), let id = bag.fusions[mon.uuid.uuidString] else { return nil }
        return everyOwned().first { $0.uuid.uuidString == id }
    }

    /// What `item` can do to `mon` now (nil = back to its usual form, or separate).
    func formChoices(_ item: KeyItem, for mon: OwnedPokemon) -> [ItemForm?] {
        guard bag.items[item.id] != nil, !bag.used.contains(item.id) else { return [] }
        return ItemForms.choices(item: item.id, species: mon.speciesID, current: currentForm(of: mon), types: plateTypes())
    }

    /// Your Pokémon this item works on now.
    func itemUsers(_ item: KeyItem) -> [OwnedPokemon] {
        let species = ItemForms.users(of: item.id)
        return ownedInDexOrder().filter { species.contains($0.speciesID) && !formChoices(item, for: $0).isEmpty }
    }

    /// Who can go inside, for this fusion.
    func fusionPartners(for form: ItemForm) -> [OwnedPokemon] {
        guard let species = form.partner else { return [] }
        return ownedInDexOrder().filter {
            $0.speciesID == species && !$0.isActive && $0.expeditionID == nil && currentForm(of: $0) == nil
                && activeMega()?.pokemonUUID != $0.uuid
        }
    }

    /// Why `mon` can't become `form` right now (nil = it can).
    func formBlock(_ form: ItemForm?, for mon: OwnedPokemon) -> String? {
        if battle != nil { return "Finish the battle first." }
        if mon.expeditionID != nil { return "\(mon.displayName) is away." }
        if activeMega()?.pokemonUUID == mon.uuid { return "\(mon.displayName) is Mega Evolved now." }
        guard let form, form.isFusion, let partner = form.partner else { return nil }
        // One fusion per item, as in the games.
        if let other = allOwned().first(where: { $0.uuid != mon.uuid && currentForm(of: $0)?.item == form.item }) {
            return "\(other.displayName) has to be separated first."
        }
        guard fusionPartners(for: form).isEmpty else { return nil }
        let name = Self.fusionPartnerNames[partner] ?? "the other Pokémon"
        if allOwned().contains(where: { $0.speciesID == partner && $0.isActive }) {
            return "\(name) is your partner. Pick another partner first."
        }
        return "You need \(name)."
    }

    static let fusionPartnerNames = [643: "Reshiram", 644: "Zekrom", 791: "Solgaleo", 792: "Lunala",
                                     896: "Glastrier", 897: "Spectrier"]

    /// Uses `item` on `mon`: changes it to `form` (with `partner` inside, if it's a
    /// fusion) or back. Nothing changes unless everything it needs is there.
    @discardableResult
    func use(_ item: KeyItem, on mon: OwnedPokemon, form: ItemForm?, partner: OwnedPokemon? = nil) async -> Bool {
        guard formChoices(item, for: mon).contains(form), formBlock(form, for: mon) == nil else { return false }
        if let form, form.isFusion {
            guard let partner, fusionPartners(for: form).contains(where: { $0.uuid == partner.uuid }) else { return false }
        }
        // Everything is fetched first: offline, nothing changes.
        let key = String(form?.pokemonID ?? mon.speciesID)
        let shiny = mon.isShiny
        guard let resolved = try? await repository.resolve(idOrName: key, shiny: shiny) else { return false }
        var sprite = resolved.spriteLocalPath
        if let form, form.sharesID {
            sprite = await repository.formSpritePath(ItemForms.spriteName(form), shiny: shiny)
        }
        guard let sprite else { return false }

        // It may have been released, or a battle started, while that was looked up.
        guard !mon.isDeleted, mon.modelContext != nil, formChoices(item, for: mon).contains(form),
              formBlock(form, for: mon) == nil else { return false }
        let host = mon.uuid.uuidString
        if let form, form.isFusion {
            guard let partner, !partner.isDeleted, partner.modelContext != nil,
                  fusionPartners(for: form).contains(where: { $0.uuid == partner.uuid }) else { return false }
            partner.inTeam = false
            // Written before the host changes: until it's fused the record doesn't
            // count, so an interrupted fusion never hides or doubles anyone.
            extras.update { $0.bag.fusions[host] = partner.uuid.uuidString }
        }
        apply(resolved, sprite: sprite, form: form, to: mon)
        save()
        extras.update {
            if form?.isFusion != true { $0.bag.fusions[host] = nil }
            $0.bag.forms[host] = form?.sharesID == true ? form?.id : nil
            $0.bag.unseen.remove(item.id)
        }
        playCry(pokemonID: mon.pokemonID, volume: 0.35)
        refresh()
        objectWillChange.send()
        Log.pokemon.info("key item \(item.id, privacy: .public): \(form?.id ?? "usual form", privacy: .public)")
        return true
    }

    private func apply(_ resolved: ResolvedPokemon, sprite: String, form: ItemForm?, to mon: OwnedPokemon) {
        mon.pokemonID = resolved.pokemonID
        mon.name = resolved.name
        mon.spriteLocalPath = sprite
        // Plates and Memories change the type; a Drive only Techno Blast's.
        let changesType = form?.item == "plates" || form?.item == "memories"
        mon.typesRaw = (changesType ? [form?.type].compactMap { $0 } : resolved.types).joined(separator: ",")
    }
}

extension PokemonRepository {
    /// The sprite of a form that shares its species' id ("493-fire"). Nil offline.
    func formSpritePath(_ name: String, shiny: Bool) async -> String? {
        let remote = ItemForms.spriteBase + (shiny ? "shiny/" : "") + name + ".png"
        return await sprites.localSpritePath(name: name, remoteURL: remote, shiny: shiny)
    }
}
