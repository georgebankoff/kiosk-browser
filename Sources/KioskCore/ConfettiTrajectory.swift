import Foundation
import CoreGraphics

/// A paper particle in bottom-left display coordinates. Air resistance slows its
/// sideways launch while gravity turns its upward motion into a vertical fall.
public struct ConfettiTrajectory {
    public let origin: CGPoint
    public let velocity: CGVector
    public let gravity: CGFloat
    public let horizontalDrag: CGFloat

    public init(origin: CGPoint, velocity: CGVector, gravity: CGFloat, horizontalDrag: CGFloat) {
        self.origin = origin
        self.velocity = velocity
        self.gravity = gravity
        self.horizontalDrag = horizontalDrag
    }

    public func position(at time: TimeInterval) -> CGPoint {
        let t = CGFloat(max(0, time))
        let horizontalTravel = horizontalDrag > 0 ? -expm1(-horizontalDrag * t) / horizontalDrag : t
        return CGPoint(x: origin.x + velocity.dx * horizontalTravel,
                       y: origin.y + velocity.dy * t - gravity * t * t / 2)
    }
}
