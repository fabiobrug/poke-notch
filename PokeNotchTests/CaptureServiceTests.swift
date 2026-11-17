//
//  CaptureServiceTests.swift
//  PokeNotchTests
//

import Testing
@testable import PokeNotch

struct CaptureServiceTests {
    @Test func probabilityIsBounded() {
        for rate in [0, 3, 45, 90, 190, 255, 999] {
            let p = CaptureService.probability(captureRate: rate)
            #expect(p >= 0.05 && p <= 0.95)
        }
    }

    @Test func higherCaptureRateIsEasier() {
        let easy = CaptureService.probability(captureRate: 255)
        let mid = CaptureService.probability(captureRate: 45)
        let hard = CaptureService.probability(captureRate: 3)
        #expect(easy > mid)
        #expect(mid > hard)
    }

    @Test func percentMatchesProbability() {
        #expect(CaptureService.percent(captureRate: 255) == 95)
        #expect(CaptureService.percent(captureRate: 0) == 5)
        let mid = CaptureService.percent(captureRate: 45)
        #expect(mid > 5 && mid < 95)
    }

    @Test func wobbleCounts() {
        #expect(CaptureService.wobbles(captureRate: 45, caught: true) == 3)
        #expect(CaptureService.wobbles(captureRate: 255, caught: false) >= 0)
        #expect(CaptureService.wobbles(captureRate: 3, caught: false) <= 2)
    }
}
