import SwiftUI
import KioskCore

struct SetupView: View {
    @ObservedObject var store: SettingsStore
    var start: () -> Void
    private let accent = Color(nsColor: .systemBlue)

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Toggle("Restrict websites", isOn: $store.settings.restrictNavigation)
                    TextEditor(text: $store.settings.allowedDomains)
                        .font(.system(.body, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 76)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
                        .accessibilityLabel("Permitted domains")
                        .help("One domain per line. Subdomains are included.")
                    Text("First website opens on start.").font(.callout).foregroundStyle(.secondary)
                    if !store.settings.restrictNavigation && store.settings.allowedDomains.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        TextField("Start page", text: $store.settings.startAddress).textFieldStyle(.roundedBorder)
                    }
                }

                Section {
                    LabeledContent("Time limit") {
                        HStack(spacing: 6) {
                            TextField("0", value: $store.settings.durationMinutes, format: .number.grouping(.never))
                                .textFieldStyle(.roundedBorder)
                                .labelsHidden()
                                .frame(width: 56)
                                .accessibilityLabel("Session length in minutes")
                            Text("min · 0 = unlimited").foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Prevent ⌘ Tab", isOn: $store.settings.preventAppSwitching)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            Divider()
            HStack {
                Text("Exit: \(store.shortcuts[.endSession].display)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Start", action: start)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding(20)
        }
        .tint(accent)
        .background(Color(nsColor: .windowBackgroundColor))
        .preferredColorScheme(.dark)
        .frame(minWidth: 520, minHeight: 380)
    }
}
