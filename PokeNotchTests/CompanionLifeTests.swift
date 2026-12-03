//
//  CompanionLifeTests.swift
//  PokeNotchTests
//
//  Partner moods, friendship, time-of-day / friendship evolutions, cries helpers,
//  meetings.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

struct CompanionMoodTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func at(hour: Int) -> Date {
        var c = Calendar.current.dateComponents([.year, .month, .day], from: t0)
        c.hour = hour
        return Calendar.current.date(from: c)!
    }

    @Test func timeOfDayMatchesPokeAPIValues() {
        #expect(TimeOfDay.at(at(hour: 7)) == .morning)
        #expect(TimeOfDay.at(at(hour: 13)) == .day)
        #expect(TimeOfDay.at(at(hour: 18)) == .dusk)
        #expect(TimeOfDay.at(at(hour: 23)) == .night)
        #expect(TimeOfDay.at(at(hour: 3)) == .night)
        #expect(TimeOfDay.morning.matches(apiValue: "day"))
        #expect(!TimeOfDay.night.matches(apiValue: "day"))
        #expect(TimeOfDay.night.matches(apiValue: "night"))
        #expect(TimeOfDay.day.matches(apiValue: ""))
        #expect(TimeOfDay.day.matches(apiValue: nil))
    }

    @Test func fastTypingRunsSlowTypingTaps() {
        let now = at(hour: 14)
        var clock = CompanionClock()
        clock.recordInput(4, at: now, wasResting: false)
        #expect(CompanionMoodEngine.activity(clock: clock, now: now, timeOfDay: .day, nocturnal: false, inMeeting: false) == .typing)
        for i in 1...20 { clock.recordInput(2, at: now.addingTimeInterval(Double(i) * 0.1), wasResting: false) }
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(2), timeOfDay: .day,
                                             nocturnal: false, inMeeting: false) == .running)
    }

    @Test func dancesToMusic() {
        let now = at(hour: 14)
        var clock = CompanionClock(startedAt: now)
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(10), timeOfDay: .day,
                                             nocturnal: false, inMeeting: false, musicPlaying: true) == .dancing)
        clock.recordInput(1, at: now.addingTimeInterval(20), wasResting: false)
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(21), timeOfDay: .day,
                                             nocturnal: false, inMeeting: false, musicPlaying: true) == .dancing)
        // Away long enough, it still falls asleep — music or not.
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(20 + CompanionMoodEngine.napAfter + 1),
                                             timeOfDay: .day, nocturnal: false, inMeeting: false, musicPlaying: true) == .napping)
        #expect(EmoteKind.for(.dancing) == .music)
        #expect(EmoteKind.for(.sleeping) == .sleep)
        #expect(EmoteKind.for(.waking) == .exclaim)
        #expect(EmoteKind.for(.idle) == nil)
    }

    @Test func dozesOffWhenAwayAndSleepsAtNight() {
        let now = at(hour: 14)
        var clock = CompanionClock()
        clock.recordInput(1, at: now, wasResting: false)
        let later = now.addingTimeInterval(CompanionMoodEngine.napAfter + 1)
        #expect(CompanionMoodEngine.activity(clock: clock, now: later, timeOfDay: .day, nocturnal: false, inMeeting: false) == .napping)
        #expect(CompanionMoodEngine.activity(clock: clock, now: later, timeOfDay: .night, nocturnal: false, inMeeting: false) == .sleeping)
        // Ghost/Dark stay up at night.
        #expect(CompanionMoodEngine.activity(clock: clock, now: later, timeOfDay: .night, nocturnal: true, inMeeting: false) == .idle)
        #expect(CompanionMoodEngine.isNocturnal(types: ["ghost", "poison"]))
    }

    @Test func wakesHopsCelebratesAndKeepsQuietInMeetings() {
        let now = at(hour: 14)
        var clock = CompanionClock()
        let woke = clock.recordInput(1, at: now, wasResting: true)
        #expect(woke)
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(1), timeOfDay: .day,
                                             nocturnal: false, inMeeting: false) == .waking)
        clock.celebrate(at: now.addingTimeInterval(5))
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(6), timeOfDay: .day,
                                             nocturnal: false, inMeeting: true) == .celebrating)
        #expect(CompanionMoodEngine.activity(clock: clock, now: now.addingTimeInterval(60), timeOfDay: .day,
                                             nocturnal: false, inMeeting: true) == .busy)
    }
}

struct BondAndEvolutionTests {
    @Test func heartsAndLegacyAffection() {
        #expect(BondRules.hearts(0) == 0)
        #expect(BondRules.hearts(160) == 3)
        #expect(BondRules.hearts(255) == 5)
        #expect(BondRules.legacyAffection(level: 30) == 80)
        #expect(BondRules.legacyAffection(level: 100) == 140)
        #expect(BondRules.clamp(400) == 255)
    }

    private func option(_ trigger: String, minLevel: Int? = nil, happiness: Int? = nil, time: String? = nil) -> EvolutionOption {
        EvolutionOption(toSpeciesName: "x", toSpeciesID: 2, minLevel: minLevel, trigger: trigger,
                        requiresItem: false, minHappiness: happiness, timeOfDay: time)
    }

    @Test func espeonByDayUmbreonAtNight() {
        let resolver = EvolutionRuleResolver()
        let espeon = resolver.resolve(option("level-up", happiness: 160, time: "day"))
        let umbreon = resolver.resolve(option("level-up", happiness: 160, time: "night"))
        #expect(EvolutionRuleResolver.qualifies(espeon, level: 5, affection: 170, timeOfDay: .day))
        #expect(!EvolutionRuleResolver.qualifies(espeon, level: 5, affection: 170, timeOfDay: .night))
        #expect(EvolutionRuleResolver.qualifies(umbreon, level: 5, affection: 170, timeOfDay: .night))
        #expect(!EvolutionRuleResolver.qualifies(umbreon, level: 5, affection: 100, timeOfDay: .night))
    }

