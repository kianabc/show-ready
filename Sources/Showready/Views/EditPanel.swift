#if os(macOS)
import SwiftUI
import ShowreadyCore

/// Right-hand panel: what to change, which model, what it will cost.
struct EditPanel: View {
    @EnvironmentObject var store: AppStore
    @State private var defaultsSaved = false
    @State private var revision = ""

    private var primaryID: PhotoItem.ID? { store.singleFocus ?? store.selectedIDs.first }

    var body: some View {
        if let id = primaryID, let current = store.photos.first(where: { $0.id == id }) {
            let binding = Binding<EditOptions>(
                get: { store.photos.first { $0.id == id }?.options ?? current.options },
                set: { new in store.setOptions(id, new) })
            Form {
                if current.viewedVersion != nil { reviseSection(current) }
                header(current)
                if let group = current.roomGroup { roomSection(current, group: group) }
                if current.changeOnlyMarked && !current.maskStrokes.isEmpty {
                    Section {
                        Label("Only the area you marked will change, following Tell the AI. The rest of the photo stays exactly as it is, and the switches below are skipped.",
                              systemImage: "paintbrush.pointed")
                            .font(.callout).foregroundStyle(.blue)
                    }
                }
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
                        store.setOptions(p.id, o)
                    }
                })) {
                ForEach(PhotoKind.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }

    /// Change the version on screen: starts from that edit, not the original,
    /// and does only what is typed here.
    private func reviseSection(_ p: PhotoItem) -> some View {
        let n = p.viewing + 1
        let working = p.status == .working
        return Section {
            LabeledBox(title: nil, placeholder: "e.g. add a sofa facing the TV", text: $revision)
            Button {
                store.revise(p.id, version: p.viewing, request: revision)
                revision = ""
            } label: {
                HStack {
                    if working { ProgressView().controlSize(.small) }
                    Text(working ? "Changing…" : "Change Version \(n)  ·  ≈ \(store.estimate(for: p).dollars.dollarString)")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isRunning)
        } header: {
            Text("Change version \(n)")
        } footer: {
            Text("Starts from version \(n) as it is now and makes only this change. The result is added as a new version.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Apply to all / Save as default, shown above the edit buttons only once
    /// something differs from the saved default, or when there are other
    /// selected photos to copy to.
    @ViewBuilder private func presetLinks(_ p: PhotoItem) -> some View {
        let kind = p.options.kind.label.lowercased()
        let changed = store.editsDifferFromDefault(p)
        let othersDiffer = store.othersOfKindDiffer(p)
        let multi = store.selection.count > 1 && store.singleFocus == nil
        let groups = Set(store.photos.filter { store.selection.contains($0.id) }.map(\.roomGroup))
        let allOneRoom = groups.count == 1 && groups.first! != nil
        if changed || othersDiffer || multi || defaultsSaved {
            VStack(spacing: 6) {
                if defaultsSaved {
                    Label("Saved as your default", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .frame(maxWidth: .infinity, minHeight: 28)
                } else {
                    if multi && !allOneRoom {
                        wideButton("Stage as same room (\(store.selection.count) photos)", icon: "rectangle.on.rectangle") {
                            store.groupAsSameRoom(store.selectedIDs)
                        }
                        .help("These photos show one room from different angles. Stage the first, then the others copy its furniture and where it sits.")
                    }
                    if multi {
                        wideButton("Copy to \(store.selection.count) selected", icon: "square.on.square") {
                            store.applyOptionsToSelection(from: p.id)
                        }
                        .help("Gives the other selected \(kind) photos these same edits.")
                    }
                    if othersDiffer {
                        wideButton("Apply to all \(kind)s", icon: "square.stack.3d.up") {
                            store.applyOptionsToAll(from: p.id)
                        }
                        .help("Gives every \(kind) photo in this project these same edits.")
                    }
                    if changed {
                        wideButton("Save as default", icon: "bookmark") {
                            store.saveDefaultOptions(from: p.id)
                            defaultsSaved = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { defaultsSaved = false }
                        }
                        .help("New \(kind) photos you import will start with these settings.")
                    }
                }
            }
        }
    }

    /// Shown on photos that are angles of one room: they share one set of
    /// edits and are enhanced together.
    @ViewBuilder private func roomSection(_ p: PhotoItem, group: String) -> some View {
        let members = store.roomMembers(group)
        let leadName = members.first?.displayTitle ?? "the first photo"
        let staging = p.options.stagingStyle != .none
        let ready = store.stagedLeadVersion(group) != nil
        let planning = store.planningRooms.contains(group)
        Section {
            Label("\(members.count) photos of one room. The edits below apply to all of them.",
                  systemImage: "rectangle.on.rectangle")
                .font(.callout.weight(.medium))
            if staging {
                Text("Enhance with AI stages \(leadName) first, then gives the other angles the same furniture in the same places.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if planning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Reading the furniture in \(leadName)…").font(.callout).foregroundStyle(.secondary)
                }
            } else if staging && ready {
                Button("Match the other angles to \(leadName) again") { store.matchStaging(group) }
                    .disabled(store.isRunning)
                    .help("Uses the version of \(leadName) you have selected now.")
            }
            HStack {
                Button("Separate Photos") { store.separateRoom(group) }
                    .help("Unlink these photos. Each keeps its edits and can be changed on its own.")
                Spacer()
                Button("Remove This Photo") { store.leaveRoomGroup(p.id) }
                    .buttonStyle(.link).font(.callout)
                    .help("Takes only this photo out of the room.")
            }
        } header: {
            Text("Same room")
        }
    }

    private func wideButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    private func costSection(_ p: PhotoItem) -> some View {
        let e = store.estimate(for: p)
        let selected = store.selectedIDs
        return Section("Cost") {
            if let group = p.roomGroup, store.singleFocus != nil {
                let room = store.roomScope(p.id)
                LabeledContent("This room (\(room.count) photos)", value: "≈ \(store.estimate(ids: room).dollarString)")
                    .help("Plus about 1¢ to read the furniture in \(store.roomLead(group)?.displayTitle ?? "the first photo") when staging.")
            } else {
                LabeledContent("This photo", value: "≈ \(e.dollars.dollarString)")
            }
            if selected.count > 1 && store.singleFocus == nil {
                LabeledContent("\(selected.count) selected", value: "≈ \(store.estimate(ids: selected).dollarString)")
            }
            // Model, quality, output size and how the estimate is made live in
            // Settings; only the actual charge after an AI edit is shown here.
            if let c = p.lastCost, c > 0 {
                LabeledContent("Last AI edit (actual)", value: c.dollarString)
            }
        }
    }

    private func actions(_ p: PhotoItem) -> some View {
        // A photo in a room acts for the whole room.
        let group = store.singleFocus != nil ? p.roomGroup : nil
        let ids = group != nil ? store.roomScope(p.id) : store.selectedIDs
        let est = store.estimate(ids: ids)
        let planning = group.map { store.planningRooms.contains($0) } ?? false
        return VStack(spacing: 8) {
            presetLinks(p)
            // Two square tiles: free Quick Enhance on the left, the AI edit
            // on the right in blue.
            let hasKey = !store.apiKey.isEmpty
            HStack(spacing: 10) {
                ActionTile(icon: "wand.and.stars",
                           title: group != nil ? "Quick Enhance Room" : ids.count > 1 ? "Quick Enhance \(ids.count)" : "Quick Enhance",
                           subtitle: "Free, no API key",
                           highlighted: false) { store.quickEnhance(ids) }
                    .disabled(ids.isEmpty)
                    .help("Brightens, balances color and sharpens, right on this Mac. No API key, no cost.")
                ActionTile(icon: "sparkles",
                           title: group != nil ? "Enhance Room with AI" : ids.count > 1 ? "Enhance \(ids.count) with AI" : "Enhance with AI",
                           subtitle: hasKey ? "≈ \(est.dollarString)" : "Connect OpenAI",
                           highlighted: true) {
                    if let group { store.enhanceRoom(group) } else { store.requestRun(ids) }
                }
                    .disabled(store.isRunning || ids.isEmpty || planning)
            }
        }
        .padding(12)
        .background(.bar)
    }
}

/// A big square-ish button: icon, title, and a short line under it.
private struct ActionTile: View {
    var icon: String
    var title: String
    var subtitle: String
    var highlighted: Bool
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 26, weight: .medium))
                Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle).font(.caption)
                    .foregroundStyle(highlighted ? Color.white.opacity(0.85) : .secondary)
                    .lineLimit(1)
            }
            .foregroundStyle(highlighted ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 12)
                .fill(highlighted ? Color.blue : Color.primary.opacity(hovering ? 0.12 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(highlighted ? 0 : 0.12)))
            .brightness(highlighted && hovering ? 0.06 : 0)
            .opacity(enabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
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
            // Plain style with a drawn border: the rounded-border style on
            // macOS scrolls inside one line instead of growing as you type.
            TextField("", text: $text, prompt: Text(placeholder), axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.leading)
                .lineLimit(1...12)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 7).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.18)))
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
                           ? "e.g. make the carpet light gray"
                           : "e.g. make the siding look brighter, remove the ladder by the garage",
                       text: $o.customInstructions)
            Text("Used by Enhance with AI, which starts again from the original photo. Never changes the house itself.")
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
