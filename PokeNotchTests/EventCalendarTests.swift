//
//  EventCalendarTests.swift
//  PokeNotchTests
//
//  The year's events: their dates, their odds together, and that every row of the
//  tables is something the game can actually show.
//

import AppKit
import Foundation
import Testing
@testable import PokeNotch

struct EventCalendarTests {
    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func names(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Set<String> {
        Set(SeasonalEvents.active(on: date(y, m, d, hour: hour)).map(\.name))
    }

    private var rules: [EventRule] { SeasonalEvents.festivals + SeasonalEvents.swarms + SeasonalEvents.weekly }

    /// The chance that one daytime encounter is each featured species.
    private func odds(_ events: [GameEvent]) -> [Int: Double] {
        let ctx = EncounterContext(timeOfDay: .day, events: events)
        var odds: [Int: Double] = [:]
        let n = 1_000, picks = 60
        for roll in 0..<n {
            for pick in 0..<picks {
                if case let .species(id, _, _) = EncounterBias.flavor(ctx, roll: (Double(roll) + 0.5) / Double(n),
                                                                      pickRoll: (Double(pick) + 0.5) / Double(picks)) {
                    odds[id, default: 0] += 1 / Double(n * picks)
                }
            }
        }
        return odds
    }

    // MARK: Dates

    @Test func festivalsStartAndEndOnTheirDays() {
        #expect(!names(2026, 11, 30).contains("Winter Festival"))
        #expect(names(2026, 12, 1).contains("Winter Festival"))
        #expect(names(2026, 12, 31).isSuperset(of: ["Winter Festival", "New Year Fireworks"]))
        #expect(names(2027, 1, 2).contains("New Year Fireworks"))
        #expect(!names(2027, 1, 3).contains("New Year Fireworks"))
        #expect(names(2028, 2, 29).contains("Leap Day"))
        #expect(!names(2027, 2, 28).contains("Leap Day") && !names(2027, 3, 1).contains("Leap Day"))
    }

    @Test func movingDatesFollowTheCalendar() {
        #expect(EventDates.easter(year: 2027) == (3, 28))
        #expect(EventDates.easter(year: 2026) == (4, 5))
        #expect(EventDates.easter(year: 2038) == (4, 25))
        // Carnival Tuesday 2027 is February 9; the festival runs Saturday to Ash Wednesday.
        #expect(names(2027, 2, 6).contains("Carnival") && names(2027, 2, 9).contains("Carnival"))
        #expect(!names(2027, 2, 5).contains("Carnival") && !names(2027, 2, 11).contains("Carnival"))
        #expect(names(2027, 3, 28).contains("Egg Hunt") && !names(2027, 3, 30).contains("Egg Hunt"))
        // Thanksgiving is November 26, 2026 and November 25, 2027.
        #expect(names(2026, 11, 27).contains("Black Friday") && !names(2026, 11, 20).contains("Black Friday"))
        #expect(names(2027, 11, 26).contains("Black Friday"))
        #expect(names(2027, 5, 9).contains("Mothers' Day"))
        #expect(names(2026, 9, 13).contains("Programmers' Day"))
        #expect(names(2028, 9, 12).contains("Programmers' Day"))   // leap year
        #expect(names(2026, 11, 13).contains("Friday the 13th") && !names(2026, 12, 13).contains("Friday the 13th"))
    }

    @Test func lunarNewYearBringsItsAnimal() {
        // February 6, 2027 starts the Year of the Goat; January 26, 2028, the Monkey.
        #expect(SeasonalEvents.lunarNewYear(on: date(2027, 2, 6))?.detail.contains("Goat") == true)
        #expect(SeasonalEvents.lunarNewYear(on: date(2027, 2, 20)) != nil)
        #expect(SeasonalEvents.lunarNewYear(on: date(2027, 2, 21)) == nil)
        #expect(SeasonalEvents.lunarNewYear(on: date(2028, 1, 27))?.detail.contains("Monkey") == true)
        #expect(SeasonalEvents.lunarNewYear(on: date(2026, 12, 2)) == nil)
    }

    @Test func theMoonIsFullOnceALunarMonth() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let start = utc.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let full = (0..<365).filter { EventDates.isFullMoon(on: utc.date(byAdding: .day, value: $0, to: start)!, calendar: utc) }
        #expect((12...13).contains(full.count))
        #expect(zip(full, full.dropFirst()).allSatisfy { (29...30).contains($1 - $0) })
        // The real full moon of December 24, 2026 (the mean one is at most a day away).
        let day = utc.dateComponents([.day], from: start, to: utc.date(from: DateComponents(year: 2026, month: 12, day: 24))!).day!
        #expect(full.contains { abs($0 - day) <= 1 })
    }

    @Test func weekdaysAndHours() {
        #expect(names(2026, 12, 7).contains("Monday Blues"))
        #expect(names(2026, 12, 3).contains("Bug Hunt") && names(2026, 12, 8).contains("Bug Hunt"))
        #expect(names(2026, 12, 2).contains("Hump Day") && !names(2026, 12, 2).contains("Bug Hunt"))
        #expect(names(2026, 12, 4).contains("Deploy Friday"))
        #expect(names(2026, 12, 2, hour: 2).contains("Night Owl") && names(2026, 12, 2, hour: 6).contains("Early Bird"))
        #expect(names(2026, 12, 2, hour: 12).isDisjoint(with: ["Night Owl", "Early Bird"]))
    }

