#if os(macOS)
import AppKit
import SwiftUI
import ShowreadyCore

enum PhotoStatus: Equatable {
    case idle, queued, working, done, failed(String)

    var label: String {
        switch self {
        case .idle: return ""
        case .queued: return "Queued"
        case .working: return "Editing…"
        case .done: return "Done"
        case .failed: return "Failed"
        }
    }
}

struct PhotoItem: Identifiable {
    let id = UUID()
    let url: URL
    var name: String { url.deletingPathExtension().lastPathComponent }
    var size: PixelSize
    var thumbnail: NSImage?
    var options: EditOptions
    /// Listing this photo belongs to; empty means unsorted.
    var listing: String = ""
    var status: PhotoStatus = .idle
    var results: [EditVersion] = []  // one per variation, newest run last
    /// The version that gets saved, when `approved` is true.
    var chosen: Int = 0
    /// A version is selected for saving. False means the user unselected it
    /// (or there is nothing to select): the photo is skipped by Save Selected.
    var approved = false
    /// The version on screen. Separate from the selection so browsing
    /// versions never changes what gets saved.
    var viewing: Int = 0
    var maskStrokes: [MaskStroke] = []
    /// What the marked area is for: false removes objects there, true makes
    /// the AI edit only that area and leaves the rest of the photo untouched.
    var changeOnlyMarked = false
    /// Listing title and caption; used for the saved file name and edit log.
    var title = ""
    var photoDescription = ""
    /// True while the title and description are the AI's; typing in either
    /// makes them the user's, and automatic naming then leaves them alone.
    var infoByAI = false
    /// Position in the user's drag-to-reorder order; nil sorts after, by name.
    var sortIndex: Int?
    /// Photos sharing this id are angles of the same room. The first in list
    /// order is staged first; the others copy its furniture.
    var roomGroup: String?
    /// The written staging plan this photo copies (other angles only).
    var matchPlan: String?
    /// The plan written from this photo's chosen staged version, and which
    /// version file it describes, so it is only written again when that changes.
    var leadPlan: String?
    var leadPlanSource: URL?
    /// The title if there is one, otherwise the file name.
    var displayTitle: String { title.isEmpty ? name : title }
    /// Index of the first version the user hasn't looked at yet; nil when
    /// everything has been seen. Drives the "New" badges.
    var firstNew: Int? = nil

    var hasNewVersions: Bool { firstNew.map { results.indices.contains($0) } ?? false }
    func isNew(_ i: Int) -> Bool { firstNew.map { i >= $0 } ?? false }
    /// When Edit was last clicked for this photo.
    var lastEditRequested: Date? { results.compactMap(\.requestedAt).max() }

    var chosenVersion: EditVersion? { results.indices.contains(chosen) ? results[chosen] : nil }
    var viewedVersion: EditVersion? { results.indices.contains(viewing) ? results[viewing] : nil }
    /// The selected version's index, or nil when nothing is selected.
    var selectedIndex: Int? { approved && results.indices.contains(chosen) ? chosen : nil }
    /// Edited, but no version picked, so it would be left out of a save.
    var needsSelection: Bool { !results.isEmpty && selectedIndex == nil }

    /// Clicking a version selects it; clicking the selected one again unselects it.
    mutating func toggleSelection(_ i: Int) {
        guard results.indices.contains(i) else { return }
        viewing = i
        if selectedIndex == i {
            approved = false
        } else {
            chosen = i
            approved = true
        }
    }

    /// New versions arrived. The very first version is selected for the
    /// user; after that their pick stands (or stays empty if they cleared
    /// it), so a re-edit never changes what gets saved. The new version is
    /// put on screen and marked New either way.
    mutating func versionsAdded(count: Int) {
        guard count > 0, !results.isEmpty else { return }
        let first = results.count - count
        if firstNew == nil || !results.indices.contains(firstNew!) { firstNew = first }
        viewing = results.count - 1
        if first == 0 {
            chosen = viewing
            approved = true
        }
    }

    mutating func selectNewest() {
        guard !results.isEmpty else { return }
        chosen = results.count - 1
        viewing = chosen
        approved = true
    }
    var chosenResult: URL? { chosenVersion?.url }
    var lastCost: Double? { results.last?.cost }
}

/// One edited result, with what was asked for when it was made (for the MLS disclosure log).
struct EditVersion: Equatable, Sendable {
    var url: URL
    var edits: [String]
    var altered: Bool
    var cost: Double
    /// Edge-similarity to the original (0-1); nil for local edits, which cannot drift.
    var structureScore: Double? = nil
    /// Staged results legitimately add furniture edges, so they are judged
    /// against the lower staging threshold instead of the relight one.
    var staged: Bool = false
    /// When the user clicked Edit for the batch that made this version. One
    /// time for the whole batch, so photos edited together sort together
    /// however long each one took.
    var requestedAt: Date? = nil

    /// The AI changed the structure of the scene; the user should review before using it.
    var structureSuspect: Bool {
        (structureScore ?? 1) < (staged ? StructureCheck.warnBelowStaged : StructureCheck.warnBelow)
    }
}

/// Settings that persist between launches.
struct AppSettings: Codable, Equatable {
    var modelID = "gpt-image-2"
    var quality: ImageQuality = .low
    var outputLongEdge = 2048
    var variations = 1
    var concurrency = 2
    var levelHorizonLocally = false
    var exportLongEdge = 2048          // common MLS upload size; 0 keeps model size
    var confirmAbove = 5.0             // ask before batches above this many dollars
    var addDisclosureToFilename = false
    // The user's favorite edit settings, used for every newly imported photo.
    // Optional so settings saved by older builds still decode.
    var defaultInteriorOptions: EditOptions? = nil
    var defaultExteriorOptions: EditOptions? = nil
    /// Where the last save went; the save dialog opens there next time.
    var lastSaveFolder: URL? = nil
    /// Photo list order. Optional so settings saved by older builds still decode.
    var sortRecentFirst: Bool? = nil
    /// "custom", "name" or "recent". Optional for older settings files.
    var sortMode: String? = nil
    /// Name and describe photos with AI when they're enhanced.
    var autoDescribe: Bool? = nil
    /// Save as "01 - Kitchen.jpg" in list order; off keeps the original file names.
    var numberedNames: Bool? = nil
    /// The caption model that last worked.
    var describeModel: String? = nil
    /// New versions made so far, for timing the one-time email sign-up.
    var editsMade: Int? = nil
    /// The email sign-up has been shown (answered or dismissed); never ask again.
    var emailAsked: Bool? = nil
}

