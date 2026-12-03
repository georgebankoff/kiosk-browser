import Foundation
import CoreGraphics

/// Orthographic projection of a thin sheet rotated around all three axes.
public enum ConfettiTumble {
    public static func projection(pitch: CGFloat, yaw: CGFloat, roll: CGFloat)
        -> (transform: CGAffineTransform, facing: CGFloat) {
        let cp = cos(pitch), sp = sin(pitch)
        let cy = cos(yaw), sy = sin(yaw)
        let cr = cos(roll), sr = sin(roll)
        return (CGAffineTransform(a: cy * cr, b: cy * sr,
                                  c: sp * sy * cr - cp * sr,
                                  d: sp * sy * sr + cp * cr,
                                  tx: 0, ty: 0), cp * cy)
    }
}
