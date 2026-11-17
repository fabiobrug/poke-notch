//
//  ProductivityMechanicsTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

struct ProductivityStreakTests {
    private let cal = Calendar.current
    private func day(_ offset: Int, from base: Date) -> Date {
        cal.startOfDay(for: cal.date(byAdding: .day, value: offset, to: base)!)
    }

    @Test func countsConsecutiveDaysEndingToday() {
        let today = Date()
        let days = Set([day(0, from: today), day(-1, from: today), day(-2, from: today)])
        #expect(ProductivityStreak.streak(activeDays: days, today: today) == 3)
    }

    @Test func brokenStreakStopsAtGap() {
        let today = Date()
        // today, yesterday, then a gap (missing -2), then -3.
        let days = Set([day(0, from: today), day(-1, from: today), day(-3, from: today)])
        #expect(ProductivityStreak.streak(activeDays: days, today: today) == 2)
    }

    @Test func streakSurvivesUntilAFullDayMissed() {
        let today = Date()
        // No activity today, but yesterday + the day before -> streak of 2 (still alive).
        let days = Set([day(-1, from: today), day(-2, from: today)])
        #expect(ProductivityStreak.streak(activeDays: days, today: today) == 2)
    }

    @Test func noRecentActivityIsZero() {
        let today = Date()
        let days = Set([day(-3, from: today)])
        #expect(ProductivityStreak.streak(activeDays: days, today: today) == 0)
    }

    @Test func multiplierIsCapped() {
        #expect(ProductivityStreak.multiplier(streak: 0) == 1.0)
        #expect(ProductivityStreak.multiplier(streak: 3) > 1.0)
        // Long streaks never exceed the cap.
        #expect(ProductivityStreak.multiplier(streak: 100) == 1.0 + ProductivityStreak.maxBonus)
    }
}

struct TypingComboTrackerTests {
    @Test func activatesOnBurstWithinWindow() {
        var tracker = TypingComboTracker()
        tracker.record(TypingComboTracker.threshold, at: 100)
        #expect(tracker.isComboActive(now: 101))
    }

    @Test func expiresOutsideWindow() {
        var tracker = TypingComboTracker()
        tracker.record(TypingComboTracker.threshold, at: 100)
        // Well past the window -> the burst no longer counts.
        #expect(!tracker.isComboActive(now: 100 + TypingComboTracker.windowSeconds + 1))
    }

    @Test func slowTypingDoesNotCombo() {
        var tracker = TypingComboTracker()
        tracker.record(10, at: 100)
        tracker.record(10, at: 103)
        #expect(!tracker.isComboActive(now: 104))
    }
}
