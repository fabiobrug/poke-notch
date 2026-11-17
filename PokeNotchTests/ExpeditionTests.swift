//
//  ExpeditionTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

struct ExpeditionTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func inProgressBeforeGoalOrDeadline() {
        let s = ExpeditionEvaluator.status(
            goalAmount: 4, startCount: 10, currentCount: 12, completedAt: nil,
            startedAt: start, timeLimit: 3600, now: start.addingTimeInterval(600))
        #expect(s.progress == 2)
        #expect(!s.isComplete)
        #expect(!s.isExpired)
        #expect(!s.isFailed)
        #expect(abs(s.fraction - 0.5) < 0.0001)
    }

    @Test func completesWhenGoalMetInTime() {
        let s = ExpeditionEvaluator.status(
            goalAmount: 4, startCount: 10, currentCount: 14, completedAt: nil,
            startedAt: start, timeLimit: 3600, now: start.addingTimeInterval(600))
        #expect(s.isComplete)
        #expect(!s.isFailed)
        #expect(s.progress == 4)
        #expect(s.fraction == 1)
    }

    @Test func failsWhenTimeRunsOutBeforeGoal() {
        let s = ExpeditionEvaluator.status(
            goalAmount: 4, startCount: 10, currentCount: 11, completedAt: nil,
            startedAt: start, timeLimit: 3600, now: start.addingTimeInterval(4000))
        #expect(s.isExpired)
        #expect(!s.isComplete)
        #expect(s.isFailed)
    }

    @Test func staysCompleteOnceRecordedEvenAfterDeadline() {
        // completedAt set earlier → still complete even though we're now past the deadline.
        let completed = start.addingTimeInterval(500)
        let s = ExpeditionEvaluator.status(
            goalAmount: 4, startCount: 10, currentCount: 14, completedAt: completed,
            startedAt: start, timeLimit: 3600, now: start.addingTimeInterval(5000))
        #expect(s.isComplete)
        #expect(!s.isFailed)
    }

    @Test func hardTiersRewardMore() {
        #expect(ExpeditionTier.legendary.rewardXP > ExpeditionTier.common.rewardXP)
        #expect(ExpeditionTier.legendary.legendaryChance > ExpeditionTier.rare.legendaryChance)
        #expect(ExpeditionTier.legendary.requiredMembers > ExpeditionTier.common.requiredMembers)
        #expect(ExpeditionTier.rare.shinyBoost > ExpeditionTier.common.shinyBoost)
        // Higher tiers also demand a higher average team level.
        #expect(ExpeditionTier.legendary.minAvgLevel > ExpeditionTier.rare.minAvgLevel)
        #expect(ExpeditionTier.rare.minAvgLevel > ExpeditionTier.common.minAvgLevel)
    }

    @Test func catalogGoalsAreConsistent() {
        for type in ExpeditionCatalog.all {
            #expect(type.goalAmount > 0)
            #expect(type.timeLimit > 0)
            #expect(type.requiredMembers == type.tier.requiredMembers)
            #expect(ExpeditionCatalog.type(id: type.id)?.id == type.id)
        }
    }
}
