//
//  KeyEventClassifier.swift
//  PokeNotch
//
//  Decides how many *printable characters* a key event represents — the only thing
//  PokeNotch ever derives from a keystroke. The produced string is inspected
//  transiently to count characters and is NEVER stored, logged, or transmitted.
//  Pure value logic; unit tested.
//

import Foundation
import CoreGraphics

nonisolated enum KeyEventClassifier {
    /// Counts printable characters in a raw unicode string (spaces count;
    /// control keys like return/tab/arrows/delete do not).
    static func printableCount(in scalars: [Unicode.Scalar]) -> Int {
        scalars.filter(isPrintable).count
    }

    static func printableCount(inString string: String) -> Int {
        printableCount(in: Array(string.unicodeScalars))
    }

    static func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
        // Space (U+0020) is a valid typed character; control chars are not.
        !CharacterSet.controlCharacters.contains(scalar)
    }

    /// Auto-repeat key-downs (a key held down) are not typing: they never count,
    /// otherwise holding one key would farm XP.
    static func isAutorepeat(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    }

    /// Extracts the count from a CGEvent's keyboard payload without retaining it.
    /// Held-key repeats count as zero.
    static func printableCount(in event: CGEvent) -> Int {
        guard !isAutorepeat(event) else { return 0 }
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &buffer)
        guard length > 0 else { return 0 }
        let string = String(utf16CodeUnits: buffer, count: length)
        // `string` is a transient local — counted and immediately discarded.
        return printableCount(inString: string)
    }
}
