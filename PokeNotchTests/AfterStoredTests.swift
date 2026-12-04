//
//  AfterStoredTests.swift
//  PokeNotchTests
//
//  "Show PokeNotch" worked the wrong way round: on hid the notch, off showed one
//  that never opened. @Published sends before it stores, and the sink read the
//  setting back. `afterStored()` waits until the new value is stored.
//

import Combine
import Testing
@testable import PokeNotch

@MainActor
struct AfterStoredTests {
    final class Switch: ObservableObject {
        @Published var isOn = true
    }

    @Test func aPlainSinkReadsTheOldValueBack() {
        // The bug: read inside a plain sink, the switch is still where it was.
        let toggle = Switch()
        var readBack: [Bool] = []
        let sink = toggle.$isOn.dropFirst().sink { _ in readBack.append(toggle.isOn) }
        toggle.isOn = false
        #expect(readBack == [true])
        sink.cancel()
    }

    @Test func afterStoredReadsTheNewValueBack() async {
        let toggle = Switch()
        var bag: Set<AnyCancellable> = []
        let (sent, readBack): (Bool, Bool) = await withCheckedContinuation { done in
            toggle.$isOn.dropFirst().afterStored()
                .sink { sent in done.resume(returning: (sent, toggle.isOn)) }
                .store(in: &bag)
            toggle.isOn = false
        }
        #expect(sent == false)
        #expect(readBack == false)
    }

    @Test func switchingTwiceEndsWhereTheSwitchIs() async {
        // On, off, on in a row: every delivery reads the switch as it ends up.
        let toggle = Switch()
        toggle.isOn = false
        var bag: Set<AnyCancellable> = []
        let readBack: [Bool] = await withCheckedContinuation { done in
            var seen: [Bool] = []
            toggle.$isOn.dropFirst().afterStored()
                .sink { _ in
                    seen.append(toggle.isOn)
                    if seen.count == 2 { done.resume(returning: seen) }
                }
                .store(in: &bag)
            toggle.isOn = true
            toggle.isOn = false
        }
        #expect(readBack == [false, false])
    }
}
