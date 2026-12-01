import CoreGraphics

public enum KioskLayout {
    /// AppKit screen coordinates start at the bottom-left; reduce height to exclude only the notch band.
    public static func browserFrame(screenFrame: CGRect, safeAreaTop: CGFloat, keepBelowNotch: Bool) -> CGRect {
        guard keepBelowNotch, safeAreaTop.isFinite, safeAreaTop > 0, safeAreaTop < screenFrame.height else {
            return screenFrame
        }
        var frame = screenFrame
        frame.size.height -= safeAreaTop
        return frame
    }
}
