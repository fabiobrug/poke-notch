//
//  PartnerSprite.swift
//  PokeNotch
//
//  The partner as it lives in the notch, animated like a following Pokémon in the
//  games: it paces back and forth while you type fast, sways to music, breathes
//  slowly when asleep, hops on commits — and talks with EMOTE BALLOONS ("!", "Zz",
//  a music note, a heart, "…"), the way followers do in HeartGold/SoulSilver.
//

import SwiftUI

/// The animated partner. `compact` = the collapsed notch (tiny balloons, small moves).
struct PartnerSprite: View {
    let path: String?
    var size: CGFloat
    var activity: CompanionActivity = .idle
    var bounceTick = 0
    var hopTick = 0
    /// A one-shot bubble (pet, level up, battle won…) that wins over the mood's own.
    var reaction: PartnerReaction? = nil
    var animationsEnabled = true
    var trimmed = true
    /// Bubble size: 16 = one point per pixel of the 16×16 art.
    var balloonSize: CGFloat = 16
    /// How far above the sprite's top the bubble starts (fraction of its size);
    /// the notch has almost no headroom, the Partner screen has plenty.
    var balloonLift: CGFloat = 0.25
    /// How far it paces left/right while running.
    var paceDistance: CGFloat = 5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moving: Bool { animationsEnabled && !reduceMotion }

    /// The clock only ticks for the animations that need it (no idle CPU).
    private var needsClock: Bool {
        guard moving else { return false }
        if reaction?.isShowing(at: Date()) == true { return true }
        switch activity {
        case .running, .dancing, .napping, .sleeping, .celebrating, .waking: return true
        default: return false
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsClock)) { timeline in
            frame(at: timeline.date)
        }
    }

    private func frame(at date: Date) -> some View {
        let t = date.timeIntervalSinceReferenceDate
        let oneShot = reaction.flatMap { r in r.appearance(at: moving ? date : r.at.addingTimeInterval(EmotePop.settleTime)).map { (r, $0) } }
        let mood = oneShot == nil ? EmoteKind.for(activity) : nil
        let motion = Motion(activity: activity, t: moving ? t : 0, pace: paceDistance, size: size)

        return SpriteImage(path: path, size: size, trimmed: trimmed, grounded: true)
            // Facing the way it's running (sprites face left by default).
            .scaleEffect(x: motion.facingRight ? -1 : 1, y: 1)
            .scaleEffect(x: motion.squashX, y: motion.squashY, anchor: .bottom)
            .rotationEffect(.degrees(motion.tilt), anchor: .bottom)
            .offset(x: motion.dx, y: motion.dy)
            .saturation(activity.isResting ? 0.65 : 1)
            .brightness(activity == .sleeping ? -0.12 : (activity == .busy ? -0.05 : 0))
            // Calm states keep the cheap built-in bob; clock-driven states move above.
            .pokemonIdle(amplitude: size / 26, period: 2.2,
                         enabled: moving && (activity == .idle || activity == .typing))
            .pokemonBounce(on: bounceTick, scale: 1.1, anchor: .bottom)
            .pokemonHop(on: hopTick, height: size / 5)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
            .overlay(alignment: .bottom) {
                if activity == .running, moving {
                    DustPuffs(phase: motion.cycle, size: size)
                        .offset(x: motion.dx + (motion.facingRight ? -size * 0.35 : size * 0.35))
                }
            }
            .overlay(alignment: .topTrailing) {
                Group {
                    if let shot = oneShot {
                        EmoteBalloon(kind: shot.0.kind, size: balloonSize,
                                     phase: (date.timeIntervalSince(shot.0.at) / 1.2).truncatingRemainder(dividingBy: 1))
                            .scaleEffect(shot.1.scale, anchor: UnitPoint(x: 0.25, y: 1))
                            .opacity(shot.1.opacity)
                    } else if let mood {
                        EmoteBalloon(kind: mood, size: balloonSize, phase: (t / 1.6).truncatingRemainder(dividingBy: 1))
                            .transition(.scale(scale: 0.2, anchor: UnitPoint(x: 0.25, y: 1)).combined(with: .opacity))
                    }
                }
                .offset(x: balloonSize * 0.55 + motion.dx, y: -balloonSize * balloonLift + motion.dy)
                .allowsHitTesting(false)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: mood)
            .animation(.easeInOut(duration: 0.35), value: activity)
    }

    /// Clock-driven pose for the current activity.
    private struct Motion {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        var tilt: Double = 0
        var squashX: CGFloat = 1
        var squashY: CGFloat = 1
        var facingRight = false
        var cycle: Double = 0

        init(activity: CompanionActivity, t: TimeInterval, pace: CGFloat, size: CGFloat) {
            switch activity {
            case .running:
                // Pace left ↔ right with quick little steps.
                let period = 1.4
                cycle = (t / period).truncatingRemainder(dividingBy: 1)
                dx = pace * CGFloat(sin(cycle * 2 * .pi))
                facingRight = cos(cycle * 2 * .pi) > 0
                let step = abs(sin(t * 2 * .pi / 0.28))
                dy = -CGFloat(step) * size * 0.07
                tilt = facingRight ? 6 : -6
            case .dancing:
                // Sway to the beat.
                let beat = t * 2 * .pi / 0.9
                tilt = 7 * sin(beat)
                dy = -CGFloat(abs(sin(beat))) * size * 0.06
                facingRight = sin(beat / 4) > 0
            case .napping, .sleeping:
                // Slow breathing, settled low.
                let breath = sin(t * 2 * .pi / 3.2)
                squashY = 0.92 + 0.03 * CGFloat(breath)
                squashX = 1.02 - 0.015 * CGFloat(breath)
            case .celebrating, .waking:
                // Bouncy squash & stretch.
                let b = abs(sin(t * 2 * .pi / 0.5))
                squashY = 1 + 0.08 * CGFloat(b)
                squashX = 1 - 0.05 * CGFloat(b)
            case .idle, .typing, .busy:
                break
            }
        }
    }
}

/// Two little dust clouds kicked up while running.
private struct DustPuffs: View {
    let phase: Double
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.06) {
            ForEach(0..<2, id: \.self) { i in
                let p = (phase * 2 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
                Circle()
                    .fill(Color.white.opacity(0.55 * (1 - p)))
                    .frame(width: size * (0.1 + 0.08 * p), height: size * (0.1 + 0.08 * p))
                    .offset(y: -size * 0.08 * p)
            }
        }
        .allowsHitTesting(false)
    }
}
