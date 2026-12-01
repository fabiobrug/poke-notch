//
//  ScrollGestureTests.swift
//  PokeNotchTests
//
//  The notch's swipe (down opens, up closes) follows the fingers whatever the
//  Mac's "natural scrolling" setting, and only the top strip of the open notch
//  takes it (its lists get their own scrolling).
//

import AppKit
import Testing
@testable import PokeNotch

struct ScrollGestureTests {
    @Test func fingersDownIsDownWithOrWithoutNaturalScrolling() {
        // Natural scrolling: macOS reports the content moving with the fingers (+).
        #expect(WindowManager.fingerDelta(30, inverted: true, precise: true) < 0)
        // Classic scrolling: the content moves against the fingers (−).
        #expect(WindowManager.fingerDelta(-30, inverted: false, precise: true) < 0)
    }

    @Test func fingersUpIsUpWithOrWithoutNaturalScrolling() {
        #expect(WindowManager.fingerDelta(-30, inverted: true, precise: true) > 0)
        #expect(WindowManager.fingerDelta(30, inverted: false, precise: true) > 0)
    }

    @Test func onlyTheTopStripOfTheOpenNotchTakesTheSwipe() {
        let notch = NSRect(x: 100, y: 500, width: 540, height: 282)   // top at y = 782
        #expect(WindowManager.isOverTopStrip(NSPoint(x: 370, y: 775), of: notch))     // camera / menu
        #expect(WindowManager.isOverTopStrip(NSPoint(x: 370, y: 782 - WindowManager.topStripHeight), of: notch))
        #expect(!WindowManager.isOverTopStrip(NSPoint(x: 370, y: 650), of: notch))    // a list below
        #expect(!WindowManager.isOverTopStrip(NSPoint(x: 90, y: 775), of: notch))     // beside the notch
    }
}
