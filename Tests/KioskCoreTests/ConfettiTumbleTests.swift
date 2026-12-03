import CoreGraphics
import Testing
@testable import KioskCore

struct ConfettiTumbleTests {
    @Test func faceOnPaperPreservesCirclesAndRectangles() {
        let projection = ConfettiTumble.projection(pitch: 0, yaw: 0, roll: 0)
        #expect(projection.transform == .identity)
        #expect(projection.facing == 1)
    }

    @Test func paperForeshortensAndTurnsOverOnBothAxes() {
        let tiltedX = ConfettiTumble.projection(pitch: .pi / 3, yaw: 0, roll: 0)
        let tiltedY = ConfettiTumble.projection(pitch: 0, yaw: .pi / 3, roll: 0)
        #expect(abs(tiltedX.transform.d - 0.5) < 0.000001)
        #expect(abs(tiltedY.transform.a - 0.5) < 0.000001)
        #expect(ConfettiTumble.projection(pitch: .pi, yaw: 0, roll: 0).facing < 0)
        #expect(ConfettiTumble.projection(pitch: 0, yaw: .pi, roll: 0).facing < 0)
    }

    @Test func projectedAreaMatchesFacingWhilePaperRolls() {
        for pitch: CGFloat in [0, 0.7, .pi / 2, .pi] {
            for yaw: CGFloat in [0, 1.2, .pi] {
                for roll: CGFloat in [0, 0.4, 2.5] {
                    let projection = ConfettiTumble.projection(pitch: pitch, yaw: yaw, roll: roll)
                    let t = projection.transform
                    #expect(abs(t.a * t.d - t.b * t.c - projection.facing) < 0.000001)
                }
            }
        }
    }
}
