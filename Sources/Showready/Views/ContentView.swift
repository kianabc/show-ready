#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers
import ShowreadyCore

struct ContentView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        Group {
            if store.showingProjects {
                ProjectsHomeView()
            } else {
                projectView
            }
        }
        .task {
            if DemoRunner.isEnabled {
                await DemoRunner.run(store)
            } else {
                store.importFromEnvironment()
                // First launch with no key: offer the guided setup once.
                if store.apiKey.isEmpty && !UserDefaults.standard.bool(forKey: "openAISetupOffered") {
                    UserDefaults.standard.set(true, forKey: "openAISetupOffered")
                    store.showSetup = true
                }
            }
        }
        .alert("Showready", isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })) {
            Button("OK") { store.alert = nil }
        } message: { Text(store.alert ?? "") }
        .alert("Out of OpenAI credit", isPresented: $store.creditNeeded) {
            Button("Add Credit") { NSWorkspace.shared.open(OpenAILinks.billing) }
            Button("Later", role: .cancel) {}
        } message: {
            Text("Your OpenAI account ran out of money, so some photos weren't edited. Add credit on OpenAI's billing page, then click Edit again. Tip: turn on Auto recharge there so this doesn't happen mid-listing.")
        }
        .sheet(isPresented: $store.showSetup) {
            OpenAISetupView().environmentObject(store)
        }
        .sheet(isPresented: $store.showEmailSignup, onDismiss: { store.finishEmailSignup() }) {
            EmailSignupView().environmentObject(store)
        }
    }

    private var projectView: some View {
        NavigationSplitView {
            LibraryView()
                .photoDropTarget(store)
                .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 420)
        } detail: {
            Group {
                if let id = store.singleFocus,
                   let current = store.photos.first(where: { $0.id == id }) {
                    CompareView(photo: Binding(
                        get: { store.photos.first { $0.id == id } ?? current },
                        set: { new in if let i = store.index(id) { store.photos[i] = new } }))
                        .id(id)
                } else if store.visiblePhotos.isEmpty {
                    EmptyStateView()
                } else if store.selection.isEmpty {
                    VStack(spacing: 14) {
                        LogoView(size: 180)
                        Text("Rocco Show Ready").font(.title.weight(.semibold))
                        Text("Select a photo to start editing")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text("\(store.selection.count) photos selected")
                        .font(.title3).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            // Each split-view column is its own AppKit view and takes drags
            // itself, so every column gets the drop handler, not the container.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .photoDropTarget(store)
            .inspector(isPresented: .constant(true)) {
                EditPanel()
                    .photoDropTarget(store)
                    .inspectorColumnWidth(min: 300, ideal: 340, max: 420)
            }
        }
        .toolbar { toolbar }
        .confirmationDialog("Run this batch?",
                            isPresented: Binding(get: { store.pendingBatch != nil }, set: { if !$0 { store.pendingBatch = nil } })) {
            if let b = store.pendingBatch {
                Button("Edit \(b.ids.count) photos for about \(b.estimate.dollarString)") { store.run(b.ids) }
            }
            Button("Cancel", role: .cancel) { store.pendingBatch = nil }
        } message: {
            Text("This estimate is above your confirmation limit in Settings.")
        }
    }

    @ToolbarContentBuilder var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { ImportPanel.run(store) } label: {
                Label("Add Photos", systemImage: "plus").labelStyle(.titleAndIcon)
            }
            .help("Add photos or a folder to this project (or drag them in)")
            if store.isRunning {
                ProgressView().controlSize(.small)
                Button { store.cancel() } label: { Label("Stop", systemImage: "stop.fill").labelStyle(.titleAndIcon) }
            }
        }
    }
}

