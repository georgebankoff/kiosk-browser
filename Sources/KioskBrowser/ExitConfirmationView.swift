import SwiftUI

struct ExitConfirmationView: View {
    @ObservedObject private var theme = AppTheme.shared
    var finish: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("End this session?").font(.headline)
            Text("Return to setup. Your login data and zoom will be kept.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("End session") { finish(true) }
                Spacer()
                Button("Continue session") { finish(false) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 420)
        .background(AppTheme.background)
        .tint(theme.accent)
        .preferredColorScheme(.dark)
        .onExitCommand { finish(false) }
    }
}
