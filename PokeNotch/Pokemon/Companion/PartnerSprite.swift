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

/// The little speech-balloon emotes followers show in the games.
enum EmoteKind: Equatable {
    case exclaim, sleep, music, heart, ellipsis

    static func `for`(_ activity: CompanionActivity) -> EmoteKind? {
        switch activity {
        case .sleeping, .napping: .sleep
        case .waking: .exclaim
        case .celebrating, .dancing: .music
        case .busy: .ellipsis
        case .idle, .typing, .running: nil
        }
    }
}

/// White balloon with a black outline and a tail — the emote itself is drawn inside.
struct EmoteBalloon: View {
    let kind: EmoteKind
    var size: CGFloat = 12
    /// 0…1 clock phase for the little animations inside (Zz drift, note bob).
    var phase: Double = 0

    var body: some View {
        ZStack {
            BalloonShape()
                .fill(Color.white)
            BalloonShape()
                .stroke(Color.black.opacity(0.85), lineWidth: max(0.75, size / 14))
            glyph
                .offset(y: -size * 0.08)
        }
        .frame(width: size, height: size * 1.05)
        .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var glyph: some View {
        let ink = Color(red: 0.1, green: 0.1, blue: 0.14)
        switch kind {
        case .exclaim:
            Text("!")
                .font(.system(size: size * 0.78, weight: .black, design: .rounded))
                .foregroundStyle(Color(red: 0.86, green: 0.15, blue: 0.15))
        case .sleep:
            HStack(alignment: .bottom, spacing: 0) {
                Text("Z").font(.system(size: size * 0.5, weight: .black, design: .rounded))
                Text("z").font(.system(size: size * 0.38, weight: .black, design: .rounded))
                    .offset(y: -size * 0.12 * (0.5 + 0.5 * sin(phase * 2 * .pi)))
            }
            .foregroundStyle(Color(red: 0.2, green: 0.3, blue: 0.62))
        case .music:
            Image(systemName: "music.note")
                .font(.system(size: size * 0.55, weight: .black))
                .foregroundStyle(ink)
                .rotationEffect(.degrees(-10 + 20 * sin(phase * 2 * .pi)))
        case .heart:
            Image(systemName: "heart.fill")
                .font(.system(size: size * 0.52, weight: .black))
                .foregroundStyle(Color(red: 0.9, green: 0.3, blue: 0.45))
                .scaleEffect(1 + 0.12 * sin(phase * 2 * .pi))
        case .ellipsis:
            Text("…")
                .font(.system(size: size * 0.6, weight: .black, design: .rounded))
                .foregroundStyle(ink)
        }
    }
}

/// Rounded balloon with a tail at the bottom-left (pointing at the Pokémon's head).
struct BalloonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.8)
        let r = min(body.width, body.height) * 0.28
        var p = Path(roundedRect: body, cornerRadius: r, style: .continuous)
        var tail = Path()
        tail.move(to: CGPoint(x: body.minX + body.width * 0.18, y: body.maxY - 0.5))
        tail.addLine(to: CGPoint(x: body.minX + body.width * 0.08, y: rect.maxY))
        tail.addLine(to: CGPoint(x: body.minX + body.width * 0.42, y: body.maxY - 0.5))
        tail.closeSubpath()
        p.addPath(tail)
        return p
    }
}

/// The animated partner. `compact` = the collapsed notch (tiny balloons, small moves).
struct PartnerSprite: View {
    let path: String?
    var size: CGFloat
    var activity: CompanionActivity = .idle
    var bounceTick = 0
    var hopTick = 0
    var petTick = 0
    var animationsEnabled = true
    var trimmed = true
    /// Balloon size; ~11 in the notch, bigger on the Partner screen.
    var balloonSize: CGFloat = 11
    /// How far it paces left/right while running.
    var paceDistance: CGFloat = 5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var heartShownAt: Date = .distantPast

    private var moving: Bool { animationsEnabled && !reduceMotion }

    /// The clock only ticks for the animations that need it (no idle CPU).
    private var needsClock: Bool {
        guard moving else { return false }
        switch activity {
        case .running, .dancing, .napping, .sleeping, .celebrating, .waking: return true
        default: return Date().timeIntervalSince(heartShownAt) < 2.4
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !needsClock)) { timeline in
            frame(at: timeline.date)
        }
        .onChange(of: petTick) { _, _ in heartShownAt = Date() }
    }

    private func frame(at date: Date) -> some View {
        let t = date.timeIntervalSinceReferenceDate
        let showHeart = date.timeIntervalSince(heartShownAt) < 2.4
        let emote: EmoteKind? = showHeart ? .heart : EmoteKind.for(activity)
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
                if let emote {
                    EmoteBalloon(kind: emote, size: balloonSize, phase: (t / 1.6).truncatingRemainder(dividingBy: 1))
                        .offset(x: balloonSize * 0.55 + motion.dx, y: -balloonSize * 0.35 + motion.dy)
                        .transition(.scale(scale: 0.2, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: emote)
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
