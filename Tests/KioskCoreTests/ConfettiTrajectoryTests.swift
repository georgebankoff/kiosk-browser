import Foundation
import CoreGraphics
import Testing
@testable import KioskCore

struct ConfettiTrajectoryTests {
    @Test func opacityFadesOnDescentAndStopsAtHalf() {
        let path = ConfettiTrajectory(origin: .zero, velocity: CGVector(dx: 60, dy: 100),
                                     gravity: 100, horizontalDrag: 0.45)
        for time in [-1.0, 0.0, 0.5, 1.0] {
            #expect(path.fallingOpacity(at: time) == 1)
        }
        #expect(abs(path.fallingOpacity(at: 1 + sqrt(0.5)) - 0.75) < 0.000001)
        #expect(path.fallingOpacity(at: 2) == 0.5)
        #expect(path.fallingOpacity(at: 5) == 0.5)
        var previous: CGFloat = 1
        for time in stride(from: 1.0, through: 3.0, by: 0.05) {
            let opacity = path.fallingOpacity(at: time)
            #expect(opacity >= 0.5 && opacity <= previous)
            previous = opacity
        }
    }

    @Test func sideCannonsKeepMovingInwardDuringDescent() {
        for variation: CGFloat in [0.8, 1.0, 1.2] {
            let path = ConfettiTrajectory(origin: CGPoint(x: -8, y: 314),
                                         velocity: CGVector(dx: 700, dy: 980), gravity: 1120,
                                         horizontalDrag: ConfettiTrajectory.sideCannonHorizontalDrag * variation)
            let peak = Double(path.velocity.dy / path.gravity)
            let atPeak = path.position(at: peak)
            let before = path.position(at: peak - 0.4)
            let after = path.position(at: peak + 0.4)
            let incomingTravel = atPeak.x - before.x
            let descendingTravel = after.x - atPeak.x
            #expect(after.y < atPeak.y)
            #expect(descendingTravel > incomingTravel * 0.75)
            #expect(descendingTravel < incomingTravel)
        }
    }

    @Test func launchesFromNozzleThenRisesAndFalls() {
        let path = ConfettiTrajectory(origin: CGPoint(x: 16, y: 0), velocity: CGVector(dx: 1800, dy: 1200),
                                     gravity: 1000, horizontalDrag: 2.8)
        #expect(path.position(at: 0) == path.origin)
        #expect(path.position(at: 0.6).y < path.position(at: 1.2).y)
        #expect(path.position(at: 1.8).y < path.position(at: 1.2).y)
        let sidewaysAfterPeak = path.position(at: 2.4).x - path.position(at: 1.2).x
        let sidewaysBeforePeak = path.position(at: 1.2).x - path.origin.x
        #expect(sidewaysAfterPeak < sidewaysBeforePeak * 0.04)
    }

    @Test func opposingCannonsStayMirrored() {
        let left = ConfettiTrajectory(origin: CGPoint(x: 16, y: 0), velocity: CGVector(dx: 1800, dy: 1200),
                                     gravity: 1000, horizontalDrag: 2.8)
        let right = ConfettiTrajectory(origin: CGPoint(x: 1496, y: 0), velocity: CGVector(dx: -1800, dy: 1200),
                                      gravity: 1000, horizontalDrag: 2.8)
        for time in [0.0, 0.2, 0.8, 1.2, 2.4] {
            #expect(abs(left.position(at: time).x + right.position(at: time).x - 1512) < 0.00001)
            #expect(left.position(at: time).y == right.position(at: time).y)
        }
    }

    @Test func overheadShowerFallsWithoutSidewaysDrift() {
        let path = ConfettiTrajectory(origin: CGPoint(x: 756, y: 982), velocity: CGVector(dx: 0, dy: -120),
                                     gravity: 500, horizontalDrag: 2.8)
        for time in [0.1, 0.5, 1.0, 2.0] {
            #expect(path.position(at: time).x == 756)
            #expect(path.position(at: time).y < path.position(at: time - 0.1).y)
        }
    }

    @Test func velocitySpreadWidensStreamAwayFromNozzle() {
        let origin = CGPoint(x: 16, y: 0)
        let inner = ConfettiTrajectory(origin: origin, velocity: CGVector(dx: 1200, dy: 1200),
                                      gravity: 1000, horizontalDrag: 2.8)
        let outer = ConfettiTrajectory(origin: origin, velocity: CGVector(dx: 2200, dy: 1200),
                                      gravity: 1000, horizontalDrag: 2.8)
        let startWidth = outer.position(at: 0.05).x - inner.position(at: 0.05).x
        let peakWidth = outer.position(at: 1.2).x - inner.position(at: 1.2).x
        #expect(peakWidth > startWidth * 5)
    }
}