struct EmptyStateView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        VStack(spacing: 14) {
            LogoView(size: 180)
            Text("Rocco Show Ready").font(.title.weight(.semibold))
            Text("Drop listing photos or a folder here").font(.title2)
            Text("JPEG, HEIC, PNG, TIFF and camera RAW. Originals are never changed.")
                .foregroundStyle(.secondary)
            Button("Import Photos…") { ImportPanel.run(store) }.controlSize(.large)
            if store.apiKey.isEmpty {
                Button("Connect to OpenAI to use AI edits") { store.showSetup = true }
                    .buttonStyle(.link).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The app's mark, drawn by the same code that renders the app icon.
struct LogoView: View {
    var size: CGFloat
    var body: some View {
        Image(nsImage: LogoArt.image(points: size))
            .frame(width: size, height: size)
            .accessibilityLabel("Rocco Show Ready")
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        List(selection: $store.selection) {
            let sections = store.listingSections
            ForEach(sections, id: \.name) { section in
                if section.name.isEmpty {
                    rows(section.items)
                } else {
                    Section(section.name) { rows(section.items) }
                }
            }
        }
        .safeAreaInset(edge: .top) { listingBar }
        .safeAreaInset(edge: .bottom) {
            // Counts and cost follow the listing filter, so they describe what
            // the list is actually showing.
            let visible = store.listingSections.flatMap(\.items)
            if !visible.isEmpty {
                let total = store.estimate(ids: visible.map(\.id))
                let approved = visible.filter { $0.selectedIndex != nil }.count
                VStack(spacing: 8) {
                    HStack {
                        Text("\(visible.count) photos\(approved > 0 ? ", \(approved) ready to save" : "")")
                        Spacer()
                        Text("All: ≈\(total.dollarString)")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    // Save lives here, under the photos it saves, and only once
                    // there is something picked to save.
                    let n = store.saveIDs.count
                    let some = store.savesHighlighted
                    if store.approvedIDs.count > 0 {
                        HStack {
                            Text(some ? "Saving only the highlighted photo\(store.selection.count == 1 ? "" : "s")." : "Saving every ready photo.")
                                .font(.callout).foregroundStyle(.secondary)
                            Spacer()
                            Button("Select All") { store.selectAll() }
                                .controlSize(.small)
                                .disabled(store.allSelected)
                                .help("Highlights every photo in this list, so Save covers them all.")
                        }
                        Toggle(isOn: Binding(get: { store.numberedNames }, set: { store.numberedNames = $0 })) {
                            Text("Name files in order (01 - Kitchen…)").font(.callout)
                        }
                        .toggleStyle(.checkbox)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help("On: files are numbered in list order and named by their title. Off: files keep their original names.")
                        Toggle(isOn: $store.settings.addDisclosureToFilename) {
                            Text("Add \"-virtually-enhanced\" to AI-edited files").font(.callout)
                        }
                        .toggleStyle(.checkbox)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help("Marks photos the AI changed, for MLS disclosure.")
                        Button { store.saveApproved() } label: {
                            Label(some ? "Save \(n) Highlighted Photo\(n == 1 ? "" : "s")" : "Save All \(n) Ready Photo\(n == 1 ? "" : "s")", systemImage: "square.and.arrow.down")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .controlSize(.large)
                        .disabled(n == 0)
                        .help(some ? "Saves the highlighted photos that have a version picked. Click Select All to save the whole list." : "Saves every photo in this list that has a version picked.")
                    }
                }
                .padding(10).background(.bar)
            }
        }
    }

    private var listingBar: some View {
        HStack(spacing: 6) {
            Button { store.showingProjects = true } label: {
                Label("Projects", systemImage: "chevron.left")
            }
            .buttonStyle(.borderless)
            .help("Back to all projects")
            Divider().frame(height: 14)
            Text(store.currentListing.map { $0.isEmpty ? "Unsorted" : $0 } ?? "All photos")
                .font(.headline).lineLimit(1)
            Spacer()
            Menu {
                Picker("Sort", selection: Binding(get: { store.sortMode }, set: { store.sortMode = $0 })) {
                    ForEach(PhotoSort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.inline)
            } label: { Image(systemName: "arrow.up.arrow.down") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Sort photos: your own order (drag them), by name, or by when you last clicked Edit")
            if let current = store.currentListing, !current.isEmpty {
                Menu {
                    Button("Delete Project…", role: .destructive) {
                        DispatchQueue.main.async { store.requestDeleteListing(current) }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
        .padding(8).background(.bar)
    }

    private func rows(_ items: [PhotoItem]) -> some View {
        ForEach(items) { p in
            HStack(spacing: 10) {
                // Angles of one room share a bar down the left, so they read as one.
                if p.roomGroup != nil {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.accentColor)
                        .frame(width: 3).padding(.vertical, -4)
                        .padding(.trailing, -4)
                }
                RowThumbnail(original: p.thumbnail,
                             edited: p.selectedIndex != nil ? p.chosenVersion?.url : nil,
                             versions: p.results.count)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(p.displayTitle).lineLimit(1)
                        if p.roomGroup != nil {
                            Image(systemName: "rectangle.on.rectangle")
                                .font(.caption).foregroundStyle(.secondary)
                                .help("One of several angles of the same room")
                            // The room is selected as a whole; this marks the angle on screen.
                            if store.selection.count > 1 && store.singleFocus == p.id {
                                Image(systemName: "eye.fill").font(.caption)
                                    .help("The angle on screen. Click another angle to see it.")
                            }
                        }
                        if p.hasNewVersions {
                            Text("NEW").font(.caption2.bold()).foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Color.blue, in: Capsule())
                                .help("Has a version you haven't looked at yet")
                        }
                        if let sel = p.selectedIndex {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green).font(.caption)
                                .help("Version \(sel + 1) will be saved")
                        }
                    }
                    HStack(spacing: 6) {
                        Text(p.options.kind.label)
                        if case .failed = p.status {
                            Text("Failed").foregroundStyle(.red)
                        } else if !p.status.label.isEmpty {
                            Text(p.status.label).foregroundStyle(p.status == .done ? Color.green : Color.orange)
                        }
                        if let c = p.lastCost { Text(c.dollarString) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    if let t = p.lastEditRequested {
                        Text("Edited \(editTime(t))").font(.caption).foregroundStyle(.secondary)
                    }
                    if p.needsSelection {
                        Text("No version selected").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            // Edited but nothing picked: faded so it stands out as left out of saves.
            .opacity(p.needsSelection ? 0.45 : 1)
            .tag(p.id)
            .contextMenu {
                if !store.listings.isEmpty {
                    Menu("Move to project") {
                        ForEach(store.listings, id: \.self) { l in
                            Button(l) { store.moveToListing(targets(p), listing: l) }
                        }
                        if !p.listing.isEmpty {
                            Divider()
                            Button("Unsorted") { store.moveToListing(targets(p), listing: "") }
                        }
                    }
                }
                if let group = p.roomGroup {
                    Button("Separate Room Photos") { store.separateRoom(group) }
                } else if store.selection.count > 1 && store.selection.contains(p.id) {
                    Button("Group as Same Room") { store.groupAsSameRoom(store.selectedIDs) }
                }
                Button("Remove from library") { store.requestRemove(targets(p)) }
                Button("Show original in Finder") { NSWorkspace.shared.activateFileViewerSelecting([p.url]) }
            }
        }
        .onDelete { idx in store.remove(idx.map { items[$0].id }) }
        // Drag photos up and down to set the order they're saved in.
        .onMove { from, to in store.movePhotos(items, from: from, to: to) }
    }

    /// "4:12 PM" today, "Dec 6, 4:12 PM" otherwise.
    private func editTime(_ d: Date) -> String {
        Calendar.current.isDateInToday(d)
            ? d.formatted(date: .omitted, time: .shortened)
            : d.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    /// The whole selection when the clicked photo is part of it, else just that photo.
    private func targets(_ p: PhotoItem) -> [PhotoItem.ID] {
        store.selection.contains(p.id) ? Array(store.selection) : [p.id]
    }
}
/// The screen the app opens to: every project as a card. Clicking one goes
/// inside it; right-click deletes it.
/// Collects the file URLs from a drop, then hands them over in one go.
enum DroppedFiles {
    static func collect(_ providers: [NSItemProvider], then done: @escaping @MainActor ([URL]) -> Void) -> Bool {
        let fileProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !fileProviders.isEmpty else { return false }
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for p in fileProviders {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url, url.isFileURL { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let sorted = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
            MainActor.assumeIsolated { done(sorted) }
        }
        return true
    }
}

/// Accepts photos dropped into the open project, with a highlight while
/// files are dragged over it.
private struct PhotoDropTarget: ViewModifier {
    @ObservedObject var store: AppStore
    @State private var targeted = false
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                DroppedFiles.collect(providers) { store.importURLs($0) }
            }
            .overlay {
                if targeted {
                    DropHighlight(text: "Add to \(store.currentListing.map { $0.isEmpty ? "Unsorted" : $0 } ?? "this project")")
                }
            }
    }
}

extension View {
    func photoDropTarget(_ store: AppStore) -> some View { modifier(PhotoDropTarget(store: store)) }
}

/// The blue outline shown while files are dragged over a drop area.
struct DropHighlight: View {
    var text: String
    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.accentColor.opacity(0.08)))
            .overlay {
                Label(text, systemImage: "square.and.arrow.down")
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
            }
            .padding(8)
            .allowsHitTesting(false)
    }
}

struct ProjectsHomeView: View {
    @EnvironmentObject var store: AppStore
    @State private var dropTargeted = false
    @State private var cardDropTarget: String?
    @State private var showNewProject = false
    @State private var newName = ""
    @State private var hovered: String?

    private let columns = [GridItem(.adaptive(minimum: 230, maximum: 300), spacing: 28)]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                LogoView(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rocco Show Ready").font(.title2.weight(.semibold))
                    Text("Projects").foregroundStyle(.secondary)
                }
                Spacer()
                if store.apiKey.isEmpty {
                    Button { store.showSetup = true } label: {
                        Label("Connect to OpenAI", systemImage: "key")
                    }
                    .controlSize(.large)
                } else {
                    Button { NSWorkspace.shared.open(OpenAILinks.billing) } label: {
                        Label("Add Credit", systemImage: "creditcard")
                    }
                    .controlSize(.large)
                    .help("Opens your OpenAI billing page")
                }
                Button { showNewProject = true } label: {
                    Label("New Project", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding(.horizontal, 28).padding(.vertical, 18)
            Divider()
            let projects = store.projects
            if projects.isEmpty {
                VStack(spacing: 14) {
                    WelcomeImage(height: 340)
                        .frame(maxWidth: 620)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(radius: 8, y: 3)
                    Text("No projects yet").font(.title2)
                    Text("Make a project for each listing, then import its photos.")
                        .foregroundStyle(.secondary)
                    Button("New Project…") { showNewProject = true }.controlSize(.large)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 32) {
                        ForEach(projects) { card($0) }
                    }
                    .padding(28)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        // Drop anywhere: a new project named after the folder.
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            DroppedFiles.collect(providers) { store.importDropped($0, into: nil) }
        }
        .overlay { if dropTargeted && cardDropTarget == nil { DropHighlight(text: "Drop photos to start a new project") } }
        .alert("New Project", isPresented: $showNewProject) {
            TextField("Address or name", text: $newName)
            Button("Create") { store.createProject(newName); newName = "" }
            Button("Cancel", role: .cancel) { newName = "" }
        } message: {
            Text("Usually the listing address. Photos you import go into it.")
        }
    }

    private func card(_ p: AppStore.ProjectSummary) -> some View {
        Button { store.openProject(p.name) } label: {
            VStack(alignment: .leading, spacing: 8) {
                // The cover sits in an overlay on a fixed 3:2 frame, so a wide
                // or tall photo is cropped to the card instead of stretching
                // it into its neighbours.
                Color.secondary.opacity(0.12)
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .overlay {
                        if let cover = p.cover {
                            Image(nsImage: cover).resizable().scaledToFill()
                        } else {
                            Image(systemName: "photo.on.rectangle").font(.largeTitle).foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(hovered == p.id ? Color.accentColor : Color.white.opacity(0.08),
                                      lineWidth: hovered == p.id ? 3 : 1))
                    .shadow(color: .black.opacity(hovered == p.id ? 0.35 : 0.2), radius: hovered == p.id ? 10 : 5, y: 3)
                    .scaleEffect(hovered == p.id ? 1.02 : 1)
                    .animation(.easeOut(duration: 0.15), value: hovered)
                Text(p.title).font(.headline).lineLimit(1)
                Text(detail(p)).font(.caption).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? p.id : (hovered == p.id ? nil : hovered) }
        // Drop on a card: add to that project.
        .onDrop(of: [.fileURL], isTargeted: Binding(
            get: { cardDropTarget == p.id },
            set: { cardDropTarget = $0 ? p.id : (cardDropTarget == p.id ? nil : cardDropTarget) })) { providers in
            DroppedFiles.collect(providers) { store.importDropped($0, into: p.name) }
        }
        .overlay {
            if cardDropTarget == p.id {
                RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3).padding(-6)
                    .allowsHitTesting(false)
            }
        }
        .contextMenu {
            Button("Open") { store.openProject(p.name) }
            if !p.name.isEmpty {
                Divider()
                Button("Delete Project…", role: .destructive) {
                    DispatchQueue.main.async { store.requestDeleteListing(p.name) }
                }
            }
        }
    }

    private func detail(_ p: AppStore.ProjectSummary) -> String {
        var parts = ["\(p.photoCount) photo\(p.photoCount == 1 ? "" : "s")"]
        if p.editedCount > 0 { parts.append("\(p.selectedCount) of \(p.editedCount) edited selected") }
        return parts.joined(separator: " · ")
    }
}
#endif

#if os(macOS)
/// The list thumbnail: the version that will be saved once one is selected,
/// otherwise the original. A corner badge counts the versions when there
/// is more than one to choose from.
struct RowThumbnail: View {
    var original: NSImage?
    var edited: URL?
    var versions: Int
    @State private var editedImage: NSImage?

    var body: some View {
        Image(nsImage: (edited != nil ? editedImage : nil) ?? original ?? NSImage())
            .resizable().aspectRatio(contentMode: .fill)
            .frame(width: 72, height: 50).clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .bottomTrailing) {
                if versions > 1 {
                    HStack(spacing: 2) {
                        Image(systemName: "square.stack.fill")
                        Text("\(versions)")
                    }
                    .font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    // Solid orange with a white ring: readable on bright
                    // white rooms and on dark ones alike.
                    .background(Color.orange, in: Capsule())
                    .overlay(Capsule().strokeBorder(.white, lineWidth: 1.2))
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                    .padding(3)
                    .help("\(versions) versions to choose from")
                }
            }
            .task(id: edited) {
                guard let url = edited else { editedImage = nil; return }
                editedImage = await ThumbnailCache.shared.image(for: url)
            }
    }
}

/// Small thumbnails of edited versions, made once per file.
actor ThumbnailCache {
    static let shared = ThumbnailCache()
    private var images: [URL: NSImage] = [:]

    func image(for url: URL) async -> NSImage? {
        if let hit = images[url] { return hit }
        let img = await Task.detached(priority: .userInitiated) { ImageTools.cachedThumbnail(url, maxEdge: 200) }.value
        if let img { images[url] = img }
        return img
    }
}
#endif
