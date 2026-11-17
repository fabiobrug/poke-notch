//
//  KeyEventClassifierTests.swift
//  PokeNotchTests
//

import CoreGraphics
import Testing
@testable import PokeNotch

struct KeyEventClassifierTests {
    @Test func countsPrintableCharacters() {
        #expect(KeyEventClassifier.printableCount(inString: "a") == 1)
        #expect(KeyEventClassifier.printableCount(inString: "hello") == 5)
        #expect(KeyEventClassifier.printableCount(inString: "café") == 4)
    }

    @Test func spaceCountsButControlCharsDoNot() {
        #expect(KeyEventClassifier.printableCount(inString: " ") == 1)
        #expect(KeyEventClassifier.printableCount(inString: "\n") == 0) // return
        #expect(KeyEventClassifier.printableCount(inString: "\t") == 0) // tab
        #expect(KeyEventClassifier.printableCount(inString: "\u{7F}") == 0) // delete
        #expect(KeyEventClassifier.printableCount(inString: "\u{1B}") == 0) // escape
    }

    @Test func mixedContentCountsOnlyPrintable() {
        // "hi\n" -> h, i count; newline doesn't.
        #expect(KeyEventClassifier.printableCount(inString: "hi\n") == 2)
    }

    @Test func emptyIsZero() {
        #expect(KeyEventClassifier.printableCount(inString: "") == 0)
    }

    private func keyDown(_ text: String, autorepeat: Bool) -> CGEvent? {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true) else { return nil }
        let units = Array(text.utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        event.setIntegerValueField(.keyboardEventAutorepeat, value: autorepeat ? 1 : 0)
        return event
    }

    @Test func realKeyDownCounts() throws {
        let event = try #require(keyDown("a", autorepeat: false))
        #expect(KeyEventClassifier.printableCount(in: event) == 1)
    }

    @Test func heldKeyRepeatsDoNotCount() throws {
        let event = try #require(keyDown("a", autorepeat: true))
        #expect(KeyEventClassifier.isAutorepeat(event))
        #expect(KeyEventClassifier.printableCount(in: event) == 0)
    }
}
