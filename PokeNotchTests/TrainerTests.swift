//
//  TrainerTests.swift
//  PokeNotchTests
//
//  Random trainer battles: when trainers show up, who they bring, what they give,
//  and the timed items. Pure rules plus a GameStore payout check (no network).
//

import Foundation
import Testing
@testable import PokeNotch

struct TrainerRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func trainersOnlyShowUpWhileYouWork() {
        let typed = now.addingTimeInterval(-30)
        #expect(TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: typed, lastOfferAt: nil, offersToday: 0, roll: 0))
        // Idle for 10 minutes, or never typed.
        #expect(!TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: now.addingTimeInterval(-600),
                                                   lastOfferAt: nil, offersToday: 0, roll: 0))
        #expect(!TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: nil, lastOfferAt: nil, offersToday: 0, roll: 0))
        // Too soon after the last one, or the day's quota is used up.
        #expect(!TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: typed,
                                                   lastOfferAt: now.addingTimeInterval(-600), offersToday: 1, roll: 0))
        #expect(!TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: typed, lastOfferAt: nil,
                                                   offersToday: TrainerChallengeRules.maxPerDay, roll: 0))
        // The roll decides the rest.
        #expect(!TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: typed, lastOfferAt: nil, offersToday: 0,
                                                   roll: TrainerChallengeRules.chancePerMinute))
    }

    @Test func challengersMatchYourLevelAndGenerations() {
        for seed in UInt64(1)...400 {
            let level = Int(seed % 60) + 2
            let c = TrainerChallengeRules.challenger(playerLevel: level, lastSpeciesID: 151, seed: seed)
            #expect((1...3).contains(c.team.count))
            #expect(Set(c.team.map(\.speciesID)).count == c.team.count)
            #expect(c.team.allSatisfy { $0.speciesID <= 151 })
            #expect(level >= c.trainerClass.minLevel)
            for mon in c.team {
                if c.trainerClass.strong {
                    #expect((level...level + 2).contains(mon.level))
                } else {
                    #expect((max(2, level - 3)...level).contains(mon.level))
                }
            }
            #expect(c.trainerClass.names.contains(c.name))
        }
    }

    @Test func sameSeedSameTrainer() {
        let a = TrainerChallengeRules.challenger(playerLevel: 25, lastSpeciesID: 1025, seed: 42)
        let b = TrainerChallengeRules.challenger(playerLevel: 25, lastSpeciesID: 1025, seed: 42)
        #expect(a == b)
    }

    @Test func prizesFollowTheClass() {
        #expect(TrainerChallengeRules.prize(for: .eggs, roll: 0.99, itemRoll: 0.99) == .egg)
        #expect(TrainerChallengeRules.prize(for: .standard, roll: 0.1, itemRoll: 0) == .exp)
        #expect(TrainerChallengeRules.prize(for: .standard, roll: 0.5, itemRoll: 0) == .boost(.luckyEgg))
        #expect(TrainerChallengeRules.prize(for: .standard, roll: 0.5, itemRoll: 0.3) == .boost(.xSpeed))
        #expect(TrainerChallengeRules.prize(for: .standard, roll: 0.5, itemRoll: 0.99) == .boost(.xAttack))
        #expect(TrainerChallengeRules.prize(for: .standard, roll: 0.9, itemRoll: 0) == .egg)
        #expect(TrainerChallengeRules.prize(for: .rich, roll: 0.1, itemRoll: 0) == .exp)
        #expect(TrainerChallengeRules.prize(for: .gadgets, roll: 0.1, itemRoll: 0.5) != .egg)
    }

    @Test func everyPrizeKindTurnsUp() {
        var kinds = Set<String>()
        for seed in UInt64(1)...600 {
            switch TrainerChallengeRules.challenger(playerLevel: 30, lastSpeciesID: 1025, seed: seed).prize {
            case .exp: kinds.insert("exp")
            case .egg: kinds.insert("egg")
            case let .boost(kind): kinds.insert(kind.rawValue)
            }
        }
        #expect(kinds == ["exp", "egg", "xSpeed", "xAttack", "luckyEgg"])
    }

    @Test func catalogIsComplete() {
        #expect(Set(TrainerCatalog.classes.map(\.id)).count == TrainerCatalog.classes.count)
        for c in TrainerCatalog.classes {
            #expect(!c.names.isEmpty && !c.low.isEmpty && !c.mid.isEmpty && !c.high.isEmpty)
            #expect(TrainerArt.isValidID(c.sprite))
        }
        #expect(TrainerArt.playerCharacters.allSatisfy { TrainerArt.isValidID($0.id) })
        #expect(TrainerArt.exclusiveCharacters.values.joined().allSatisfy { TrainerArt.isValidID($0.id) && $0.exclusive })
        #expect(!TrainerArt.isValidID("../etc"))
        #expect(!TrainerArt.isValidID("red.png"))
    }

    @Test func personalLooksOnlyForTheirTrainer() {
        let everyone = TrainerArt.playerCharacters
        #expect(TrainerArt.characters(forUser: "") == everyone)
        #expect(TrainerArt.characters(forUser: "someone-else") == everyone)
        #expect(Set(everyone.map(\.id)).isDisjoint(with: ["n", "n-masters"]))
        for user in ["kizzcross", "KizzCross", " kizzcross "] {
            let mine = TrainerArt.characters(forUser: user)
            #expect(mine.count == everyone.count + 2)
            #expect(mine.suffix(2).map(\.id) == ["n", "n-masters"])
            #expect(mine.suffix(2).allSatisfy { $0.exclusive })
        }
        #expect(!everyone.map(\.id).contains("pokemaniac"))
        #expect(!TrainerArt.characters(forUser: "kizzcross").map(\.id).contains("pokemaniac"))
        for user in ["fabiobrug", "FabioBrug", " fabiobrug "] {
            let mine = TrainerArt.characters(forUser: user)
            #expect(mine.count == everyone.count + 1)
            #expect(mine.last?.id == "pokemaniac")
            #expect(mine.last?.exclusive == true)
        }
    }

    @Test func itemsStartExtendAndRunOut() {
        var boosts = TrainerBoosts.granting(.xSpeed, to: [], now: now)
        #expect(boosts == [TimedBoost(kind: .xSpeed, until: now.addingTimeInterval(30 * 60))])
        #expect(TrainerBoosts.bonus(.xSpeed, in: boosts, now: now) == 0.5)
        #expect(TrainerBoosts.bonus(.xAttack, in: boosts, now: now) == 0)
        // A second X Speed adds its time; a different item runs alongside.
        boosts = TrainerBoosts.granting(.xSpeed, to: boosts, now: now)
        boosts = TrainerBoosts.granting(.luckyEgg, to: boosts, now: now)
        #expect(boosts.first { $0.kind == .xSpeed }?.until == now.addingTimeInterval(60 * 60))
        #expect(boosts.count == 2)
        // Capped at three hours left.
        for _ in 0..<10 { boosts = TrainerBoosts.granting(.xSpeed, to: boosts, now: now) }
        #expect(boosts.first { $0.kind == .xSpeed }?.until == now.addingTimeInterval(TrainerBoosts.maxRemaining))
        // After it runs out it's gone.
        let later = now.addingTimeInterval(4 * 60 * 60)
        #expect(TrainerBoosts.bonus(.xSpeed, in: boosts, now: later) == 0)
        #expect(TrainerBoosts.active(boosts, now: later).isEmpty)
    }

    @Test func oldSavesDecodeWithoutTrainerData() throws {
        let empty = try JSONDecoder().decode(TrainerState.self, from: Data("{}".utf8))
        #expect(empty == TrainerState())
        let extras = try JSONDecoder().decode(GameExtrasState.self, from: Data(#"{"candy": 7}"#.utf8))
        #expect(extras.candy == 7)
        #expect(extras.trainer == TrainerState())
    }
}

@MainActor
struct TrainerStoreTests {
    private func challenger(prize: TrainerPrize, classID: String = "youngster") -> TrainerChallenger {
        TrainerChallenger(trainerClass: TrainerCatalog.byID(classID)!, name: "Joey",
                          team: [ChallengerMon(speciesID: 19, level: 10)], prize: prize)
    }

    @Test func beatingATrainerPaysExpAndTheItem() throws {
        let (store, ctx) = try makeStore()
        let partner = addMon(ctx, level: 10, speciesID: 25, types: ["electric"])
        store.setActive(partner)
        let before = partner.totalXP
        let outcome = store.finishChallengeBattle(challenger(prize: .boost(.xAttack)), won: true,
                                                  fighters: [partner.uuid.uuidString])
        #expect(partner.totalXP == before + 10 * TrainerChallengeRules.winXPPerLevel)
        #expect(store.trainer.defeated == 1)
        #expect(store.boostBonus(.xAttack) == 0.5)
        #expect(outcome.pages.contains { $0.contains("X Attack") })
    }

    @Test func luckyEggRaisesAllExp() throws {
        let (store, _) = try makeStore()
        let base = store.perkXPMultiplier()
        store.grantBoost(.luckyEgg)
        #expect(abs(store.perkXPMultiplier() - base - 0.5) < 1e-9)
    }

    @Test func losingStillTeaches() throws {
        let (store, ctx) = try makeStore()
        let partner = addMon(ctx, level: 10, speciesID: 25, types: ["electric"])
        store.setActive(partner)
        let before = partner.totalXP
        let outcome = store.finishChallengeBattle(challenger(prize: .exp), won: false, fighters: [partner.uuid.uuidString])
        #expect(partner.totalXP == before + 10 * TrainerChallengeRules.lossXPPerLevel)
        #expect(store.trainer.lost == 1 && store.trainer.defeated == 0)
        #expect(outcome.pages.first == "You're out of usable Pokémon!")
    }

    @Test func fullEggBagFallsBackToAnItem() throws {
        let (store, ctx) = try makeStore()
        let partner = addMon(ctx, level: 10)
        store.setActive(partner)
        for _ in 0..<BreedingRules.maxEggs { store.extras.update { $0.nursery.eggs.append(Egg(speciesID: 1, stepsNeeded: 99)) } }
        _ = store.finishChallengeBattle(challenger(prize: .egg, classID: "breeder-f"), won: true,
                                        fighters: [partner.uuid.uuidString])
        #expect(store.nursery.eggs.count == BreedingRules.maxEggs)
        #expect(store.boostBonus(.xSpeed) == 0.5)
    }

    @Test func choosingALookIsSaved() throws {
        let (store, _) = try makeStore()
        #expect(!store.hasChosenTrainer)
        #expect(store.trainerSpriteID == "red")
        store.chooseTrainer("../bad")
        #expect(!store.hasChosenTrainer)
        store.chooseTrainer("dawn")
        #expect(store.trainerSpriteID == "dawn")
    }
}
