import SwiftUI
import AppKit

/// Launch screen: app icon, name, tagline, Continue. Shown on first run (and at every launch
/// if "Show welcome screen at launch" is on in Settings). See `WelcomePolicy`.
@MainActor
struct WelcomeView: View {
    let onContinue: () -> Void

    private static let appIcon: NSImage = {
        let url = Bundle.main.url(forResource: "AgentDock", withExtension: "icns")
            ?? AppResources.bundle.url(forResource: "AgentDock", withExtension: "icns")
        if let url,
           let image = NSImage(contentsOf: url) {
            return image
        }
        return NSApp.applicationIconImage
    }()

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(nsImage: Self.appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("AgentDock")
                    .font(.system(size: 34, weight: .bold))
                Text("All your terminal coding agents in one window, and a heads-up when one needs you.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            Button(action: onContinue) {
                Text("Continue")
                    .frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 8)
            Spacer()
            Text("You can show this screen at every launch in Settings (⌘,).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 820, minHeight: 520)
        .background(.background)
    }
}

#if DEBUG
#Preview("Welcome") {
    WelcomeView {}
        .frame(width: 900, height: 600)
}
#endif
