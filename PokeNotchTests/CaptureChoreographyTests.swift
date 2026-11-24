//
//  CaptureChoreographyTests.swift
//  PokeNotchTests
//

import CoreGraphics
import Testing
@testable import PokeNotch

struct CaptureChoreographyTests {
    /// The notch's capture arena (540×242 content, minus padding and the command bar).
    let geometry = CaptureGeometry(size: CGSize(width: 512, height: 176))

    private func samples(_ plan: CaptureChoreography, step: Double = 1.0 / 120) -> [Double] {
        Array(stride(from: 0, through: plan.total + 0.2, by: step))
    }

    @Test func catchAlwaysRocksThreeTimes() {
        #expect(CaptureChoreography(outcome: .caught, shakes: 0).shakes == 3)
        #expect(CaptureChoreography(outcome: .caught, shakes: 7).shakes == 3)
        #expect(CaptureChoreography(outcome: .brokeFree, shakes: -2).shakes == 0)
        #expect(CaptureChoreography(outcome: .brokeFree, shakes: 2).shakes == 2)
        #expect(CaptureChoreography(outcome: .fled, shakes: 9).shakes == 3)
    }

    @Test func snappyLikeTheGames() {
        let caught = CaptureChoreography(outcome: .caught, shakes: 3)
        #expect(caught.total >= 2 && caught.total <= 4)
        let quickEscape = CaptureChoreography(outcome: .brokeFree, shakes: 0)
        #expect(quickEscape.total >= 2 && quickEscape.total < caught.total)
        // Every extra rock costs one shake's time.
        let oneRock = CaptureChoreography(outcome: .brokeFree, shakes: 1)
        #expect(abs(oneRock.total - quickEscape.total - CaptureChoreography.Timing.shake) < 1e-9)
        // Running away comes after the break-out.
        let fled = CaptureChoreography(outcome: .fled, shakes: 0)
        #expect(fled.total > quickEscape.total)
    }