    @Test func levelEvolutionsKeepTheirTimeOfDay() {
        let rule = EvolutionRuleResolver().resolve(option("level-up", minLevel: 25, time: "night"))
        #expect(rule.requiredLevel == 25)
        #expect(!EvolutionRuleResolver.qualifies(rule, level: 30, affection: 0, timeOfDay: .day))
        #expect(EvolutionRuleResolver.qualifies(rule, level: 30, affection: 0, timeOfDay: .night))
    }

    @Test func primaryDetailPrefersFriendship() {
        func detail(_ trigger: String, happiness: Int? = nil, level: Int? = nil) -> EvolutionChainDTO.EvolutionDetail {
            EvolutionChainDTO.EvolutionDetail(minLevel: level, minHappiness: happiness,
                                              trigger: NamedAPIResource(name: trigger, url: ""), item: nil,
                                              heldItem: nil, timeOfDay: "", knownMove: nil, gender: nil,
                                              minAffection: nil, knownMoveType: nil)
        }
        let chosen = EvolutionGraph.primaryDetail([detail("use-item"), detail("level-up", happiness: 160)])
        #expect(chosen?.minHappiness == 160)
    }
}

struct CryAndMeetingTests {
    @Test func showdownIDsFromPokeAPISlugs() {
        #expect(CryService.showdownID(pokemonSlug: "mr-mime", speciesSlug: "mr-mime", isDefaultForm: true) == "mrmime")
        #expect(CryService.showdownID(pokemonSlug: "charizard-mega-x", speciesSlug: "charizard", isDefaultForm: false) == "charizard-megax")
        #expect(CryService.showdownID(pokemonSlug: "deoxys-normal", speciesSlug: "deoxys", isDefaultForm: true) == "deoxys")
        #expect(CryService.showdownID(pokemonSlug: "kyogre-primal", speciesSlug: "kyogre", isDefaultForm: false) == "kyogre-primal")
        // A regional form without its own cry falls back to its species'.
        #expect(CryService.showdownIDs(pokemonSlug: "raichu-alola", speciesSlug: "raichu", isDefaultForm: false)
                == ["raichu-alola", "raichu"])
        #expect(CryService.showdownIDs(pokemonSlug: "pikachu", speciesSlug: "pikachu", isDefaultForm: true) == ["pikachu"])
    }

    @Test func onlyNativeAudioFormatsArePlayable() {
        #expect(CryService.isNativelyPlayable(Data("ID3abcd".utf8)))
        #expect(CryService.isNativelyPlayable(Data([0xFF, 0xFB, 0x90, 0x00])))
        #expect(!CryService.isNativelyPlayable(Data("OggS\u{0}\u{2}".utf8)))
        #expect(!CryService.isNativelyPlayable(Data()))
    }

    @Test func meetingsExcludeAllDayAndHolidays() {
        let now = Date()
        let meeting = MeetingWindow(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(600), isAllDay: false, isHoliday: false)
        let allDay = MeetingWindow(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(600), isAllDay: true, isHoliday: false)
        let holiday = MeetingWindow(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(600), isAllDay: false, isHoliday: true)
        #expect(MeetingRules.isInMeeting([meeting], now: now))
        #expect(!MeetingRules.isInMeeting([allDay, holiday], now: now))
        #expect(!MeetingRules.isInMeeting([meeting], now: now.addingTimeInterval(3600)))
    }
}

@MainActor
struct CompanionStoreTests {
    @Test func pettingCountsOnlyAFewTimesADay() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 1)
        store.setActive(mon)
        store.setAffection(50, for: mon.uuid)
        for _ in 0..<(BondRules.petsCountedPerDay + 3) { store.pet() }
        #expect(store.affection(of: mon) == 50 + BondRules.petGain * BondRules.petsCountedPerDay)
        #expect(store.petsLeftToday == 0)
    }

    @Test func thePartnerCriesOnEveryPet() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 1)
        store.setActive(mon)
        var cries: [Int] = []
        store.cryPlayer.onRequest = { cries.append($0) }
        let pets = BondRules.petsCountedPerDay + 3
        for _ in 0..<pets { store.pet() }
        #expect(cries == Array(repeating: mon.pokemonID, count: pets))
    }

    @Test func aClickedCryDoesNotWaitForTheOneBefore() {
        #expect(!CryPlayer.mayPlay(sinceLast: 0.5, clicked: false))
        #expect(CryPlayer.mayPlay(sinceLast: 0.5, clicked: true))
        #expect(!CryPlayer.mayPlay(sinceLast: 0.1, clicked: true))
        #expect(CryPlayer.mayPlay(sinceLast: 2, clicked: false))
    }

    @Test func meetingDaysKeepTheStreak() throws {
        let (store, _) = try makeStore()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        store.extras.update { $0.meetingDays.insert(DayKey.string(for: yesterday)) }
        #expect(store.productivityStreak() >= 2)
    }

    @Test func newCatchesStartWithBaseFriendship() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx)
        #expect(store.affection(of: mon) == BondRules.legacyAffection(level: mon.level))
        store.setAffection(BondRules.caughtAffection, for: mon.uuid)
        #expect(store.affection(of: mon) == BondRules.caughtAffection)
    }
}