    @Test func everyDayHasAnOutbreakAndTheyChange() {
        let days = (0..<SeasonalEvents.outbreakSpecies.count).map {
            SeasonalEvents.outbreak(on: Calendar.current.date(byAdding: .day, value: $0, to: date(2026, 12, 2))!).featuredSpecies[0]
        }
        #expect(Set(days).count == SeasonalEvents.outbreakSpecies.count)
        #expect(SeasonalEvents.outbreak(on: date(2026, 12, 2, hour: 1)) == SeasonalEvents.outbreak(on: date(2026, 12, 2, hour: 23)))
    }

    /// Any day of four years (one leap) in daytime has at least one event besides the outbreak… on work days too.
    @Test func noEmptyDays() {
        for offset in 0..<1_461 {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: date(2026, 1, 1))!
            let events = SeasonalEvents.active(on: day)
            #expect(events.count >= 2)
            #expect(Set(events.map(\.id)).count == events.count)
        }
    }

    // MARK: Odds

    @Test func eventsNeverTakeOverEveryEncounter() {
        for offset in 0..<366 {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: date(2028, 1, 1))!
            let ctx = EncounterContext(timeOfDay: .day, events: SeasonalEvents.active(on: day))
            #expect(EncounterBias.flavor(ctx, roll: EncounterBias.eventCap + 0.001, pickRoll: 0) == .none)
        }
    }

    @Test func oneEventAloneKeepsItsOwnChance() {
        let winter = SeasonalEvents.active(on: date(2026, 12, 15)).filter { $0.name == "Winter Festival" }
        let ctx = EncounterContext(timeOfDay: .day, events: winter)
        #expect(EncounterBias.flavor(ctx, roll: 0.17, pickRoll: 0) == .species(225, note: "Winter Festival", shinyBoost: 4))
        #expect(EncounterBias.flavor(ctx, roll: 0.34, pickRoll: 0) == .type("ice", note: "Winter Festival"))
        #expect(EncounterBias.flavor(ctx, roll: 0.36, pickRoll: 0) == .none)
    }

    @Test func scytherAndScizorAreEasyInDecember() {
        for day in 2...10 {
            let o = odds(SeasonalEvents.active(on: date(2026, 12, day)))
            print("EVENTS Dec \(day): Scyther \(o[123] ?? 0), Scizor \(o[212] ?? 0)")
            #expect((o[123] ?? 0) >= 0.06)
            #expect((o[212] ?? 0) >= 0.06)
        }
    }

    @Test func scytherIsAroundAllYearOnBugHuntDays() {
        let o = odds(SeasonalEvents.active(on: date(2027, 1, 19)))   // a Tuesday, Beach Week
        print("EVENTS a Tuesday: Scyther \(o[123] ?? 0)")
        #expect((o[123] ?? 0) >= 0.05)
    }

    // MARK: Tables

    @Test func everyRuleCanBeShownAndFound() {
        #expect(Set(rules.map(\.key)).count == rules.count)
        #expect(Set(rules.map(\.name)).count == rules.count)
        for rule in rules {
            #expect(NSImage(systemSymbolName: rule.icon, accessibilityDescription: nil) != nil, "\(rule.name): no symbol \(rule.icon)")
            #expect(rule.detail.count <= 100, "\(rule.name): \(rule.detail.count) characters")
            #expect(!rule.featured.isEmpty && rule.bias > 0 && rule.bias <= 0.5 && rule.shiny >= 1)
            #expect(rule.featured.allSatisfy { (1...1025).contains($0) && !PokemonPool.legendaryIDs.contains($0) }, "\(rule.name)")
        }
        let others = SeasonalEvents.zodiac.flatMap(\.species) + SeasonalEvents.outbreakSpecies.map(\.id)
        #expect(others.allSatisfy { (1...1025).contains($0) && !PokemonPool.legendaryIDs.contains($0) })
        #expect(SeasonalEvents.zodiac.count == 12 && SeasonalEvents.swarms.count == 12)
        print("EVENTS festivals \(SeasonalEvents.festivals.count), swarms \(SeasonalEvents.swarms.count), weekly/hourly \(SeasonalEvents.weekly.count), outbreaks \(SeasonalEvents.outbreakSpecies.count)")
    }

    @Test func eventsSkipGenerationsYouDontPlay() {
        let blade = SeasonalEvents.swarms[11].event(year: 2026)
        #expect(blade.limited(toLastSpecies: 151)?.featuredSpecies == [123, 123])
        #expect(blade.limited(toLastSpecies: 1025)?.featuredSpecies == blade.featuredSpecies)
        let aura = SeasonalEvents.swarms[0].event(year: 2027)
        #expect(aura.limited(toLastSpecies: 151) == nil)
    }

    @Test func linesTakeTurns() {
        let start = Date(timeIntervalSince1970: 0)
        let turns = (0..<4).map { StatusRotation.turn(at: start.addingTimeInterval(Double($0) * StatusRotation.seconds), of: 3) }
        #expect(turns == [0, 1, 2, 0])
        #expect(StatusRotation.turn(at: start, of: 1) == 0)
    }
}