    @Test func stagesRunInGameOrder() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        var order: [CaptureChoreography.Stage] = []
        for t in samples(plan) where order.last != plan.stage(at: t) {
            order.append(plan.stage(at: t))
        }
        #expect(order == [.windup, .flight, .recoil, .absorb, .drop, .pause,
                          .shake(0), .shake(1), .shake(2), .click, .stars, .done])

        let fled = CaptureChoreography(outcome: .fled, shakes: 1)
        var fledOrder: [CaptureChoreography.Stage] = []
        for t in samples(fled) where fledOrder.last != fled.stage(at: t) {
            fledOrder.append(fled.stage(at: t))
        }
        #expect(fledOrder == [.windup, .flight, .recoil, .absorb, .drop, .pause, .shake(0), .burst, .flee, .done])
    }

    @Test func throwIsALobWithSpin() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        let start = plan.frame(at: plan.flightStart, in: geometry)
        #expect(start.ballVisible)
        #expect(start.ballCenter == geometry.launch)
        // The arc rises above both ends of the throw.
        let top = samples(plan).filter { plan.stage(at: $0) == .flight }
            .map { plan.frame(at: $0, in: geometry).ballCenter.y }.min() ?? .infinity
        #expect(top < geometry.hit.y && top < geometry.launch.y)
        // Spinning in flight, upright again when it strikes.
        let mid = plan.frame(at: plan.flightStart + CaptureChoreography.Timing.flight / 2, in: geometry)
        #expect(mid.ballAngle > 180)
        #expect(plan.frame(at: plan.flightStart / 2, in: geometry).ballVisible == false)
    }

    @Test func pokemonIsPulledIntoTheOpenBall() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        let opened = plan.frame(at: plan.absorbStart + 0.1, in: geometry)
        #expect(opened.lidOpen > 0.9)
        #expect(opened.flash != nil)
        #expect(opened.wildEnergy > 0.5)
        // Shrinking toward the mouth, then gone before the ball drops.
        let mid = plan.frame(at: plan.absorbStart + 0.3, in: geometry)
        #expect(mid.wildScale < 1 && mid.wildScale > 0)
        #expect(mid.beam > 0)
        let shut = plan.frame(at: plan.dropStart, in: geometry)
        #expect(shut.wildHidden)
        #expect(shut.lidOpen == 0)
    }

    @Test func ballLandsAndStaysOnTheGround() {
        let r = geometry.ballSize / 2
        for outcome in [CaptureChoreography.Outcome.caught, .brokeFree, .fled] {
            let plan = CaptureChoreography(outcome: outcome, shakes: 3)
            for t in samples(plan) where t >= plan.dropStart {
                let f = plan.frame(at: t, in: geometry)
                guard f.ballVisible else { continue }
                let bottom = f.ballCenter.y + r * f.ballScale
                // Never sinks into the floor…
                #expect(bottom <= geometry.rest.y + 0.01, "t=\(t)")
                // …and from the landing on, it sits on it (only bounces lift it).
                if t >= plan.landTime, plan.stage(at: t) != .burst {
                    #expect(abs(bottom - geometry.rest.y) < 0.5, "t=\(t)")
                }
            }
        }
        // It bounces after the fall.
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        let bounceTop = plan.frame(at: plan.dropStart + CaptureChoreography.Timing.fall + CaptureChoreography.Timing.bounce1 / 2,
                                   in: geometry)
        #expect(bounceTop.ballCenter.y < geometry.rest.y - r - 5)
    }

    @Test func rocksTiltBothWaysWithTheButtonBlinking() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        var angles: [Double] = []
        for t in samples(plan) {
            let f = plan.frame(at: t, in: geometry)
            if case .shake = plan.stage(at: t) {
                angles.append(f.ballAngle)
            } else {
                #expect(f.buttonRed == 0, "button lit outside the rocks at t=\(t)")
            }
        }
        #expect((angles.min() ?? 0) < -15)
        #expect((angles.max() ?? 0) > 10)
        let rocking = plan.frame(at: plan.shakesStart + 0.1, in: geometry)
        #expect(rocking.buttonRed == 1)
        let resting = plan.frame(at: plan.shakesStart + 0.4, in: geometry)
        #expect(resting.buttonRed == 0)
        #expect(resting.ballAngle == 0)
        // A pause on the ground before the first rock.
        #expect(plan.shakesStart - plan.landTime >= 0.2)
    }

    @Test func catchClicksWithStarsAndStaysSealed() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        let click = plan.frame(at: plan.resolveTime + 0.05, in: geometry)
        #expect(click.buttonFlash > 0)
        let stars = plan.frame(at: plan.resolveTime + CaptureChoreography.Timing.click + 0.1, in: geometry)
        #expect(stars.stars != nil)
        let end = plan.frame(at: plan.total + 1, in: geometry)
        #expect(end.ballVisible && end.locked == 1 && end.stars == nil && end.wildHidden)
    }

    @Test func escapeBurstsTheBallAndThePokemonReturns() {
        let plan = CaptureChoreography(outcome: .brokeFree, shakes: 2)
        for t in samples(plan) {
            #expect(plan.frame(at: t, in: geometry).stars == nil)
        }
        let burst = plan.frame(at: plan.resolveTime + 0.2, in: geometry)
        #expect(burst.lidFly > 0.5)
        #expect(burst.wildScale > 0.5 && !burst.wildHidden)
        let end = plan.frame(at: plan.total + 0.1, in: geometry)
        #expect(end == CaptureFrame(), "back to the plain encounter")

        let fled = CaptureChoreography(outcome: .fled, shakes: 0)
        let running = fled.frame(at: fled.fleeStart + 0.3, in: geometry)
        #expect(running.wildFacingAway && running.wildOffset.width > 10)
        #expect(fled.frame(at: fled.total + 0.1, in: geometry).wildOpacity == 0)
    }

    @Test func nothingMovesBeforeTheThrow() {
        let plan = CaptureChoreography(outcome: .caught, shakes: 3)
        #expect(plan.frame(at: -1, in: geometry) == CaptureFrame())
    }

    @Test func breakFreeLinesFollowTheGames() {
        #expect(CaptureChoreography.breakFreeLine(shakes: 0) == "Oh no! The Pokémon broke free!")
        #expect(CaptureChoreography.breakFreeLine(shakes: 1) == "Aww! It appeared to be caught!")
        #expect(CaptureChoreography.breakFreeLine(shakes: 2) == "Aargh! Almost had it!")
        #expect(CaptureChoreography.breakFreeLine(shakes: 3) == "Gah! It was so close, too!")
    }

    @Test func ballNames() {
        #expect(PokeballStyle.poke.throwLine == "You threw a Poké Ball!")
        #expect(PokeballStyle.ultra.throwLine == "You threw an Ultra Ball!")
        #expect(PokeballStyle.master.throwLine == "You threw the Master Ball!")
        #expect(PokeballStyle.premier.throwLine == "You threw a Premier Ball!")
    }
}
