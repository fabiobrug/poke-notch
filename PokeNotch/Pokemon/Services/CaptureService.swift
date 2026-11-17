//
//  CaptureService.swift
//  PokeNotch
//
//  Catch mechanic for wild encounters. The chance is derived from the species'
//  PokéAPI `capture_rate` (0–255): common Pokémon are easy, legendaries are hard.
//  Pure value logic — unit tested; the actual random roll happens in GameStore.
//

import Foundation

nonisolated enum CaptureService {
    static let defaultCaptureRate = 45

    /// Catch probability in [0.05, 0.95] from a 0–255 capture rate. Softened with a
    /// 0.45 exponent so common species aren't punishingly low and legendaries aren't
    /// literally impossible.
    static func probability(captureRate: Int) -> Double {
        let normalized = Double(min(max(captureRate, 0), 255)) / 255.0
        let softened = pow(normalized, 0.45)
        return min(0.95, max(0.05, softened))
    }

    /// A whole-percent chance for display (e.g. 46).
    static func percent(captureRate: Int) -> Int {
        Int((probability(captureRate: captureRate) * 100).rounded())
    }

    /// How many times the ball wobbles before resolving — 3 on a catch, fewer on a
    /// break-free (more wobbles = closer call).
    static func wobbles(captureRate: Int, caught: Bool) -> Int {
        if caught { return 3 }
        return min(2, Int((probability(captureRate: captureRate) * 3).rounded(.down)))
    }
}
