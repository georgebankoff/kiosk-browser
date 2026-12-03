import Foundation
import CoreGraphics

/// A paper particle in bottom-left display coordinates. Air resistance gradually
/// slows its launch while gravity curves its path downward.
public struct ConfettiTrajectory {
    /// Side cannons retain horizontal momentum through the descending arc.
    public static let sideCannonHorizontalDrag: CGFloat = 0.45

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

    /// Stay opaque on the way up, then gently fade to half opacity at the
    /// bottom of the display. Clamp there so visible pieces never fade away.
    public func fallingOpacity(at time: TimeInterval) -> CGFloat {
        guard gravity > 0 else { return 1 }
        let peakTime = max(0, velocity.dy / gravity)
        guard time > Double(peakTime) else { return 1 }
        let peakHeight = position(at: Double(peakTime)).y
        let descent = min(1, max(0, (peakHeight - position(at: time).y) / max(1, peakHeight)))
        let easedDescent = descent * descent * (3 - 2 * descent)
        return 1 - 0.5 * easedDescent
    }
}