enum PhotoSort: String, CaseIterable {
    case custom, name, recent
    var label: String {
        switch self {
        case .custom: return "My order (drag to arrange)"
        case .name: return "Name"
        case .recent: return "Recently edited"
        }
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published var photos: [PhotoItem] = [] { didSet { scheduleLibrarySave() } }
    @Published var selection: Set<PhotoItem.ID> = [] {
        didSet { selectWholeRooms(from: oldValue); scheduleLibrarySave() }
    }
    /// The photo last clicked; when a whole room is selected, the angle on screen.
    @Published var focusedID: PhotoItem.ID?

    /// Angles of one room are selected together: picking one picks all, and
    /// unpicking one unpicks the room.
    private func selectWholeRooms(from old: Set<PhotoItem.ID>) {
        let added = selection.subtracting(old)
        let removed = old.subtracting(selection)
        // A plain click leaves exactly one photo selected: that is the angle
        // to show, even if its room was already selected.
        let plainClick = selection.count == 1
        if plainClick { focusedID = selection.first }
        else if let clicked = added.first(where: { _ in true }) { focusedID = clicked }
        var next = selection
        // Cmd-clicking one angle off unpicks its whole room.
        for id in removed where !plainClick {
            guard let g = photos.first(where: { $0.id == id })?.roomGroup else { continue }
            for p in photos where p.roomGroup == g && !added.contains(p.id) { next.remove(p.id) }
        }
        for p in photos where next.contains(p.id) {
            guard let g = p.roomGroup else { continue }
            for q in photos where q.roomGroup == g { next.insert(q.id) }
        }
        if next != selection { selection = next }
        if let f = focusedID, !selection.contains(f) { focusedID = nil }
    }

    /// The one photo to show and edit: the only one selected, or the clicked
    /// angle when the selection is exactly one room. Nil for a real multi-selection.
    var singleFocus: PhotoItem.ID? {
        if selection.count == 1 { return selection.first }
        let picked = photos.filter { selection.contains($0.id) }
        guard let g = picked.first?.roomGroup, picked.allSatisfy({ $0.roomGroup == g }) else { return nil }
        if let f = focusedID, selection.contains(f) { return f }
        return roomLead(g)?.id
    }
    @Published var settings: AppSettings { didSet { save(settings, "settings") } }
    @Published var models: [ImageModel] { didSet { save(models, "models") } }
    @Published var calibration: Calibration { didSet { save(calibration, "calibration") } }
    @Published var ledger: SpendLedger { didSet { save(ledger, "ledger") } }
    @Published var apiKey: String { didSet { Keychain.save(apiKey) } }
    /// Shows the step-by-step OpenAI setup sheet.
    @Published var showSetup = false
    /// An edit failed because the OpenAI account has no credit left.
    @Published var creditNeeded = false
    /// Photos whose title and description the AI is writing right now.
    @Published var describing: Set<PhotoItem.ID> = []
    /// Same-room groups whose staging plan is being written.
    @Published var planningRooms: Set<String> = []
    @Published var isRunning = false { didSet { maybeAskForEmail() } }
    /// Shows the one-time optional email sign-up.
    @Published var showEmailSignup = false
    @Published var alert: String?
    @Published var pendingBatch: (ids: [PhotoItem.ID], estimate: Double)?
    @Published var listings: [String] = [] { didSet { scheduleLibrarySave() } }
    /// New imports go into this listing; nil means unsorted.
    @Published var currentListing: String? { didSet { scheduleLibrarySave() } }
    /// The project browser the app opens to. Off while inside a project.
    @Published var showingProjects = true

    private var runTask: Task<Void, Never>?
    private var librarySaveTask: Task<Void, Never>?
    /// Library mutations during restore must not write a half-restored file.
    private var restoringLibrary = true
    let workDir: URL

    init() {
        var loadedSettings: AppSettings = AppStore.load("settings") ?? AppSettings()
        let loadedModels = ModelCatalog.removingRetired(AppStore.load("models") ?? ModelCatalog.defaults)
        if !loadedModels.contains(where: { $0.id == loadedSettings.modelID }) {
            // The saved model was retired by OpenAI; move to the default.
            loadedSettings.modelID = loadedModels.first?.id ?? "gpt-image-2"
        }
        settings = loadedSettings
        models = loadedModels
        calibration = AppStore.load("calibration") ?? Calibration()
        ledger = AppStore.load("ledger") ?? SpendLedger()
        // An OPENAI_API_KEY environment variable is used when the Keychain is empty (handy for CI and terminal runs).
        let stored = Keychain.load()
        apiKey = stored.isEmpty ? (ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? "") : stored
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        workDir = support.appendingPathComponent("Showready/Results", isDirectory: true)
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        restoreLibrary()
    }

    // MARK: Library persistence

    /// The photo library used to live only in memory, so every quit silently
    /// emptied the app. The snapshot keeps everything that can't be rebuilt:
    /// original paths, listings, edit versions, approvals. Thumbnails and
    /// transient status are rebuilt at load.
    private struct LibrarySnapshot: Codable {
        struct Version: Codable {
            var url: URL
            var edits: [String]
            var altered: Bool
            var cost: Double
            var structureScore: Double?
            // Optional so libraries saved by older builds still decode.
            var staged: Bool?
            var requestedAt: Date?
        }
        struct Photo: Codable {
            var url: URL
            var size: PixelSize
            var options: EditOptions
            var listing: String
            var chosen: Int
            var approved: Bool
            var maskStrokes: [MaskStroke]
            var results: [Version]
            var firstNew: Int?
            var changeOnlyMarked: Bool?
            var title: String?
            var photoDescription: String?
            var infoByAI: Bool?
            var sortIndex: Int?
            var roomGroup: String?
            var matchPlan: String?
            var leadPlan: String?
            var leadPlanSource: URL?
        }
        var photos: [Photo]
        var listings: [String]
        var currentListing: String?
        /// 2 since selection became "click a version in the strip".
        var selectionModel: Int?
        /// The photo on screen at quit, so the app reopens where it was.
        var selectedPhoto: URL?
    }

    private var libraryURL: URL {
        workDir.deletingLastPathComponent().appendingPathComponent("library.json")
    }

    /// Coalesces the many small mutations of a processing run into one write.
    private func scheduleLibrarySave() {
        guard !restoringLibrary else { return }
        librarySaveTask?.cancel()
        librarySaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.saveLibrary()
        }
    }

