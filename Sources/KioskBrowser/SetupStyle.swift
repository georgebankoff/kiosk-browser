import AppKit
import SwiftUI

struct TabBrand: View {
    let isPink: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let url = Bundle.main.url(forResource: isPink ? "CatMarkPink" : "CatMark", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                    .frame(width: 30, height: 28)
                    .accessibilityHidden(true)
            }
            Text("Tab").font(.system(size: 17, weight: .semibold))
        }
    }
}

struct PrimaryActionButtonStyle: ButtonStyle {
    let color: NSColor
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Color.white : Color.secondary)
            .background(Color(nsColor: isEnabled
                ? (configuration.isPressed ? color.blended(withFraction: 0.2, of: .black) ?? color : color)
                : AppTheme.surfaceBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct QuietActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(nsColor: configuration.isPressed || !isEnabled ? .tertiaryLabelColor : .secondaryLabelColor))
    }
}
