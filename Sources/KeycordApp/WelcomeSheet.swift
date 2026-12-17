import SwiftUI
import KeycordCore

/// Shown once, the first time the Keycord window opens on a new install.
struct WelcomeSheet: View {
    let state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Welcome to Keycord").font(.title2.weight(.semibold))
                    Text("See how you use every keyboard, mouse and trackpad on your desk.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Point(symbol: "lock", title: "Counts, never text",
                      detail: "How often each key and button is pressed. Never the order of keys, what you type or where the cursor goes.")
                Point(symbol: "keyboard.badge.ellipsis", title: "Every device on its own",
                      detail: "Each keyboard, mouse and trackpad gets its own statistics, with an overview of all of them.")
                Point(symbol: "internaldrive", title: "Stays on this Mac",
                      detail: "No account and no network. Exclude apps or pause counting at any time in Settings.")
                Point(symbol: "menubar.arrow.up.rectangle", title: "Lives in the menu bar",
                      detail: "Click its icon at the top right of the screen. Can’t see it, behind the notch or hidden by macOS? Open Keycord again from Spotlight or Finder to bring back this window, or show it in the Dock in Settings.")
            }

            GroupBox {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: state.access == .granted ? "checkmark.circle.fill" : "hand.raised.fill")
                        .font(.title2)
                        .foregroundStyle(state.access == .granted ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.access == .granted ? "Input Monitoring is allowed" : "Counting needs Input Monitoring")
                            .font(.callout.weight(.medium))
                        Text(state.access == .granted
                             ? "Keycord is counting. Statistics fill in as you work."
                             : "macOS asks once. If you said no before, turn Keycord on in System Settings › Privacy & Security › Input Monitoring.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if state.access != .granted {
                        Button(state.access == .unknown ? "Allow…" : "Open System Settings…") { state.requestAccess() }
                    }
                }
                .padding(6)
            }

            HStack {
                Text("Settings: ⌘, · Overview: ⌘0").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Get Started") { state.finishWelcome() }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .padding(24)
        .frame(width: 540)
    }

    struct Point: View {
        let symbol: String
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
        var body: some View {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol).font(.title3).foregroundStyle(.tint).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