    private func saveLibrary() {
        let snapshot = LibrarySnapshot(
            photos: photos.map { p in
                LibrarySnapshot.Photo(
                    url: p.url, size: p.size, options: p.options, listing: p.listing,
                    chosen: p.chosen, approved: p.approved, maskStrokes: p.maskStrokes,
                    results: p.results.map {
                        LibrarySnapshot.Version(url: $0.url, edits: $0.edits, altered: $0.altered,
                                                cost: $0.cost, structureScore: $0.structureScore,
                                                staged: $0.staged, requestedAt: $0.requestedAt)
                    },
                    firstNew: p.firstNew, changeOnlyMarked: p.changeOnlyMarked,
                    title: p.title, photoDescription: p.photoDescription, infoByAI: p.infoByAI,
                    sortIndex: p.sortIndex, roomGroup: p.roomGroup, matchPlan: p.matchPlan,
                    leadPlan: p.leadPlan, leadPlanSource: p.leadPlanSource)
            },
            listings: listings,
            currentListing: currentListing,
            selectionModel: 2,
            selectedPhoto: photos.first { selection.contains($0.id) }?.url
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: libraryURL, options: .atomic)
        }
    }

    private func restoreLibrary() {
        defer { restoringLibrary = false }
        guard let data = try? Data(contentsOf: libraryURL),
              let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) else { return }
        listings = snapshot.listings
        currentListing = snapshot.currentListing
        // A photo whose original file is gone can't be edited or exported;
        // drop it rather than show a row that fails on every action.
        photos = snapshot.photos.compactMap { p in
            guard FileManager.default.fileExists(atPath: p.url.path) else { return nil }
            var item = PhotoItem(url: p.url, size: p.size, thumbnail: nil, options: p.options,
                                 listing: p.listing)
            item.results = p.results
                .filter { FileManager.default.fileExists(atPath: $0.url.path) }
                .map { EditVersion(url: $0.url, edits: $0.edits, altered: $0.altered,
                                   cost: $0.cost, structureScore: $0.structureScore,
                                   staged: $0.staged ?? false, requestedAt: $0.requestedAt) }
            // The user's pick stands. If version files went missing the
            // index can't be trusted, so the pick is cleared (unless only one
            // version is left, which is the obvious choice).
            let lostVersions = p.results.count != item.results.count
            item.chosen = item.results.indices.contains(p.chosen) ? p.chosen : max(item.results.count - 1, 0)
            item.approved = !item.results.isEmpty && (lostVersions ? item.results.count == 1 : p.approved)
            item.viewing = item.chosen
            if !lostVersions { item.firstNew = p.firstNew }
            item.maskStrokes = p.maskStrokes
            item.changeOnlyMarked = p.changeOnlyMarked ?? false
            item.title = p.title ?? ""
            item.photoDescription = p.photoDescription ?? ""
            item.infoByAI = p.infoByAI ?? false
            item.sortIndex = p.sortIndex
            item.roomGroup = p.roomGroup
            item.matchPlan = p.matchPlan
            item.leadPlan = p.leadPlan
            item.leadPlanSource = p.leadPlanSource
            if !item.results.isEmpty { item.status = .done }
            return item
        }
        // Reopen on the photo that was on screen, as long as it is in the
        // listing being shown; otherwise the first photo of that listing.
        let visible = visiblePhotos
        if let url = snapshot.selectedPhoto, let p = visible.first(where: { $0.url == url }) {
            selection = [p.id]
        } else if let first = visible.first {
            selection = [first.id]
        }
        regenerateThumbnails()
    }

    /// Thumbnails aren't snapshotted with the library; they come from a small
    /// disk cache (`ImageTools.cachedThumbnail`), so they show almost at once.
    /// Each project's cover photo goes first, then the rest, a few at a time.
    private func regenerateThumbnails() {
        var pending = photos.filter { $0.thumbnail == nil }
        var coverIDs = Set<PhotoItem.ID>()
        for name in Set(photos.map(\.listing)) {
            let items = photos.filter { $0.listing == name }
            if let c = items.first(where: { $0.selectedIndex != nil }) ?? items.first { coverIDs.insert(c.id) }
        }
        pending.sort { coverIDs.contains($0.id) && !coverIDs.contains($1.id) }
        let jobs = pending.map { ($0.id, $0.url) }
        Task {
            await withTaskGroup(of: (PhotoItem.ID, NSImage?).self) { group in
                var next = 0
                func add() {
                    guard next < jobs.count else { return }
                    let (id, url) = jobs[next]; next += 1
                    group.addTask(priority: .userInitiated) { (id, ImageTools.cachedThumbnail(url)) }
                }
                for _ in 0..<4 { add() }
                for await (id, thumb) in group {
                    if let i = self.photos.firstIndex(where: { $0.id == id }) { self.photos[i].thumbnail = thumb }
                    add()
                }
            }
        }
    }

    // MARK: Persistence

    private func save<T: Encodable>(_ v: T, _ key: String) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: key) }
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    // MARK: Model helpers

    var model: ImageModel {
        models.first { $0.id == settings.modelID } ?? models.first ?? ModelCatalog.defaults[0]
    }

    var effectiveQuality: ImageQuality {
        model.qualities.contains(settings.quality) ? settings.quality : (model.qualities.last ?? .high)
    }

    func outputSize(for p: PhotoItem) -> PixelSize {
        OutputSizer.size(for: p.size, longEdge: settings.outputLongEdge, model: model)
    }

    /// The three quality levels people choose from; the model is automatic.
    var qualityChoices: [ImageQuality] {
        [.low, .medium, .high].filter(model.qualities.contains)
    }

    /// Rough cost of one typical photo (2048 px, 3:2) at a quality level.
    func typicalCost(_ q: ImageQuality) -> Double {
        let out = OutputSizer.size(for: PixelSize(width: 3000, height: 2000), longEdge: settings.outputLongEdge, model: model)
        return CostEstimator.estimate(model: model, quality: q, inputSize: out, outputSize: out,
                                      prompt: PromptBuilder.prompt(for: EditOptions.defaults(for: .interior)),
                                      variations: 1, hasMask: false, calibration: calibration).dollars
    }

    func estimate(for p: PhotoItem) -> CostEstimate {
        let out = outputSize(for: p)
        return CostEstimator.estimate(model: model, quality: effectiveQuality, inputSize: out, outputSize: out,
                                      prompt: PromptBuilder.prompt(for: p.options, hasMask: !p.maskStrokes.isEmpty),
                                      variations: 1, hasMask: !p.maskStrokes.isEmpty,
                                      calibration: calibration)
    }

    func estimate(ids: [PhotoItem.ID]) -> Double {
        photos.filter { ids.contains($0.id) }.reduce(0) { $0 + estimate(for: $1).dollars }
    }

    func index(_ id: PhotoItem.ID) -> Int? { photos.firstIndex { $0.id == id } }

    var selectedIDs: [PhotoItem.ID] { photos.map(\.id).filter { selection.contains($0) } }

    // MARK: Default edit settings (the user's presets)

    /// What a newly imported photo starts with: the saved preset for its kind, or the built-in defaults.
    func defaultOptions(for kind: PhotoKind) -> EditOptions {
        var o = (kind == .interior ? settings.defaultInteriorOptions : settings.defaultExteriorOptions)
            ?? EditOptions.defaults(for: kind)
        o.kind = kind
        o.customInstructions = ""
        return o
    }

    /// True when a photo's edits differ from the saved default for its kind.
    /// Photo-specific instructions don't count, and unset optional fields
    /// compare equal to their off/empty values.
    func editsDifferFromDefault(_ p: PhotoItem) -> Bool {
        Self.normalized(p.options) != Self.normalized(defaultOptions(for: p.options.kind))
    }

    /// True while some other photo of the same kind in the project in view
    /// has different edits, i.e. "Apply to all" would still change something.
    func othersOfKindDiffer(_ p: PhotoItem) -> Bool {
        let mine = Self.normalized(p.options)
        return visiblePhotos.contains {
            $0.id != p.id && $0.options.kind == p.options.kind && Self.normalized($0.options) != mine
        }
    }

    private static func normalized(_ o: EditOptions) -> EditOptions {
        func norm(_ o: EditOptions) -> EditOptions {
            var o = o
            o.customInstructions = ""
            o.removeStrays = o.removeStrayObjects
            let notes = o.stagingRequest.trimmingCharacters(in: .whitespacesAndNewlines)
            o.stagingNotes = notes.isEmpty ? nil : notes
            return o
        }
        return norm(o)
    }

    /// Saves one photo's options as the preset for new photos of that kind.
    func saveDefaultOptions(from id: PhotoItem.ID) {
        guard let src = photos.first(where: { $0.id == id }) else { return }
        var o = src.options
        o.customInstructions = ""   // photo-specific notes don't belong in a preset
        if o.kind == .interior { settings.defaultInteriorOptions = o }
        else { settings.defaultExteriorOptions = o }
    }

    /// Copies one photo's options to every photo of the same kind,
    /// keeping each photo's own custom instructions.
    func applyOptionsToAll(from id: PhotoItem.ID) {
        guard let src = photos.first(where: { $0.id == id }) else { return }
        // Only the project in view: other listings keep their own edits.
        let inView = Set(visiblePhotos.map(\.id))
        for i in photos.indices where photos[i].options.kind == src.options.kind && photos[i].id != id
            && inView.contains(photos[i].id) {
            var o = src.options
            o.customInstructions = photos[i].options.customInstructions
            photos[i].options = o
        }
    }

    // MARK: Listings (shown to the user as projects)

    struct ProjectSummary: Identifiable {
        /// The listing name; "" is the Unsorted project.
        var name: String
        var id: String { name }
        var title: String { name.isEmpty ? "Unsorted" : name }
        var photoCount: Int
        var editedCount: Int
        var selectedCount: Int
        var cover: NSImage?
    }

    /// Every project for the home screen, in creation order, with Unsorted
    /// last when it has photos.
    var projects: [ProjectSummary] {
        var names = listings
        for p in photos where !p.listing.isEmpty && !names.contains(p.listing) { names.append(p.listing) }
        if photos.contains(where: { $0.listing.isEmpty }) { names.append("") }
        return names.map { n in
            let items = photos.filter { $0.listing == n }
            let cover = items.first(where: { $0.selectedIndex != nil && $0.thumbnail != nil })?.thumbnail
                ?? items.first(where: { $0.thumbnail != nil })?.thumbnail
            return ProjectSummary(name: n, photoCount: items.count,
                                  editedCount: items.filter { !$0.results.isEmpty }.count,
                                  selectedCount: items.filter { $0.selectedIndex != nil }.count,
                                  cover: cover)
        }
    }

    /// Goes inside a project: the library shows only its photos, imports go into it.
    func openProject(_ name: String) {
        currentListing = name
        showingProjects = false
        let visible = visiblePhotos
        if !visible.contains(where: { selection.contains($0.id) }) {
            selection = visible.first.map { [$0.id] } ?? []
        }
    }

    /// Files dropped on the home screen: into `project` when dropped on its
    /// card, otherwise into a project named after the folder they came from.
    func importDropped(_ urls: [URL], into project: String?) {
        guard !urls.isEmpty else { return }
        let name = project ?? Self.projectName(for: urls)
        addListing(name)
        openProject(name)
        importURLs(urls)
    }

    static func projectName(for urls: [URL]) -> String {
        guard let u = urls.first else { return "New Project" }
        var isDir: ObjCBool = false
        let folder = FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) && isDir.boolValue
            ? u : u.deletingLastPathComponent()
        let n = folder.lastPathComponent
        return n.isEmpty || n == "/" ? "New Project" : n
    }

    func createProject(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        addListing(n)
        openProject(n)
    }

    func addListing(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        if !listings.contains(n) { listings.append(n) }
        currentListing = n
    }

    /// Removes a listing and all its photos from the app. Edited versions are
    /// deleted; original photos and anything already saved are not touched.
    func requestDeleteListing(_ name: String) {
        let ids = photos.filter { $0.listing == name }.map(\.id)
        let alert = NSAlert()
        alert.messageText = "Delete the project “\(name)”?"
        alert.informativeText = ids.isEmpty
            ? "The project has no photos."
            : "Its \(ids.count) photo\(ids.count == 1 ? " is" : "s are") removed from the app and the edited versions are deleted. Your original photos and the photos you already saved are not touched."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete Project")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if currentListing == name { currentListing = nil }
        remove(ids)
        listings.removeAll { $0 == name }
    }

    func moveToListing(_ ids: [PhotoItem.ID], listing: String) {
        for i in photos.indices where ids.contains(photos[i].id) { photos[i].listing = listing }
    }

    var sortRecentFirst: Bool {
        get { settings.sortRecentFirst ?? false }
        set { settings.sortRecentFirst = newValue }
    }

    /// Name order, or most recently edited first. Photos edited in one batch
    /// share a time, so they stay together; never-edited photos go last.
    var sortMode: PhotoSort {
        get { settings.sortMode.flatMap(PhotoSort.init(rawValue:)) ?? (sortRecentFirst ? .recent : .custom) }
        set { settings.sortMode = newValue.rawValue; settings.sortRecentFirst = newValue == .recent }
    }

    var numberedNames: Bool {
        get { settings.numberedNames ?? true }
        set { settings.numberedNames = newValue }
    }
    var autoDescribe: Bool {
        // Always on: titles you typed are never replaced (see autoDescribeIfNeeded).
        get { true }
        set { settings.autoDescribe = newValue }
    }

    private func sorted(_ items: [PhotoItem]) -> [PhotoItem] {
        let mode = sortMode
        return items.sorted { a, b in
            switch mode {
            case .recent:
                let ta = a.lastEditRequested ?? .distantPast, tb = b.lastEditRequested ?? .distantPast
                if ta != tb { return ta > tb }
            case .custom:
                let ia = a.sortIndex ?? Int.max, ib = b.sortIndex ?? Int.max
                if ia != ib { return ia < ib }
            case .name: break
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    /// Drag-to-reorder within one section of the list. Switches to the
    /// user's own order and numbers that section from 0.
    func movePhotos(_ items: [PhotoItem], from: IndexSet, to: Int) {
        var ids = items.map(\.id)
        ids.move(fromOffsets: from, toOffset: to)
        for (n, id) in ids.enumerated() { if let i = index(id) { photos[i].sortIndex = n } }
        sortMode = .custom
    }

    /// Sidebar sections. A single unnamed section until the first listing
    /// exists. Choosing a listing filters the library to it; "All photos"
    /// (nil) shows every listing as its own section.
    var listingSections: [(name: String, items: [PhotoItem])] {
        if let current = currentListing {
            return [(current, sorted(photos.filter { $0.listing == current }))]
        }
        let hasListings = !listings.isEmpty || photos.contains { !$0.listing.isEmpty }
        guard hasListings else { return [("", sorted(photos))] }
        var names = listings
        for p in photos where !p.listing.isEmpty && !names.contains(p.listing) { names.append(p.listing) }
        var out: [(String, [PhotoItem])] = names.map { n in (n, sorted(photos.filter { $0.listing == n })) }
        let unsorted = sorted(photos.filter { $0.listing.isEmpty })
        if !unsorted.isEmpty { out.append(("Unsorted", unsorted)) }
        return out
    }

    // MARK: Selection / approval

    /// The photos the library is showing: the chosen listing, or everything.
    /// Saving works on these only, so photos from another listing never ride
    /// along into the folder the user picked.
    var visiblePhotos: [PhotoItem] {
        guard let current = currentListing else { return photos }
        return photos.filter { $0.listing == current }
    }

    var approvedIDs: [PhotoItem.ID] { visiblePhotos.filter { $0.approved && $0.chosenResult != nil }.map(\.id) }
    /// True when some, but not all, of the list is highlighted: Save then
    /// covers only those. One highlighted photo saves just that photo.
    var savesHighlighted: Bool { !selection.isEmpty && !allSelected }
    /// Every photo in the current list is highlighted.
    var allSelected: Bool {
        let ids = visiblePhotos.map(\.id)
        return !ids.isEmpty && ids.allSatisfy { selection.contains($0) }
    }
    /// Highlights every photo in the current list, so Save covers them all.
    func selectAll() { selection = Set(visiblePhotos.map(\.id)) }
    /// What the Save button saves: the highlighted photos that are ready,
    /// or every ready photo when nothing (or everything) is highlighted.
    var saveIDs: [PhotoItem.ID] {
        savesHighlighted ? approvedIDs.filter { selection.contains($0) } : approvedIDs
    }


    /// Called after every result append. See `PhotoItem.versionsAdded`.
    private func applyAutoSelection(at j: Int, added: Int) {
        photos[j].versionsAdded(count: added)
        settings.editsMade = (settings.editsMade ?? 0) + added
        maybeAskForEmail()
    }

    /// Edits made before the optional email sign-up appears.
    static let emailSignupAfterEdits = 8

    /// Offers the email sign-up once, after a few edits, and only when nothing
    /// is running, so it never interrupts a batch.
    private func maybeAskForEmail() {
        guard settings.emailAsked != true, !showEmailSignup, !isRunning,
              (settings.editsMade ?? 0) >= Self.emailSignupAfterEdits,
              !showSetup else { return }
        showEmailSignup = true
    }

    /// Records that the sign-up was answered or dismissed, so it never returns.
    func finishEmailSignup() {
        settings.emailAsked = true
        showEmailSignup = false
    }

    /// Moves the single selection up (-1) or down (+1) through the photos the
    /// sidebar is showing, in display order.
    func stepSelection(_ delta: Int) {
        let order = listingSections.flatMap(\.items).map(\.id)
        guard !order.isEmpty else { return }
        guard let current = singleFocus ?? selection.first, let idx = order.firstIndex(of: current) else {
            selection = [delta > 0 ? order.first! : order.last!]
            return
        }
        selection = [order[min(max(idx + delta, 0), order.count - 1)]]
    }

    // MARK: Import

    /// Unattended import for scripting: a folder to import at launch, with an
    /// optional listing it goes into. Read from SHOWREADY_IMPORT_DIR /
    /// SHOWREADY_IMPORT_LISTING, or from one-shot `pendingImportDir` /
    /// `pendingImportListing` defaults (cleared once read) — the defaults route
    /// exists because `open` can't pass environment, and launching the binary
    /// directly ties the app to the caller's TCC file permissions.
    func importFromEnvironment() {
        let env = ProcessInfo.processInfo.environment
        let defaults = UserDefaults.standard
        let dir = env["SHOWREADY_IMPORT_DIR"] ?? defaults.string(forKey: "pendingImportDir")
        let listing = env["SHOWREADY_IMPORT_LISTING"] ?? defaults.string(forKey: "pendingImportListing")
        defaults.removeObject(forKey: "pendingImportDir")
        defaults.removeObject(forKey: "pendingImportListing")
        guard let dir else { return }
        if let listing, !listing.isEmpty { addListing(listing) }
        showingProjects = false
        importURLs([URL(fileURLWithPath: dir)])
    }

    func importURLs(_ urls: [URL]) {
        var files: [URL] = []
        for u in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                let items = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
                files += items.sorted { $0.lastPathComponent < $1.lastPathComponent }
            } else {
                files.append(u)
            }
        }
        let exts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "dng", "cr2", "cr3", "nef", "arw"]
        // Duplicates are judged per project: the same original can be used in
        // another project, just not twice in this one.
        let target = currentListing ?? ""
        let known = Set(photos.filter { $0.listing == target }.map(\.url))
        let images = files.filter { exts.contains($0.pathExtension.lowercased()) }
        let newFiles = images.filter { !known.contains($0) }
        guard !newFiles.isEmpty else {
            // Say why nothing happened instead of doing nothing.
            alert = images.isEmpty
                ? "No photos found in what you added. Show Ready takes JPEG, HEIC, PNG, TIFF and camera RAW files."
                : "Those photos are already in this project."
            return
        }
        Task {
            // Load a few photos at a time. One decode + Vision classification per
            // file is fine; dozens at once spike memory and get the app killed.
            let window = 3
            var unreadable: [String] = []
            var showedNew = false
            await withTaskGroup(of: (URL, (PixelSize, NSImage?, PhotoKind)?).self) { group in
                var iterator = newFiles.makeIterator()
                func addNext() {
                    guard let url = iterator.next() else { return }
                    group.addTask {
                        await Task.detached(priority: .userInitiated) { () -> (URL, (PixelSize, NSImage?, PhotoKind)?) in
                            guard let size = ImageTools.pixelSize(url) else { return (url, nil) }
                            return (url, (size, ImageTools.cachedThumbnail(url), ImageTools.guessKind(url)))
                        }.value
                    }
                }
                for _ in 0..<window { addNext() }
                for await (url, loaded) in group {
                    if let (size, thumb, kind) = loaded {
                        if !self.photos.contains(where: { $0.url == url && $0.listing == target }) {
                            self.photos.append(PhotoItem(url: url, size: size, thumbnail: thumb,
                                                         options: self.defaultOptions(for: kind),
                                                         listing: target))
                            // Show the first photo of what was just added, not
                            // whatever happened to be first in the whole library.
                            if !showedNew, let added = self.photos.last {
                                showedNew = true
                                self.selection = [added.id]
                            }
                        }
                    } else {
                        unreadable.append(url.lastPathComponent)
                    }
                    addNext()
                }
            }
            if !unreadable.isEmpty {
                self.alert = "Could not read: \(unreadable.joined(separator: ", "))"
            }
        }
    }

    /// Asks before removing, because there is no undo. Originals stay on disk.
    func requestRemove(_ ids: [PhotoItem.ID]) {
        guard !ids.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = ids.count == 1 ? "Remove this photo from the library?"
                                           : "Remove \(ids.count) photos from the library?"
        alert.informativeText = "Their edited versions are deleted. The original files stay on disk and can be imported again."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { remove(ids) }
    }

    func remove(_ ids: [PhotoItem.ID]) {
        // Keep the user's place in the list: select what now sits where the
        // first removed photo was.
        let order = listingSections.flatMap(\.items).map(\.id)
        let anchor = order.firstIndex { ids.contains($0) } ?? 0
        for p in photos where ids.contains(p.id) {
            for v in p.results { deleteResultFile(v.url) }
        }
        photos.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        if selection.isEmpty {
            let remaining = listingSections.flatMap(\.items).map(\.id)
            if !remaining.isEmpty { selection = [remaining[min(anchor, remaining.count - 1)]] }
        }
    }

    /// Deletes one edited version of a photo, and its file. If it was the
    /// selected version, the newest remaining one becomes selected.
    func deleteVersion(_ id: PhotoItem.ID, at index: Int) {
        guard let i = self.index(id), photos[i].results.indices.contains(index) else { return }
        let removed = photos[i].results.remove(at: index)
        deleteResultFile(removed.url)
        if photos[i].results.isEmpty {
            photos[i].chosen = 0
            photos[i].viewing = 0
            photos[i].approved = false
            photos[i].status = .idle
        } else if index == photos[i].chosen && photos[i].approved {
            // The selected version is gone; the newest remaining takes over.
            photos[i].selectNewest()
        } else {
            if let f = photos[i].firstNew, index < f { photos[i].firstNew = f - 1 }
            if index < photos[i].chosen { photos[i].chosen -= 1 }
            photos[i].chosen = min(photos[i].chosen, photos[i].results.count - 1)
            if index < photos[i].viewing { photos[i].viewing -= 1 }
            photos[i].viewing = min(photos[i].viewing, photos[i].results.count - 1)
        }
    }

    /// Only ever deletes inside the app's own Results folder — a photo's
    /// `url` (the original) must never reach this.
    private func deleteResultFile(_ url: URL) {
        guard url.path.hasPrefix(workDir.path) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Copies one photo's options to others of the same kind, for consistent listings.
    func applyOptionsToSelection(from id: PhotoItem.ID) {
        guard let src = photos.first(where: { $0.id == id }) else { return }
        for i in photos.indices where selection.contains(photos[i].id) && photos[i].options.kind == src.options.kind {
            photos[i].options = src.options
        }
    }

    // MARK: Processing

    func requestRun(_ ids: [PhotoItem.ID]) {
        guard !ids.isEmpty else { return }
        guard !apiKey.isEmpty else { showSetup = true; return }
        // The Enhance button already shows the price, so no extra confirmation.
        run(ids)
    }

    /// Runs AI edits. Rooms are kept together: when a room's first photo is
    /// in the batch with staging on, its other angles wait for it, then copy
    /// its furniture. Everything else runs straight away.
    func run(_ ids: [PhotoItem.ID]) {
        pendingBatch = nil
        for id in ids { if let i = index(id) { photos[i].status = .queued } }
        isRunning = true
        let requestedAt = Date()
        var rooms: [(group: String, lead: PhotoItem.ID, before: Int, followers: [PhotoItem.ID])] = []
        var later = Set<PhotoItem.ID>()
        for g in Set(ids.compactMap { id in photos.first { $0.id == id }?.roomGroup }) {
            let members = roomMembers(g)
            guard let lead = members.first, ids.contains(lead.id), lead.options.stagingStyle != .none else { continue }
            let followers = members.dropFirst().map(\.id).filter(ids.contains)
            guard !followers.isEmpty else { continue }
            rooms.append((g, lead.id, lead.results.count, followers))
            later.formUnion(followers)
        }
        let first = ids.filter { !later.contains($0) }
        runTask = Task {
            await runBatch(first, requestedAt: requestedAt)
            var second: [PhotoItem.ID] = []
            for room in rooms where !Task.isCancelled {
                // The lead's fresh version is what the other angles copy.
                guard let i = index(room.lead), photos[i].results.count > room.before else { continue }
                photos[i].chosen = photos[i].results.count - 1
                photos[i].approved = true
                if await prepareMatch(room.group, only: room.followers) { second += room.followers }
            }
            await runBatch(second, requestedAt: requestedAt)
            for i in photos.indices where photos[i].status == .queued { photos[i].status = .idle }
            isRunning = false
        }
    }

    private func runBatch(_ ids: [PhotoItem.ID], requestedAt: Date) async {
        // Fixed: more at once hits OpenAI's rate limits on new accounts.
        let limit = 3
        await withTaskGroup(of: Void.self) { group in
            var running = 0
            for id in ids {
                if Task.isCancelled { break }
                if running >= limit { _ = await group.next(); running -= 1 }
                group.addTask { await self.process(id, requestedAt: requestedAt) }
                running += 1
            }
        }
    }

    /// Changes an existing version: starts from that edited image and makes
    /// only the requested change. The result is added as a new version.
    func revise(_ id: PhotoItem.ID, version vi: Int, request: String) {
        let request = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { return }
        guard !apiKey.isEmpty else { showSetup = true; return }
        guard let i = index(id), photos[i].results.indices.contains(vi) else { return }
        photos[i].status = .working
        isRunning = true
        let requestedAt = Date()
        runTask = Task {
            await processRevision(id, version: vi, request: request, requestedAt: requestedAt)
            isRunning = false
        }
    }

    private func processRevision(_ id: PhotoItem.ID, version vi: Int, request: String, requestedAt: Date) async {
        guard let i = index(id) else { return }
        let p = photos[i]
        let parent = p.results[vi]
        let model = self.model
        let quality = effectiveQuality
        let size = outputSize(for: p)
        let prompt = PromptBuilder.revisionPrompt(request, kind: p.options.kind)
        let est = estimate(for: p)
        let client = OpenAIImageClient(apiKey: apiKey)
        let workDir = self.workDir
        let sourceURL = p.url
        let parentURL = parent.url
        let known = models + ModelCatalog.defaults
        let candidates: [ImageModel] = ModelCatalog.fallbackOrder(startingAt: model.id)
            .compactMap { id in known.first { $0.id == id } }
        do {
            let work = Task.detached(priority: .userInitiated) { () -> (EditResult, [URL], [Double?], String) in
                let upload = try ImageTools.uploadData(parentURL, size: size, levelHorizon: false, asPNG: false)
                var r: EditResult?
                var used = model.id
                for (k, m) in candidates.enumerated() {
                    let q = m.qualities.contains(quality) ? quality : (m.qualities.first ?? .low)
                    let req = EditRequest(model: m, prompt: prompt, image: upload, imageMime: "image/jpeg",
                                          mask: nil, size: size, quality: q, variations: 1)
                    do {
                        r = try await client.edit(req)
                        used = m.id
                        break
                    } catch let e as OpenAIError where e.isModelGone && k < candidates.count - 1 {
                        continue
                    }
                }
                guard let r else { throw OpenAIError.badResponse("no image model available") }
                var urls: [URL] = []
                for data in r.images {
                    let u = workDir.appendingPathComponent("\(UUID().uuidString).jpg")
                    try data.write(to: u)
                    urls.append(u)
                }
                // Still judged against the original photo: the building must not drift.
                let scores: [Double?] = urls.map {
                    ImageTools.structureScore(sourceURL: sourceURL, resultURL: $0, leveled: false)
                }
                return (r, urls, scores, used)
            }
            let result = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            if result.3 != settings.modelID { settings.modelID = result.3 }
            let actual = result.0.usage.map { CostEstimator.actualCost(model: model, usage: $0) }
            let edits = parent.edits + ["then: \(request.replacingOccurrences(of: "\n", with: " / "))"]
            ledger.entries.append(SpendEntry(photoName: p.url.lastPathComponent, model: model.id,
                                             quality: quality, estimated: est.dollars, actual: actual,
                                             edits: edits))
            guard let j = index(id) else { return }
            let versions = zip(result.1, result.2).map {
                // Additions like furniture count as staging for the structure check.
                EditVersion(url: $0, edits: edits, altered: true, cost: actual ?? est.dollars,
                            structureScore: $1, staged: true, requestedAt: requestedAt)
            }
            photos[j].results.append(contentsOf: versions)
            photos[j].status = .done
            applyAutoSelection(at: j, added: versions.count)
        } catch is CancellationError {
            if let j = index(id) { photos[j].status = .idle }
        } catch let e as URLError where e.code == .cancelled {
            if let j = index(id) { photos[j].status = .idle }
        } catch {
            if (error as? OpenAIError)?.isOutOfCredit == true { creditNeeded = true }
            if let j = index(id) { photos[j].status = .failed(error.localizedDescription) }
        }
    }

    func cancel() {
        runTask?.cancel()
    }

    private func process(_ id: PhotoItem.ID, requestedAt: Date) async {
        guard !Task.isCancelled, let i = index(id) else { return }
        photos[i].status = .working
        let p = photos[i]
        let model = self.model
        let quality = effectiveQuality
        let size = outputSize(for: p)
        let hasMask = !p.maskStrokes.isEmpty
        // "Change only this area": the AI's result is kept inside the mark only.
        let markedOnly = hasMask && p.changeOnlyMarked
        // Another angle of a staged room: copy that room's furniture.
        let plan = (p.roomGroup != nil && p.options.stagingStyle != .none) ? p.matchPlan : nil
        let prompt = markedOnly ? PromptBuilder.markedAreaPrompt(for: p.options, stagingPlan: plan)
                                : PromptBuilder.prompt(for: p.options, hasMask: hasMask, stagingPlan: plan)
        let est = estimate(for: p)
        let level = false  // the AI straightens; local leveling is retired
        // One version per click; enhance again for another to choose from.
        let n = 1
        let client = OpenAIImageClient(apiKey: apiKey)
        let strokes = p.maskStrokes
        let workDir = self.workDir
        let sourceURL = p.url
        let sourceSize = p.size
        let summary = markedOnly
            ? ["only the marked area changed"] + (p.options.customInstructions.isEmpty ? [] : p.options.summary.filter { $0.hasPrefix("agent instructions") })
                + (p.options.stagingStyle != .none ? ["virtually staged (\(p.options.stagingStyle.rawValue))"] : [])
            : p.options.summary
        let altered = p.options.isMaterialAlteration
        // Staging adds furniture on purpose, so staged results are judged
        // against the lower staging threshold — a redrawn room still scores
        // near zero and must be flagged.
        let staged = p.options.stagingStyle != .none
        let guardColors = !markedOnly && ColorGuard.applies(to: p.options)
        let known = models + ModelCatalog.defaults
        let candidates: [ImageModel] = ModelCatalog.fallbackOrder(startingAt: model.id)
            .compactMap { id in known.first { $0.id == id } }

        do {
            let work = Task.detached(priority: .userInitiated) { () -> (EditResult, [URL], [Double?], String) in
                // Levelling rotates the photo, which would misplace a painted mask.
                let upload = try ImageTools.uploadData(sourceURL, size: size, levelHorizon: level && !hasMask, asPNG: hasMask)
                let crop = ImageTools.fillCrop(source: sourceSize, target: size)
                let mask = hasMask ? MaskRenderer.png(strokes: strokes, size: size, crop: crop) : nil
                // The model is picked automatically. If OpenAI has retired it,
                // move down the list until one answers.
                var r: EditResult?
                var used = model.id
                for (k, m) in candidates.enumerated() {
                    let q = m.qualities.contains(quality) ? quality : (m.qualities.first ?? .low)
                    let req = EditRequest(model: m, prompt: prompt, image: upload,
                                          imageMime: hasMask ? "image/png" : "image/jpeg", mask: mask,
                                          size: size, quality: q, variations: n)
                    do {
                        r = try await client.edit(req)
                        used = m.id
                        break
                    } catch let e as OpenAIError where e.isModelGone && k < candidates.count - 1 {
                        continue
                    }
                }
                guard let r else { throw OpenAIError.badResponse("no image model available") }
                var urls: [URL] = []
                for data in r.images {
                    let u = workDir.appendingPathComponent("\(UUID().uuidString).jpg")
                    try data.write(to: u)
                    if markedOnly, let matte = MaskRenderer.matte(strokes: strokes, size: size, crop: crop) {
                        _ = ImageTools.pasteMarkedArea(result: u, original: upload, matte: matte)
                    }
                    // Models warm whole rooms on their own; take that back.
                    if guardColors { ImageTools.removeAddedCast(sourceURL: sourceURL, resultURL: u) }
                    urls.append(u)
                }
                let scores: [Double?] = urls.map {
                    ImageTools.structureScore(sourceURL: sourceURL, resultURL: $0, leveled: level && !hasMask)
                }
                return (r, urls, scores, used)
            }
            let result = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }

            if result.3 != settings.modelID {
                // Remember the model that worked so the next photo starts there.
                settings.modelID = result.3
            }
            let actual = result.0.usage.map { CostEstimator.actualCost(model: model, usage: $0) }
            if let usage = result.0.usage {
                calibration.record(model: model.id, quality: quality, usage: usage, outputSize: size,
                                   imageCount: result.1.count, inputSize: size)
            }
            ledger.entries.append(SpendEntry(photoName: p.url.lastPathComponent, model: model.id,
                                             quality: quality, estimated: est.dollars, actual: actual,
                                             edits: p.options.summary))
            guard let j = index(id) else { return }
            let perImage = (actual ?? est.dollars) / Double(max(result.1.count, 1))
            let versions = zip(result.1, result.2).map {
                EditVersion(url: $0, edits: summary, altered: altered, cost: perImage,
                            structureScore: $1, staged: staged, requestedAt: requestedAt)
            }
            photos[j].results.append(contentsOf: versions)
            photos[j].status = .done
            applyAutoSelection(at: j, added: versions.count)
            autoDescribeIfNeeded(id)
        } catch is CancellationError {
            if let j = index(id) { photos[j].status = .idle }
        } catch let e as URLError where e.code == .cancelled {
            if let j = index(id) { photos[j].status = .idle }
        } catch {
            if (error as? OpenAIError)?.isOutOfCredit == true { creditNeeded = true }
            if let j = index(id) { photos[j].status = .failed(error.localizedDescription) }
        }
    }

    /// Free local enhancement, no API call.
    func quickEnhance(_ ids: [PhotoItem.ID]) {
        let level = false  // the AI straightens; local leveling is retired
        let jobs: [(PhotoItem.ID, URL)] = ids.compactMap { id in index(id).map { (id, photos[$0].url) } }
        guard !jobs.isEmpty else { return }
        for (id, _) in jobs { if let i = index(id) { photos[i].status = .queued } }
        let requestedAt = Date()
        let workDir = self.workDir
        Task {
            // A couple at a time: each job renders the photo at full resolution,
            // and dozens at once spike memory and freeze the Mac.
            let window = 2
            await withTaskGroup(of: (PhotoItem.ID, Result<URL, Error>).self) { group in
                var iterator = jobs.makeIterator()
                @MainActor func addNext() {
                    guard let (id, url) = iterator.next() else { return }
                    if let i = self.index(id) { self.photos[i].status = .working }
                    group.addTask {
                        await Task.detached(priority: .userInitiated) {
                            do {
                                let out = workDir.appendingPathComponent("\(UUID().uuidString).jpg")
                                let img = try ImageTools.quickEnhance(url, levelHorizon: level)
                                try ImageTools.jpeg(img, quality: 0.93).write(to: out)
                                return (id, .success(out))
                            } catch {
                                return (id, .failure(error))
                            }
                        }.value
                    }
                }
                for _ in 0..<window { addNext() }
                for await (id, result) in group {
                    if let j = self.index(id) {
                        switch result {
                        case .success(let out):
                            self.photos[j].results.append(EditVersion(url: out, edits: ["local auto-enhance"], altered: false,
                                                                      cost: 0, requestedAt: requestedAt))
                            self.photos[j].status = .done
                            self.applyAutoSelection(at: j, added: 1)
                        case .failure(let e):
                            self.photos[j].status = .failed(e.localizedDescription)
                        }
                    }
                    addNext()
                }
            }
        }
    }

    // MARK: Titles and descriptions

    /// After an AI enhance: (re)write the title and description, unless the
    /// user typed their own. Quick Enhance doesn't call this (it's free).
    // MARK: Same room, several angles

    /// The photos of a same-room group, in list order; the first is the lead.
    func roomMembers(_ group: String) -> [PhotoItem] {
        let shown = listingSections.flatMap(\.items)
        let inList = shown.filter { $0.roomGroup == group }
        let rest = photos.filter { $0.roomGroup == group && !inList.map(\.id).contains($0.id) }
        return inList + rest
    }

    func roomLead(_ group: String) -> PhotoItem? { roomMembers(group).first }

    /// Groups photos into one room: they share one set of edits, sit
    /// together in the list (first in list order leads), and are enhanced
    /// together.
    func groupAsSameRoom(_ ids: [PhotoItem.ID]) {
        guard ids.count > 1 else { return }
        let group = UUID().uuidString
        let order = listingSections.flatMap(\.items).map(\.id)
        let members = ids.sorted { (order.firstIndex(of: $0) ?? .max) < (order.firstIndex(of: $1) ?? .max) }
        let shared = members.first.flatMap(index).map { photos[$0].options }
        for id in members {
            guard let i = index(id) else { continue }
            let old = photos[i].roomGroup
            photos[i].roomGroup = group
            photos[i].matchPlan = nil
            if let shared { photos[i].options = shared }
            if let old { dissolveIfAlone(old) }
        }
        selection = selection.union(members)
        // Keep the angles next to each other, right after the lead.
        if let lead = members.first, let at = order.firstIndex(of: lead) {
            var arranged = order.filter { !members.contains($0) || $0 == lead }
            let pos = arranged.firstIndex(of: lead).map { $0 + 1 } ?? min(at, arranged.count)
            arranged.insert(contentsOf: members.dropFirst(), at: pos)
            for (n, id) in arranged.enumerated() { if let i = index(id) { photos[i].sortIndex = n } }
            sortMode = .custom
        }
    }

    /// Unlinks every photo of a room; each keeps its own copy of the edits.
    func separateRoom(_ group: String) {
        for i in photos.indices where photos[i].roomGroup == group {
            photos[i].roomGroup = nil
            photos[i].matchPlan = nil
        }
    }

    /// Edits made on any angle of a room apply to all its angles.
    func setOptions(_ id: PhotoItem.ID, _ new: EditOptions) {
        guard let i = index(id) else { return }
        guard let group = photos[i].roomGroup else { photos[i].options = new; return }
        for j in photos.indices where photos[j].roomGroup == group { photos[j].options = new }
    }

    /// The photos an action on `id` covers: the whole room if it is in one.
    func roomScope(_ id: PhotoItem.ID) -> [PhotoItem.ID] {
        guard let i = index(id), let group = photos[i].roomGroup else { return [id] }
        return roomMembers(group).map(\.id)
    }

    /// Enhance with AI for a whole room. With staging on, the lead is staged
    /// first, its new version selected, and the other angles then copy it.
    func enhanceRoom(_ group: String) {
        guard !apiKey.isEmpty else { showSetup = true; return }
        run(roomMembers(group).map(\.id))
    }

    func leaveRoomGroup(_ id: PhotoItem.ID) {
        guard let i = index(id), let group = photos[i].roomGroup else { return }
        photos[i].roomGroup = nil
        photos[i].matchPlan = nil
        dissolveIfAlone(group)
    }

    private func dissolveIfAlone(_ group: String) {
        let left = photos.indices.filter { photos[$0].roomGroup == group }
        if left.count == 1 {
            photos[left[0]].roomGroup = nil
            photos[left[0]].matchPlan = nil
        }
    }

    /// The lead's selected version, if it is staged: what the others copy.
    func stagedLeadVersion(_ group: String) -> EditVersion? {
        guard let lead = roomLead(group), lead.selectedIndex != nil,
              let v = lead.chosenVersion, v.staged else { return nil }
        return v
    }

    /// Writes down the lead's furniture and where it sits, then stages every
    /// other angle with exactly that.
    func matchStaging(_ group: String) {
        guard !apiKey.isEmpty else { showSetup = true; return }
        guard stagedLeadVersion(group) != nil else {
            alert = "Stage the first photo of this room and select the version you like. The other angles copy that one."
            return
        }
        let others = roomMembers(group).dropFirst().map(\.id)
        guard !others.isEmpty else { return }
        Task { if await prepareMatch(group, only: others) { requestRun(others) } }
    }

    /// Writes the plan from the lead's selected staged version (once per
    /// version) and gives it, with the lead's staging style, to `followers`.
    /// False if there is nothing to copy or the plan couldn't be written.
    private func prepareMatch(_ group: String, only followers: [PhotoItem.ID]) async -> Bool {
        guard let lead = roomLead(group), let version = stagedLeadVersion(group) else { return false }
        let leadID = lead.id
        var plan = lead.leadPlanSource == version.url ? lead.leadPlan : nil
        let key = apiKey, preferred = settings.describeModel
        planningRooms.insert(group)
        defer { planningRooms.remove(group) }
        if plan == nil {
            do {
                let url = version.url
                let (text, model) = try await Task.detached(priority: .userInitiated) { () -> (String, String) in
                    let img = ImageTools.scaled(try ImageTools.loadCI(url), longEdge: 1536)
                    let jpeg = try ImageTools.jpeg(img, quality: 0.85)
                    return try await PhotoDescriber(apiKey: key).stagingPlan(jpeg: jpeg, preferred: preferred)
                }.value
                if settings.describeModel != model { settings.describeModel = model }
                plan = text
                if let i = index(leadID) {
                    photos[i].leadPlan = text
                    photos[i].leadPlanSource = url
                }
            } catch {
                if (error as? OpenAIError)?.isOutOfCredit == true { creditNeeded = true }
                else { alert = "Couldn't read the staging in the first photo: \(error.localizedDescription)" }
                return false
            }
        }
        guard let plan, let lead = photos.first(where: { $0.id == leadID }) else { return false }
        for id in followers {
            guard let i = index(id) else { continue }
            photos[i].options.staging = lead.options.staging
            photos[i].options.stagingRequest = lead.options.stagingRequest
            photos[i].matchPlan = plan
        }
        return true
    }

    func autoDescribeIfNeeded(_ id: PhotoItem.ID) {
        guard autoDescribe, !apiKey.isEmpty, let i = index(id),
              photos[i].title.isEmpty || photos[i].infoByAI, !describing.contains(id) else { return }
        Task { await describeOne(id, reportErrors: false) }
    }

    private func describeOne(_ id: PhotoItem.ID, reportErrors: Bool) async {
        guard let i = index(id) else { return }
        let url = photos[i].url, kind = photos[i].options.kind
        let key = apiKey, preferred = settings.describeModel
        describing.insert(id)
        defer { describing.remove(id) }
        do {
            let (info, model) = try await Task.detached(priority: .userInitiated) { () -> (PhotoInfo, String) in
                let small = ImageTools.scaled(try ImageTools.loadCI(url), longEdge: 768)
                let jpeg = try ImageTools.jpeg(small, quality: 0.8)
                return try await PhotoDescriber(apiKey: key).describe(jpeg: jpeg, kind: kind, preferred: preferred)
            }.value
            if settings.describeModel != model { settings.describeModel = model }
            guard let j = index(id) else { return }
            photos[j].title = info.title
            photos[j].photoDescription = info.description
            photos[j].infoByAI = true
        } catch {
            if (error as? OpenAIError)?.isOutOfCredit == true { creditNeeded = true }
            else if reportErrors { alert = "Couldn't write a title for \(photos[i].name): \(error.localizedDescription)" }
        }
    }

    // MARK: Export

    /// Exports every approved photo in one go.
    func saveApproved() {
        let ids = saveIDs
        guard !ids.isEmpty else {
            alert = savesHighlighted
                ? "None of the highlighted photos has a version picked yet. Click the version you want in the strip above a photo, or click Select All to save the whole list."
                : "No versions selected in this listing. Open a photo and click the version you want in the strip above it."
            return
        }
        export(ids)
    }

    func export(_ ids: [PhotoItem.ID]) {
        let ready = photos.filter { ids.contains($0.id) && $0.chosenResult != nil }
        guard !ready.isEmpty else { alert = "Nothing to export yet. Edit some photos first."; return }
        // Hop off SwiftUI's action dispatch before touching NSOpenPanel; creating
        // one inside the update transaction deadlocks (see ImportPanel.run).
        DispatchQueue.main.async { [self] in
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.title = "Save Photos"
            let listingCount = Set(ready.map(\.listing)).count
            var message = "Choose the folder to save \(ready.count) photo\(ready.count == 1 ? "" : "s") in. Use New Folder to make one."
            if listingCount > 1 {
                message += " These photos are from \(listingCount) listings, so each listing gets its own subfolder."
            }
            panel.message = message
            panel.prompt = "Save Here"
            if let last = settings.lastSaveFolder,
               FileManager.default.fileExists(atPath: last.path) {
                panel.directoryURL = last
            } else {
                panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            }
            guard panel.runModal() == .OK, let folder = panel.url else { return }
            settings.lastSaveFolder = folder

            Task {
                let failures = await exportTo(folder, ids: ready.map(\.id))
                // Open the folder itself. Selecting it showed its parent, which
                // looked like the photos had gone somewhere else.
                NSWorkspace.shared.open(folder)
                if !failures.isEmpty { alert = "Could not export: \(failures.joined(separator: ", "))" }
            }
        }
    }

    /// The name part of a saved file: the title, or the original file name
    /// without a leading number ("02 - Kitchen" becomes "Kitchen"), since the
    /// save adds its own number.
    nonisolated static func fileTitle(_ p: PhotoItem) -> String {
        var t = p.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            t = p.name.replacingOccurrences(of: #"^\d+\s*[-_.]?\s*"#, with: "", options: .regularExpression)
            if t.isEmpty { t = p.name }
        }
        return t.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    /// "name.jpg", or "name (2).jpg" and so on if that file already exists.
    nonisolated static func unusedName(_ base: String, ext: String = "jpg", in dir: URL) -> String {
        var name = "\(base).\(ext)"
        var n = 2
        while FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path) {
            name = "\(base) (\(n)).\(ext)"
            n += 1
        }
        return name
    }

    /// Writes chosen versions plus edit-log.csv into `folder`. Photos spanning
    /// several listings land in one subfolder per listing. Returns names that failed.
    func exportTo(_ folder: URL, ids: [PhotoItem.ID]) async -> [String] {
        struct Job: Sendable {
            var base: String; var original: String; var version: EditVersion
            var approved: Bool; var listing: String
            var title: String; var description: String
            var fileName: String
        }
        // Saved in the order the list shows (the user's drag order by default),
        // numbered from 01 in that order.
        let shown = listingSections.flatMap(\.items).map(\.id)
        let rank = Dictionary(uniqueKeysWithValues: shown.enumerated().map { ($1, $0) })
        let ready = photos.filter { ids.contains($0.id) && $0.chosenVersion != nil }
            .sorted { (rank[$0.id] ?? Int.max) < (rank[$1.id] ?? Int.max) }
        let longEdge: Int? = 2048  // accepted by MLSs, keeps files small
        let addSuffix = settings.addDisclosureToFilename
        let jobs = ready.map {
            Job(base: Self.fileTitle($0), original: $0.url.lastPathComponent, version: $0.chosenVersion!,
                approved: $0.approved, listing: $0.listing, title: $0.title, description: $0.photoDescription,
                fileName: $0.name)
        }
        let numbered = numberedNames
        isRunning = true
        defer { isRunning = false }
        return await Task.detached(priority: .userInitiated) { () -> [String] in
            var failures: [String] = []
            let split = Set(jobs.map(\.listing)).count > 1
            for (listing, jobs) in Dictionary(grouping: jobs, by: \.listing).sorted(by: { $0.key < $1.key }) {
                var dir = folder
                if split {
                    let name = listing.isEmpty ? "Unsorted"
                        : listing.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                    dir = folder.appendingPathComponent(name, isDirectory: true)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                }
                var csv = "file,title,description,original,edits,digitally_altered,approved,structure_check,cost_usd\n"
                for (n, job) in jobs.enumerated() {
                    let v = job.version
                    let suffix = (v.altered && addSuffix) ? "-virtually-enhanced" : ""
                    // Never overwrite: a second save into the same folder, or
                    // moving one save's files next to another's, would make
                    // Finder replace (and trash) the earlier photos.
                    let base = numbered ? String(format: "%02d - %@", n + 1, job.base) : job.fileName
                    let name = Self.unusedName(base + suffix, in: dir)
                    do {
                        try ImageTools.export(v.url, to: dir.appendingPathComponent(name), longEdge: longEdge)
                        let edits = v.edits.joined(separator: "; ").replacingOccurrences(of: "\"", with: "'")
                        let check = v.structureScore.map { String(format: v.structureSuspect ? "REVIEW %.2f" : "ok %.2f", $0) } ?? ""
                        let q = { (t: String) in t.replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\n", with: " ") }
                        csv += "\"\(name)\",\"\(q(job.title))\",\"\(q(job.description))\",\"\(job.original)\",\"\(edits)\",\(v.altered ? "yes" : "no"),\(job.approved ? "yes" : "no"),\(check),\(String(format: "%.4f", v.cost))\n"
                    } catch {
                        failures.append(job.base)
                    }
                }
                let log = Self.unusedName("edit-log", ext: "csv", in: dir)
                try? csv.write(to: dir.appendingPathComponent(log), atomically: true, encoding: .utf8)
            }
            return failures
        }.value
    }
}
#endif
