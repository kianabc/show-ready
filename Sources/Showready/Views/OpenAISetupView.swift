#if os(macOS)
import SwiftUI
import AppKit
import ShowreadyCore

/// Walks someone with no OpenAI account through getting a working key:
/// account, credit, verification, key. Every step is one button that opens
/// the exact page, so nobody has to hunt through OpenAI's console.
struct OpenAISetupView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var checking = false
    @State private var result: (ok: Bool, text: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            WelcomeImage(height: 300)
                .padding([.horizontal, .top], -24)
            HStack(spacing: 12) {
                LogoView(size: 44)
                Text("Connect to OpenAI").font(.title2.weight(.semibold))
            }
            Text("Show Ready is free. AI edits use credit on your own OpenAI account: you pay only for what you use, about 3¢ a photo. No subscription.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Two separate cards so the two stages read as two stages.
            card {
                step(1, "Get an API key", detail: "Make a key on OpenAI, copy it, and paste it here.",
                     button: "Get API Key", url: OpenAILinks.apiKeys)
                HStack {
                    SecureField("Paste your key (starts with sk-)", text: $key)
                        .textFieldStyle(.roundedBorder)
                    if checking { ProgressView().controlSize(.small) }
                }
                .padding(.leading, 38)
                // Saved on its own a second after the last change: no Save button.
                .task(id: key) {
                    let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !k.isEmpty, k != store.apiKey else { return }
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    await checkAndSave()
                }
                if let r = result {
                    Label(r.text, systemImage: r.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(r.ok ? .green : .orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 38)
                }
            }
            card {
                step(2, "Add credit", detail: "$10 covers about 300 photos at Low quality.",
                     button: "Add Credit", url: OpenAILinks.billing)
            }

            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars").foregroundStyle(Color.accentColor)
                Text("No key yet? **Quick Enhance** works free on this Mac: brightens, balances color and sharpens.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)

            // Closing the window is its own thing, centered at the bottom,
            // away from the key controls.
            Group {
                if store.apiKey.isEmpty {
                    Button { dismiss() } label: {
                        Text("Skip for Now").frame(minWidth: 160)
                    }
                    .controlSize(.large)
                } else {
                    Button { dismiss() } label: {
                        Text("Done").frame(minWidth: 160)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .keyboardShortcut(.cancelAction)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 600)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.1)))
    }

    private func step(_ n: Int, _ title: String, detail: String, button: String, url: URL) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text("\(n)")
                .font(.headline).foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button(button) { NSWorkspace.shared.open(url) }
                .frame(minWidth: 130)
        }
    }

    private func checkAndSave() async {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        checking = true
        defer { checking = false }
        do {
            try await OpenAIImageClient(apiKey: k).testKey()
            store.apiKey = k
            result = (true, "Connected.")
        } catch {
            result = (false, error.localizedDescription)
        }
    }
}
#endif

#if os(macOS)
/// A real before/after from the app: what Show Ready does, at a glance.
/// Shown on the welcome screens; hidden when run from source without it.
struct WelcomeImage: View {
    var height: CGFloat? = nil
    private static let image: NSImage? = Bundle.main
        .url(forResource: "welcome-before-after", withExtension: "jpg")
        .flatMap(NSImage.init(contentsOf:))

    var body: some View {
        if let img = Self.image {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                // Anchored to the top so the Edited/Original labels stay in
                // view; any cropping takes street off the bottom.
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .top)
                .clipped()
                .accessibilityLabel("A house photo before and after editing")
        }
    }
}
#endif
