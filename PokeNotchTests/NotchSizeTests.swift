//
//  NotchSizeTests.swift
//  PokeNotchTests
//
//  The collapsed notch follows the physical notch in every display mode: macOS's
//  "More Space" / "Larger Text" scaling changes how many points the cut-out covers.
//

import CoreGraphics
import Testing
@testable import PokeNotch

struct NotchSizeTests {
    @Test func defaultScalingKeepsTheClassicSize() throws {
        // A 13" MacBook Air at "Default": 1470 pt wide, menu bars 646 + 645 pt.
        let notch = try #require(WindowManager.hardwareNotchSize(screenWidth: 1470, safeTop: 32, leftArea: 646, rightArea: 645))
        #expect(notch == CGSize(width: 179, height: 32))
        #expect(WindowManager.collapsedSize(forNotch: notch) == CGSize(width: 184, height: 32))
    }

    @Test func moreSpaceMakesTheNotchBiggerInPoints() throws {
        // The same cut-out at "More Space" (1710 pt wide): it covers more points.
        let notch = try #require(WindowManager.hardwareNotchSize(screenWidth: 1710, safeTop: 37, leftArea: 750, rightArea: 752))
        #expect(WindowManager.collapsedSize(forNotch: notch) == CGSize(width: 213, height: 37))
    }

    @Test func largerTextMakesItSmaller() throws {
        let notch = try #require(WindowManager.hardwareNotchSize(screenWidth: 1280, safeTop: 28, leftArea: 562, rightArea: 562))
        #expect(WindowManager.collapsedSize(forNotch: notch) == CGSize(width: 161, height: 28))
    }

    @Test func noNotchNoSize() {
        // An external display: no safe area, no menu bar areas.
        #expect(WindowManager.hardwareNotchSize(screenWidth: 1920, safeTop: 0, leftArea: nil, rightArea: nil) == nil)
        #expect(WindowManager.hardwareNotchSize(screenWidth: 1920, safeTop: 24, leftArea: 0, rightArea: 0) == nil)
    }
}

/// Every collapsed state keeps its wings (the part outside the notch) whatever
/// the display mode, so its icons never slide under the real notch.
struct NotchWingsTests {
    @Test func defaultScalingIsUnchanged() {
        #expect(NotchWings.width(250, around: 184) == 250)                       // music
        #expect(EventCountdownChipMetrics.eventOnlyBodyWidth(baseWidth: 184) == 300)
        #expect(EventCountdownChipMetrics.musicComboLeftAnchorWidth(baseWidth: 184) == 292)
    }

    @Test func moreSpaceKeepsTheSameWings() {
        // "More Space": the notch is ~225 pt; the music state keeps its 33 pt wings.
        #expect(NotchWings.width(250, around: 225) == 291)
        #expect(EventCountdownChipMetrics.eventOnlyBodyWidth(baseWidth: 225) == 341)
        // "Larger Text": a smaller notch, the same wings.
        #expect(NotchWings.width(250, around: 161) == 227)
    }

    @Test func aStateNarrowerThanTheNotchIsJustTheNotch() {
        #expect(NotchWings.width(120, around: 225) == 225)
    }
}
