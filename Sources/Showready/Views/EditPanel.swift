#if os(macOS)
import SwiftUI
import ShowreadyCore

/// Right-hand panel: what to change, which model, what it will cost.
struct EditPanel: View {
    @EnvironmentObject var store: AppStore
    @State private var defaultsSaved = false

    private var primaryID: PhotoItem.ID? { store.selectedIDs.first }

    var body: some View {
        if let id = primaryID, let current = store.photos.first(where: { $0.id == id }) {
            let binding = Binding<EditOptions>(
                get: { store.photos.first { $0.id == id }?.options ?? current.options },
                set: { new in if let i = store.index(id) { store.photos[i].options = new } })
            Form {
                header(current)
                OptionsForm(o: binding)
                costSection(current)
            }
            .formStyle(.grouped)
            .safeAreaInset(edge: .bottom) { actions(current) }
        } else {
            Text("Select a photo to choose edits.")
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ p: PhotoItem) -> some View {
        Section {
            Picker("Photo type", selection: Binding(
                get: { p.options.kind },
                set: { k in
                    if let i = store.index(p.id) {
                        var o = store.defaultOptions(for: k)
                        o.customInstructions = store.photos[i].options.customInstructions
                        store.photos[i].options = o
                    }
                })) {
                ForEach(PhotoKind.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            if store.selection.count > 1 {
                Button("Copy these edits to all \(store.selection.count) selected \(p.options.kind.label.lowercased())s") {
                    store.applyOptionsToSelection(from: p.id)
                }
            }
            Button("Apply these edits to every \(p.options.kind.label.lowercased()) photo") {
                store.applyOptionsToAll(from: p.id)
            }
            Button(defaultsSaved ? "Saved ✓" : "Save as my default for \(p.options.kind.label.lowercased())s") {
                store.saveDefaultOptions(from: p.id)
                defaultsSaved = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { defaultsSaved = false }
            }
            .help("New \(p.options.kind.label.lowercased()) photos you import will start with these settings, in this and future sessions.")
        }
    }

    private func costSection(_ p: PhotoItem) -> some View {
        let e = store.estimate(for: p)
        let selected = store.selectedIDs
        return Section("Cost") {
            LabeledContent("Model", value: "\(store.model.displayName), \(store.effectiveQuality.label)")
            Text("Model and quality apply to every photo — change them in Settings.")
                .font(.caption).foregroundStyle(.secondary)
            LabeledContent("This photo", value: "≈ \(e.dollars.dollarString)")
            if selected.count > 1 {
                LabeledContent("\(selected.count) selected", value: "≈ \(store.estimate(ids: selected).dollarString)")
            }
            LabeledContent("Output", value: store.outputSize(for: p).description)
            Text("Estimate is \(e.basisLabel).").font(.caption).foregroundStyle(.secondary)
            if let c = p.lastCost {
                LabeledContent("Last run (actual)", value: c.dollarString)
            }
            Button("Add credit to OpenAI…") { NSWorkspace.shared.open(OpenAILinks.billing) }
                .buttonStyle(.link)
        }
    }

    private func actions(_ p: PhotoItem) -> some View {
        let ids = store.selectedIDs
        let est = store.estimate(ids: ids)
        return VStack(spacing: 8) {
            if p.options.isMaterialAlteration {
                Label("Adds or changes things buyers will see. Many MLSs require a \"virtually enhanced\" disclosure.",
                      systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            // Without a key, the free Quick Enhance is the main button and the
            // AI button leads to setup.
            let hasKey = !store.apiKey.isEmpty
            Button {
                store.requestRun(ids)
            } label: {
                Label(hasKey ? (ids.count > 1 ? "Edit \(ids.count) photos with AI  ≈\(est.dollarString)"
                                             : "Edit with AI  ≈\(est.dollarString)")
                             : "Edit with AI (connect OpenAI)",
                      systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .modifier(Prominent(on: hasKey))
            .controlSize(.large)
            .disabled(store.isRunning || ids.isEmpty)
            Button { store.quickEnhance(ids) } label: {
                Label(ids.count > 1 ? "Quick Enhance \(ids.count) photos (free)" : "Quick Enhance (free)",
                      systemImage: "wand.and.stars")
                    .frame(maxWidth: .infinity)
            }
            .modifier(Prominent(on: !hasKey))
            .controlSize(.large)
            .disabled(ids.isEmpty)
            Text("Quick Enhance brightens, balances color and sharpens, right on this Mac. No API key, no cost.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(.bar)
    }
}

/// The filled accent style for the one button that should draw the eye.
private struct Prominent: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View {
        if on { content.buttonStyle(.borderedProminent) } else { content.buttonStyle(.bordered) }
    }
}

/// A title on top and a full-width, left-aligned box to type in. A plain
/// TextField in a grouped Form puts its label beside it and right-aligns
/// the text, which read badly for sentences.
struct LabeledBox: View {
    var title: String?
    var placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title { Text(title) }
            TextField("", text: $text, prompt: Text(placeholder), axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
                .lineLimit(3...6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct OptionsForm: View {
    @Binding var o: EditOptions

    /// The agent's own words, for anything the switches don't cover.
    private var instructionsSection: some View {
        Section("Tell the AI (optional)") {
            LabeledBox(title: nil,
                       placeholder: o.kind == .interior
                           ? "e.g. make the carpet look lighter, warm up the wood floors"
                           : "e.g. make the siding look brighter, remove the ladder by the garage",
                       text: $o.customInstructions)
            Text("Changes how things look, never the house itself.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Staging style, plus a free-text request that appears once staging is on.
    @ViewBuilder private var stagingControls: some View {
        let interior = o.kind == .interior
        Picker("Virtual staging", selection: Binding(
            get: { o.stagingStyle },
            set: { o.staging = $0 })) {
            ForEach(StagingStyle.allCases) { Text($0.label).tag($0) }
        }
        .help(interior
              ? "Furnishes an empty or sparse room with realistic furniture. The room itself is not changed. Staged photos need a \"virtually staged\" MLS disclosure."
              : "Adds outdoor furniture to an existing patio, deck or yard. Nothing is built and the house is not changed. Staged photos need a \"virtually staged\" MLS disclosure.")
        if o.stagingStyle != .none {
            LabeledBox(title: interior ? "What to stage (optional)" : "What to add (optional)",
                       placeholder: interior ? "e.g. a workout room with a treadmill and an exercise bike"
                                             : "e.g. a BBQ and an outdoor table and chairs",
                       text: $o.stagingRequest)
        }
    }

    var body: some View {
        instructionsSection
        Section("Always") {
            Toggle("Color, exposure and white balance", isOn: $o.colorAndExposure)
            Toggle("Fix lens distortion (fisheye, barrel)", isOn: $o.lensCorrection)
            Toggle("Straighten vertical lines", isOn: $o.straightenVerticals)
                .help("Standard in professional real estate photos. Changes perspective slightly, so it is off by default.")
            Toggle("Soften harsh shadows", isOn: $o.removeHarshShadows)
            Toggle("Remove watermarks and overlay text", isOn: $o.removeOverlays)
                .help("Watermarks, site logos, address captions and stamps printed on the photo. Signs and house numbers in the scene itself are kept.")
            Toggle("Remove stray small objects", isOn: $o.removeStrayObjects)
                .help("A loose cable, or a lone small table or stool sitting in a corner. Nothing attached to the house is touched, and power lines stay.")
        }
        if o.kind == .interior {
            Section("Interior") {
                Picker("Declutter", selection: $o.declutter) {
                    ForEach(DeclutterLevel.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Remove personal photos and items", isOn: $o.removePersonalPhotos)
                Toggle("Remove window glare", isOn: $o.removeWindowGlare)
                Toggle("Window pull (show the view outside)", isOn: $o.windowPull)
                Toggle("Remove photographer from mirrors", isOn: $o.removeReflections)
                Toggle("Turn lights on", isOn: $o.lightsOn)
                Toggle("Fire in fireplace", isOn: $o.fireInFireplace)
                Picker("TV screen", selection: $o.tvScreen) {
                    ForEach(TVScreen.allCases) { Text($0.label).tag($0) }
                }
                stagingControls
            }
        } else {
            Section("Exterior") {
                Picker("Sky", selection: $o.sky) {
                    ForEach(SkyStyle.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Twilight (evening, lights on)", isOn: $o.twilight)
                Toggle("Greener lawn", isOn: $o.greenLawn)
                Toggle("Remove cars, bins, hoses, debris", isOn: $o.removeCarsAndBins)
                Toggle("Remove yard signs", isOn: $o.removeSigns)
                stagingControls
            }
        }
    }
}
#endif
