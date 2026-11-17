//
//  SmokeTests.swift
//  PokeNotchTests
//
//  Verifies the test target links against the app module.
//

import Testing
@testable import PokeNotch

struct SmokeTests {
    @Test func smoke() {
        #expect(NotchSettings.Defaults.showNotch == true)
    }
}
