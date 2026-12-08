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
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                LogoView(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect to OpenAI").font(.title2.weight(.semibold))
                    Text("The AI edits run on your own OpenAI account. This takes about 10 minutes, once.")
                        .foregroundStyle(.secondary)
                }
            }

            step(1, "Create a free OpenAI account",
                 "Sign up with your email or Google account. If you already have one, just sign in.",
                 button: "Open OpenAI", url: OpenAILinks.signUp)
            step(2, "Add credit",
                 "Click \u{201C}Add to credit balance\u{201D} and add $20. That covers about 130 photos at the standard setting. Turn on Auto recharge there too, so you never run out in the middle of a listing.",
                 button: "Open Billing", url: OpenAILinks.billing)
            step(3, "Verify your organization",
                 "OpenAI asks for this before it will edit images. Click \u{201C}Verify Organization\u{201D} and follow the steps (a photo ID). It can take a few minutes to go through.",
                 button: "Open Verification", url: OpenAILinks.verify)
            step(4, "Create a key and paste it here",
                 "Click \u{201C}Create new secret key\u{201D}, name it Show Ready, click Create, then Copy. Come back here and click Paste.",
                 button: "Open API Keys", url: OpenAILinks.apiKeys)

            HStack {
                SecureField("Your key starts with sk-", text: $key)
                    .textFieldStyle(.roundedBorder)
                Button("Paste") {
                    key = (NSPasteboard.general.string(forType: .string) ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
                Button("Check & Save") { Task { await checkAndSave() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || checking)
                if checking { ProgressView().controlSize(.small) }
            }
            if let r = result {
                Label(r.text, systemImage: r.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(r.ok ? .green : .orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("Your key stays in this Mac's Keychain and is only sent to OpenAI.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(store.apiKey.isEmpty ? "Later" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 620)
    }

    private func step(_ n: Int, _ title: String, _ detail: String, button: String, url: URL) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.headline).foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
            result = (true, "Connected. If you haven't added credit yet, do step 2 before editing.")
        } catch {
            result = (false, error.localizedDescription)
        }
    }
}
#endif
