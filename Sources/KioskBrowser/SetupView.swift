import AppKit
import SwiftUI
import KioskCore

struct SetupView: View {
    @ObservedObject var store: SettingsStore
    var start: () -> Void
    var showShortcuts: () -> Void
    @ObservedObject private var theme = AppTheme.shared
    @SetupState private var editor: SetupEditor? = nil

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                TabBrand(isPink: theme.isPink)
                .padding(.top, 28)

                Text("Ready when you are.")
                    .font(.system(size: 28, weight: .medium))
                    .tracking(-1)
                    .padding(.top, 30)

                Button(action: start) {
                    ZStack {
                        HStack(spacing: 12) {
                            Text("Start session")
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 15, weight: .medium))
                        HStack {
                            Spacer()
                            Image(systemName: "return")
                                .font(.system(size: 13))
                                .opacity(0.55)
                        }
                        .padding(.horizontal, 18)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PrimaryActionButtonStyle(color: theme.accentNSColor))
                .keyboardShortcut(.defaultAction)
                .accessibilityLabel("Start Session")
                .padding(.top, 30)

                VStack(spacing: 0) {
                    Divider()
                    settingsRow("Websites", icon: "globe", value: websiteSummary, editor: .websites)
                    Divider()
                    settingsRow("Time limit", icon: "clock", value: timeSummary, editor: .timeLimit)
                    Divider()
                    settingsRow("Session options", icon: "slider.horizontal.3", value: optionsSummary, editor: .session)
                }
                .padding(.top, 28)
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 38)

            Divider()
            HStack {
                Button(action: showShortcuts) {
                    Label("Shortcuts", systemImage: "keyboard")
                        .font(.system(size: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(QuietActionButtonStyle())
                .accessibilityLabel("Keyboard Shortcuts")
                .help("Keyboard Shortcuts (⌘,)")
                Spacer()
                HStack(spacing: 10) {
                    Text("End session")
                    Text(store.shortcuts[.endSession].display)
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .frame(height: 58)
            .padding(.horizontal, 38)
        }
        .tint(theme.accent)
        .background(AppTheme.background)
        .preferredColorScheme(.dark)
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(item: $editor, onDismiss: { store.save() }) { selected in
            SetupEditorView(store: store, editor: selected)
        }
    }

    private var websiteSummary: String {
        guard store.settings.restrictNavigation else { return "Unrestricted" }
        let count = (try? NavigationPolicy(domains: store.settings.allowedDomains, restricted: false))?.domains.count ?? 0
        return "\(count) allowed"
    }

    private var timeSummary: String {
        store.settings.durationMinutes == 0 ? "Untimed" : "\(store.settings.durationMinutes) min"
    }

    private var optionsSummary: String {
        store.settings.preventAppSwitching || store.settings.expandFullscreenPastNotch ? "Custom" : "Default"
    }

    private func settingsRow(_ title: String, icon: String, value: String, editor: SetupEditor) -> some View {
        Button { self.editor = editor } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                Text(title).font(.system(size: 14))
                Spacer(minLength: 12)
                Text(value)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            .frame(height: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(SetupRowButtonStyle())
        .accessibilityLabel("\(title), \(value)")
    }
}

// Resolve the property wrapper explicitly when the SDK also exports a State macro.
private typealias SetupState<Value> = SwiftUI.State<Value>

private enum SetupEditor: String, Identifiable {
    case websites, timeLimit, session
    var id: String { rawValue }
    var title: String {
        switch self {
        case .websites: "Websites"
        case .timeLimit: "Time limit"
        case .session: "Session options"
        }
    }
}

private struct SetupEditorView: View {
    @ObservedObject var store: SettingsStore
    let editor: SetupEditor
    @ObservedObject private var theme = AppTheme.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(editor.title).font(.system(size: 18, weight: .semibold))
            Group {
                switch editor {
                case .websites: websites
                case .timeLimit: timeLimit
                case .session: sessionOptions
                }
            }
            HStack {
                Spacer()
                Button("Done") { store.save(); dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .tint(theme.accent)
        .background(AppTheme.background)
        .preferredColorScheme(.dark)
        .onExitCommand { store.save(); dismiss() }
    }

    private var websites: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Restrict websites", isOn: $store.settings.restrictNavigation)
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: $store.settings.allowedDomains)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(height: 100)
                    .background(AppTheme.input, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(AppTheme.border))
                    .accessibilityLabel("Permitted domains")
                Text("One domain per line. The first opens on start.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !store.settings.restrictNavigation && store.settings.allowedDomains.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                TextField("Start page", text: $store.settings.startAddress)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    private var timeLimit: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("0", value: $store.settings.durationMinutes, format: .number.grouping(.never))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                    .accessibilityLabel("Session length in minutes")
                Text("minutes")
            }
            Text("0 = unlimited").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var sessionOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 16) {
                Toggle("Prevent ⌘ Tab", isOn: $store.settings.preventAppSwitching)
                Toggle("Expand fullscreen past notch", isOn: $store.settings.expandFullscreenPastNotch)
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Text("Trackpad gestures").font(.system(size: 14, weight: .semibold))
                Text("Recommended: turn off Notification Center, Mission Control, App Exposé, Show Desktop, fullscreen app switching, and Launchpad (if available).")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("Applies to all apps.").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Trackpad Settings…") {
                        let url = URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension?MoreGestures")!
                        NSWorkspace.shared.open(url)
                    }
                    .accessibilityHint("Opens Trackpad settings to More Gestures.")
                }
            }
        }
    }
}

private struct SetupRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
