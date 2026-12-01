import AppKit
import SwiftUI
import KioskCore

struct SetupView: View {
    @ObservedObject var store: SettingsStore
    var start: () -> Void
    var showShortcuts: () -> Void
    @ObservedObject private var theme = AppTheme.shared
    private let footerControlHeight: CGFloat = 24

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Restrict websites", isOn: $store.settings.restrictNavigation)
                        TextEditor(text: $store.settings.allowedDomains)
                            .font(.system(.body, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(height: 76)
                            .background(AppTheme.input, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.border))
                            .accessibilityLabel("Permitted domains")
                            .help("One domain per line. Subdomains are included.")
                        Group {
                            if !store.settings.restrictNavigation && store.settings.allowedDomains.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                TextField("Start page", text: $store.settings.startAddress).textFieldStyle(.roundedBorder)
                            } else {
                                Text("One domain per line. The first opens on start.").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 26)
                    }
                    .padding(8)
                } label: {
                    sectionTitle("Websites")
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Time limit")
                            HStack(spacing: 6) {
                                TextField("0", value: $store.settings.durationMinutes, format: .number.grouping(.never))
                                    .textFieldStyle(.roundedBorder)
                                    .labelsHidden()
                                    .frame(width: 56)
                                    .accessibilityLabel("Session length in minutes")
                                Text("minutes")
                                Text("0 = unlimited").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        Toggle("Prevent ⌘ Tab", isOn: $store.settings.preventAppSwitching)
                        Toggle("Expand fullscreen past notch", isOn: $store.settings.expandFullscreenPastNotch)
                            .help("Use the full screen, including the area beside the camera notch. Applies to the next session.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                } label: {
                    sectionTitle("Session")
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recommended: turn off Notification Center, Mission Control, App Exposé, Show Desktop, fullscreen app switching, and Launchpad (if available).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Text("Applies to all apps.").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Trackpad Settings…") {
                                let url = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension?MoreGestures")!
                                NSWorkspace.shared.open(url)
                            }
                            .buttonStyle(.bordered)
                            .help("Open Trackpad → More Gestures to turn off system gestures.")
                            .accessibilityHint("Opens Trackpad settings to More Gestures.")
                        }
                    }
                    .padding(8)
                } label: {
                    sectionTitle("Trackpad gestures")
                }
            }
            .padding(20)

            Divider()
            ZStack {
                HStack {
                    Button(action: showShortcuts) {
                        Image(systemName: "keyboard.fill")
                            .resizable()
                            .frame(width: 40, height: footerControlHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(FooterIconButtonStyle(color: .systemGray))
                    .accessibilityLabel("Keyboard Shortcuts")
                    .help("Keyboard Shortcuts (⌘,)")
                    Spacer()
                    Button(action: start) {
                        PlayIcon()
                            .fill(style: FillStyle(eoFill: true))
                            .frame(width: 40, height: footerControlHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(FooterIconButtonStyle(color: theme.accentNSColor))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityLabel("Start Session")
                    .help("Start Session (Return)")
                }
                Text("Exit: \(store.shortcuts[.endSession].display)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .allowsHitTesting(false)
            }
            .frame(height: 32)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.checkbox)
        .controlSize(.regular)
        .tint(theme.accent)
        .background(AppTheme.background)
        .preferredColorScheme(.dark)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .padding(.bottom, 8)
    }
}

private struct PlayIcon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: rect.height * 0.18)
        path.move(to: CGPoint(x: rect.midX - rect.height * 0.15, y: rect.midY - rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.midX + rect.height * 0.3, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX - rect.height * 0.15, y: rect.midY + rect.height * 0.25))
        path.closeSubpath()
        return path
    }
}

private struct FooterIconButtonStyle: ButtonStyle {
    let color: NSColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(nsColor: configuration.isPressed ? color.blended(withFraction: 0.35, of: .black) ?? color : color))
    }
}
