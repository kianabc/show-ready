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
            HStack(spacing: 12) {
                LogoView(size: 44)
                Text("Connect to OpenAI").font(.title2.weight(.semibold))
            }
            Text("Show Ready is free. AI edits use credit on your own OpenAI account: you pay only for what you use, about 15¢ a photo. No subscription.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                step(1, "Get an API key", button: "Open OpenAI", url: OpenAILinks.apiKeys)
                HStack {
                    SecureField("Paste your key (starts with sk-)", text: $key)
                        .textFieldStyle(.roundedBorder)
                    Button("Paste") {
                        key = (NSPasteboard.general.string(forType: .string) ?? "")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    Button("Save") { Task { await checkAndSave() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || checking)
                    if checking { ProgressView().controlSize(.small) }
                }
                .padding(.leading, 38)
                if let r = result {
                    Label(r.text, systemImage: r.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(r.ok ? .green : .orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 38)
                }
            }

            step(2, "Add credit", button: "Add Credit", url: OpenAILinks.billing)

            HStack {
                Spacer()
                Button(store.apiKey.isEmpty ? "Later" : "Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func step(_ n: Int, _ title: String, button: String, url: URL) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text("\(n)")
                .font(.headline).foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.accentColor))
            Text(title).font(.headline)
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
