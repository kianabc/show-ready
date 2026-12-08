#if os(macOS)
import SwiftUI
import ShowreadyCore

struct SettingsView: View {
    var body: some View {
        TabView {
            APIKeySettings().tabItem { Label("API Key", systemImage: "key") }
            OutputSettings().tabItem { Label("Quality & Output", systemImage: "slider.horizontal.3") }
            SpendSettings().tabItem { Label("Spending", systemImage: "chart.bar") }
            UpdateSettings().tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
        }
        .frame(width: 720, height: 480)
    }
}

struct UpdateSettings: View {
    @EnvironmentObject var updates: UpdateController
    @State private var automatic = UpdatePreference.automatic
    @State private var frequency = UpdatePreference.frequency

    var body: some View {
        Form {
            Section {
                LabeledContent("Installed version", value: updates.currentVersion)
                Toggle("Check for updates automatically", isOn: $automatic)
                    .onChange(of: automatic) { _, v in UpdatePreference.automatic = v }
                Picker("Check", selection: $frequency) {
                    ForEach(UpdateFrequency.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .onChange(of: frequency) { _, v in UpdatePreference.frequency = v }
                .disabled(!automatic)
            }
            Section {
                HStack {
                    Button("Check Now") { updates.checkNow() }.disabled(updates.checking)
                    if updates.checking { ProgressView().controlSize(.small) }
                    Text(updates.status).foregroundStyle(.secondary)
                    Spacer()
                    if let update = updates.availableUpdate {
                        Button("Install \(update.version.description)…") { updates.offer(update) }
                            .buttonStyle(.borderedProminent)
                            .disabled(updates.isInstalling)
                    }
                }
            } footer: {
                Text("Updates come from GitHub releases. Before installing, the download is verified: the signature must be this developer's and Apple must have notarised the exact build.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct APIKeySettings: View {
    @EnvironmentObject var store: AppStore
    @State private var draft = ""
    @State private var checking = false
    @State private var problem: String?
    @State private var confirmRemove = false
    @State private var showSteps = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OpenAI API key").font(.headline)
                    HStack {
                        SecureField("", text: $draft, prompt: Text("Paste your key (starts with sk-)"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                        if checking { ProgressView().controlSize(.small) }
                    }
                    statusLine
                }
                .padding(.vertical, 4)
                // Saves itself a second after the last change, once OpenAI accepts it.
                .task(id: draft) {
                    let k = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    problem = nil
                    guard !k.isEmpty, k != store.apiKey else { return }
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    await checkAndSave(k)
                }

                HStack {
                    Button("Get API Key") { NSWorkspace.shared.open(OpenAILinks.apiKeys) }
                    Button("Add Credit") { NSWorkspace.shared.open(OpenAILinks.billing) }
                    Spacer()
                    Button("Clear Key", role: .destructive) { confirmRemove = true }
                        .disabled(store.apiKey.isEmpty)
                }

                DisclosureGroup("Step-by-step instructions", isExpanded: $showSteps) {
                    VStack(alignment: .leading, spacing: 10) {
                        instruction(1, "Click **Get API Key** above. Sign in to OpenAI, or click **Sign up** to make a free account.")
                        instruction(2, "Click **Create new secret key**. Name it \"Show Ready\" and click **Create secret key**.")
                        instruction(3, "Click **Copy**, then paste the key into the box above. It saves by itself.")
                        instruction(4, "Click **Add Credit** above, then **Add to credit balance**. $10 covers about 300 photos at Low quality. Turning on **Auto recharge** there keeps edits from stopping.")
                        instruction(5, "If an edit says your organization must be verified, open OpenAI **Settings → Organization → General** and click **Verify Organization**.")
                    }
                    .padding(.top, 6)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { draft = store.apiKey }
        .onChange(of: store.apiKey) { _, k in if k != draft { draft = k } }
        .confirmationDialog("Clear the OpenAI key from this Mac?", isPresented: $confirmRemove) {
            Button("Clear Key", role: .destructive) {
                store.apiKey = ""
                draft = ""
            }
        } message: {
            Text("AI edits stop until a key is added again. Your OpenAI account and its credit are not affected.")
        }
    }

    @ViewBuilder private var statusLine: some View {
        if checking {
            Text("Checking the key with OpenAI…").font(.callout).foregroundStyle(.secondary)
        } else if let problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        } else if store.apiKey.isEmpty {
            Label("Not connected. AI edits need a key; Quick Enhance works without one.", systemImage: "key")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            Label("Connected (key ending \(String(store.apiKey.suffix(4))))", systemImage: "checkmark.circle.fill")
                .font(.callout).foregroundStyle(.green)
        }
    }

    private func instruction(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n).").monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func checkAndSave(_ k: String) async {
        checking = true
        defer { checking = false }
        do {
            try await OpenAIImageClient(apiKey: k).testKey()
            store.apiKey = k
        } catch {
            problem = error.localizedDescription
        }
    }
}

struct OutputSettings: View {
    @EnvironmentObject var store: AppStore

    static func blurb(_ q: ImageQuality) -> String {
        switch q {
        case .low: return "great for most listings"
        case .medium: return "finer detail"
        default: return "best detail, slower"
        }
    }

    /// "about 3¢" under a dollar, "about $1.20" above.
    static func priceText(_ d: Double) -> String {
        d < 1 ? "about \(max(1, Int((d * 100).rounded())))¢" : "about \(d.dollarString)"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    ForEach(store.qualityChoices) { q in
                        QualityCard(title: q.label, blurb: Self.blurb(q),
                                    price: Self.priceText(store.typicalCost(q)),
                                    selected: store.settings.quality == q) {
                            store.settings.quality = q
                        }
                    }
                }
                .padding(.vertical, 4)
                Stepper("Versions per photo: \(store.settings.variations)", value: $store.settings.variations, in: 1...4)
            } header: {
                Text("AI quality")
            } footer: {
                Text("Show Ready picks the best available OpenAI model for you and switches automatically if one is retired.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Text("Saved photos are 2048 px JPEGs, the size MLSs accept, with location and camera details removed. An edit-log.csv lists every edit for MLS disclosure.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct SpendSettings: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading) {
            HStack(spacing: 24) {
                stat("This month", store.ledger.total(inMonthOf: Date()))
                stat("All time", store.ledger.total)
                stat("Average per photo", store.ledger.averagePerPhoto)
            }
            Table(Array(store.ledger.entries.reversed())) {
                TableColumn("Date") { (e: SpendEntry) in Text(e.date, style: .date) }
                TableColumn("Photo", value: \.photoName)
                TableColumn("Model", value: \.model)
                TableColumn("Estimated") { (e: SpendEntry) in Text(e.estimated.dollarString) }
                TableColumn("Actual") { (e: SpendEntry) in Text(e.actual?.dollarString ?? "n/a") }
            }
            HStack {
                Text("Actual cost comes from the token usage OpenAI returns with each edit.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear history") { store.ledger = SpendLedger() }
            }
        }
        .padding()
    }

    private func stat(_ title: String, _ v: Double) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(v.dollarString).font(.title2.monospacedDigit())
        }
    }
}
#endif

#if os(macOS)
/// One clickable quality option: name, what it's for, and the price per photo.
private struct QualityCard: View {
    var title: String
    var blurb: String
    var price: String
    var selected: Bool
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(title).font(.headline)
                Text(blurb).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineLimit(2)
                Text(price).font(.callout.weight(.semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                Text("a photo").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(hovering ? 0.08 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
#endif
