//
//  IdleAnimations.swift
//  PokeNotch
//
//  Small, low-cost SwiftUI animations for the companion. Idle is a gentle breath
//  anchored at the feet; reactions are one-shot. All animations respect Reduce Motion and pause when
//  disabled, to protect battery.
//

import SwiftUI

/// Idle "breathing": a slight squash-and-stretch anchored at the feet, so the
/// Pokémon stays planted on its platform (a vertical bob made them look like they
/// were floating). Clock-driven (`LoopingPhase`), never `repeatForever`.
private struct IdleBreath: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var amplitude: CGFloat = 2
    var period: Double = 2.2
    var enabled: Bool = true

    func body(content: Content) -> some View {
        let active = enabled && !reduceMotion
        // `amplitude` used to be points of bob; map it to a few % of stretch.
        let k = min(max(amplitude, 0), 4) * 0.012
        // The whole breath is a few pixels in over a second: 15 steps look the same as
        // 30, and this one runs all day.
        LoopingPhase(period: period, active: active, fps: 15) { p in
            content.scaleEffect(x: 1 - k * 0.5 * p, y: 1 + k * p, anchor: .bottom)
        }
    }
}

/// A one-shot bounce (e.g. on XP gain), keyed to a changing trigger value.
private struct BounceOnChange<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Value
    var scale: CGFloat = 1.18
    var anchor: UnitPoint = .center

    @State private var bounced = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(bounced ? scale : 1, anchor: anchor)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) { bounced = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(220))
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { bounced = false }
                }
            }
    }
}

/// One-shot hop (a little jump) whenever `trigger` changes — commits, pets, waking.
private struct HopOnChange<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Value
    var height: CGFloat = 7

    @State private var up = false

    func body(content: Content) -> some View {
        content
            .offset(y: up ? -height : 0)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                withAnimation(.spring(response: 0.18, dampingFraction: 0.55)) { up = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(190))
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { up = false }
                }
            }
    }
}

extension View {
    /// One-shot hop whenever `trigger` changes.
    func pokemonHop<Value: Equatable>(on trigger: Value, height: CGFloat = 7) -> some View {
        modifier(HopOnChange(trigger: trigger, height: height))
    }

    /// Continuous idle bob. Disable to fully stop the animation (locked screen, inactive).
    func pokemonIdle(amplitude: CGFloat = 2, period: Double = 2.2, enabled: Bool = true) -> some View {
        modifier(IdleBreath(amplitude: amplitude, period: period, enabled: enabled))
    }

    /// One-shot bounce whenever `trigger` changes.
    func pokemonBounce<Value: Equatable>(on trigger: Value, scale: CGFloat = 1.18, anchor: UnitPoint = .center) -> some View {
        modifier(BounceOnChange(trigger: trigger, scale: scale, anchor: anchor))
    }
}
