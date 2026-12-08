#if os(macOS)
import SwiftUI
import ShowreadyCore

/// Before/after viewer with a draggable divider, plus a brush to mark objects to remove.
struct CompareView: View {
    @EnvironmentObject var store: AppStore
    @Binding var photo: PhotoItem

    enum Mode: String, CaseIterable, Identifiable {
        case compare = "Before / After", original = "Original", edited = "Edited", mark = "Mark objects"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .compare
    /// Where the before/after divider sits. Kept across photos and launches,
    /// so it stays wherever the user last left it.
    @AppStorage("compareSplit") private var split: Double = 0.5
    @State private var original: NSImage?
    @State private var edited: NSImage?
    @State private var brush: CGFloat = 0.025
    @State private var currentStroke: [CGPoint] = []
    @State private var keyMonitor: Any?
    @State private var confirmDeleteVersion = false
    @State private var change = ""

    var body: some View {
        VStack(spacing: 0) {
            controls.padding(10)
            if !photo.results.isEmpty {
                VersionStrip(photo: $photo).padding(.horizontal, 10).padding(.bottom, 8)
            }
            PhotoInfoFields(photo: $photo).padding(.horizontal, 12).padding(.bottom, 10)
            Divider()
            GeometryReader { geo in
                let rect = fittedRect(in: geo.size)
                ZStack(alignment: .topLeading) {
                    Color(nsColor: .underPageBackgroundColor)
                    if let original {
                        Image(nsImage: showEditedOnly ? (edited ?? original) : original)
                            .resizable()
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                    if mode == .compare, let edited {
                        Image(nsImage: edited)
                            .resizable()
                            .frame(width: rect.width, height: rect.height)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: rect.width * split)
                            }
                            .offset(x: rect.minX, y: rect.minY)
                        divider(rect)
                    }
                    if mode == .mark { maskOverlay(rect) }
                    if photo.status == .working {
                        ProgressView("Editing with AI…")
                            .padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    }
                }
                .contentShape(Rectangle())
                .gesture(mode == .mark ? paintGesture(rect) : nil)
                .overlay(alignment: .bottom) {
                    if photo.viewedVersion != nil && mode != .mark {
                        changeBar
                            .frame(maxWidth: min(640, max(rect.width - 32, 280)))
                            .padding(.bottom, max(geo.size.height - rect.maxY, 0) + 16)
                    }
                }
            }
            if photo.viewedVersion?.structureSuspect == true {
                Label("This version looks structurally different from the original. The AI may have redrawn parts of the building — compare carefully and re-run or discard it.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).font(.callout).padding(8)
                    .frame(maxWidth: .infinity).background(.orange.opacity(0.1))
            }
            if case .failed(let msg) = photo.status {
                Text(msg).foregroundStyle(.red).font(.callout).padding(8)
                    .frame(maxWidth: .infinity).background(.red.opacity(0.08))
            }
        }
        .task(id: photo.url) { original = await load(photo.url) }
        .task(id: photo.viewedVersion?.url) {
            edited = nil
            if let r = photo.viewedVersion?.url { edited = await load(r) }
            if edited != nil && mode == .original { mode = .compare }
        }
        .onAppear { installKeyMonitor() }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
            // Leaving the photo counts as having seen its new versions.
            if photo.firstNew != nil { photo.firstNew = nil }
        }
    }

    /// Left/right arrows browse versions (without changing the selection),
    /// up/down move through the photo list, and A selects or unselects the
    /// version on screen — unless the user is typing in a text field.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty,
                  !(NSApp.keyWindow?.firstResponder is NSTextView)
            else { return event }
            switch event.keyCode {
            case 123 where photo.results.count > 1: stepVersion(-1); return nil   // left arrow
            case 124 where photo.results.count > 1: stepVersion(1); return nil    // right arrow
            case 126: store.stepSelection(-1); return nil                         // up arrow
            case 125: store.stepSelection(1); return nil                          // down arrow
            case 51:                                                              // delete
                store.requestRemove(Array(store.selection))
                return nil
            default:
                if event.charactersIgnoringModifiers?.lowercased() == "a", photo.viewedVersion != nil {
                    photo.toggleSelection(photo.viewing)
                    return nil
                }
                return event
            }
        }
    }

    private func stepVersion(_ delta: Int) {
        photo.viewing = min(max(photo.viewing + delta, 0), photo.results.count - 1)
    }

    private var showEditedOnly: Bool { mode == .edited }

    /// Floats over the photo: one change to the version on screen, starting
    /// from it as it is. The result becomes a new version.
    private var changeBar: some View {
        let n = photo.viewing + 1
        let empty = change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let submit = {
            guard !empty, !store.isRunning else { return }
            store.revise(photo.id, version: photo.viewing, request: change)
            change = ""
        }
        return HStack(alignment: .bottom, spacing: 8) {
            Image(systemName: "wand.and.sparkles")
                .foregroundStyle(.secondary)
                .padding(.bottom, 5)
            TextField("", text: $change,
                      prompt: Text("Change version \(n)… e.g. add a sofa facing the TV"), axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .padding(.vertical, 5)
                .onSubmit(submit)
            Button(action: submit) {
                Text("Change").fontWeight(.semibold).padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(empty || store.isRunning)
            .help("Starts from version \(n) as it is and makes only this change. About \(store.estimate(for: photo).dollars.dollarString). The result is added as a new version.")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
    }

    private var controls: some View {
        HStack {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 440)

            if mode == .mark {
                Picker("", selection: $photo.changeOnlyMarked) {
                    Text("Remove objects").tag(false)
                    Text("Change only this area").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .help("Remove objects: the AI erases what you paint. Change only this area: the AI does what you wrote in Tell the AI, only where you paint; the rest of the photo stays exactly as it is.")
                Slider(value: $brush, in: 0.005...0.08) { Text("Brush") }.frame(width: 140)
                Button("Clear") { photo.maskStrokes.removeAll() }
                    .disabled(photo.maskStrokes.isEmpty)
            }
            Spacer()
            if photo.viewedVersion != nil {
                Button { confirmDeleteVersion = true } label: { Image(systemName: "trash") }
                    .help("Delete the version on screen")
                    .confirmationDialog(
                        "Delete version \(photo.viewing + 1) of \(photo.name)?",
                        isPresented: $confirmDeleteVersion
                    ) {
                        Button("Delete Version", role: .destructive) {
                            store.deleteVersion(photo.id, at: photo.viewing)
                        }
                    } message: {
                        Text("The edited file is deleted. The original photo is not touched.")
                    }
            }
            Text("\(photo.size.width)×\(photo.size.height)").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func divider(_ rect: CGRect) -> some View {
        let x = rect.minX + rect.width * split
        return ZStack {
            Rectangle().fill(.white).frame(width: 2, height: rect.height).shadow(radius: 2)
            Circle().fill(.white).frame(width: 28, height: 28).shadow(radius: 2)
                .overlay(Image(systemName: "arrow.left.and.right").font(.caption.bold()).foregroundStyle(.black))
        }
        .position(x: x, y: rect.midY)
        .gesture(DragGesture().onChanged { v in
            split = min(max((v.location.x - rect.minX) / rect.width, 0), 1)
        })
        .overlay(alignment: .topLeading) {
            HStack {
                cornerLabel("Edited")
                Spacer()
                cornerLabel("Original")
            }
            .frame(width: rect.width - 20)
            .position(x: rect.midX, y: rect.minY + 20)
        }
    }

    private func cornerLabel(_ s: String) -> some View {
        Text(s).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
            .background(.black.opacity(0.55), in: Capsule()).foregroundStyle(.white)
    }

    private func maskOverlay(_ rect: CGRect) -> some View {
        Canvas { ctx, _ in
            let all = photo.maskStrokes + (currentStroke.isEmpty ? [] : [MaskStroke(points: currentStroke, radius: brush)])
            for s in all {
                var path = Path()
                let pts = s.points.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
                guard let first = pts.first else { continue }
                path.move(to: first)
                if pts.count == 1 { path.addLine(to: CGPoint(x: first.x + 0.1, y: first.y)) }
                for p in pts.dropFirst() { path.addLine(to: p) }
                ctx.stroke(path, with: .color(.red.opacity(0.45)),
                           style: StrokeStyle(lineWidth: s.radius * 2 * rect.width, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
        .overlay(alignment: .bottom) {
            Text("Paint over things to remove, then run the edit. Only painted areas are changed for removal.")
                .font(.caption).padding(6).background(.regularMaterial, in: Capsule()).padding(10)
        }
    }

    private func paintGesture(_ rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                let p = CGPoint(x: (v.location.x - rect.minX) / rect.width, y: (v.location.y - rect.minY) / rect.height)
                guard (0...1).contains(p.x), (0...1).contains(p.y) else { return }
                currentStroke.append(p)
            }
            .onEnded { _ in
                if !currentStroke.isEmpty { photo.maskStrokes.append(MaskStroke(points: currentStroke, radius: brush)) }
                currentStroke = []
            }
    }

    private func fittedRect(in container: CGSize) -> CGRect {
        let pad: CGFloat = 16
        let w = container.width - pad * 2, h = container.height - pad * 2
        let aspect = photo.size.aspect
        var fw = w, fh = w / aspect
        if fh > h { fh = h; fw = h * aspect }
        return CGRect(x: (container.width - fw) / 2, y: (container.height - fh) / 2, width: max(fw, 1), height: max(fh, 1))
    }

    private func load(_ url: URL) async -> NSImage? {
        await Task.detached(priority: .userInitiated) { ImageTools.thumbnail(url, maxEdge: 2400) }.value
    }
}
/// Every edited version of a photo as a thumbnail above the image. The
/// selected one (the version that gets saved) has a green frame and a check;
/// clicking a version selects and shows it, clicking the selected one again
/// unselects it so the photo is left out of saves.
/// Title and description for the photo, above it. Typing makes them the
/// user's; the AI fills them in only when empty (or when asked).
struct PhotoInfoFields: View {
    @EnvironmentObject var store: AppStore
    @Binding var photo: PhotoItem

    var body: some View {
        let busy = store.describing.contains(photo.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("Title", text: Binding(
                    get: { photo.title },
                    set: { photo.title = $0; photo.infoByAI = false }),
                    prompt: Text(busy ? "Writing a title…" : "Title, e.g. Kitchen"))
                    .textFieldStyle(.plain)
                    .font(.title3.weight(.semibold))
                if busy { ProgressView().controlSize(.small) }
            }
            TextField("Description", text: Binding(
                get: { photo.photoDescription },
                set: { photo.photoDescription = $0; photo.infoByAI = false }),
                prompt: Text("Description of what's in the photo"),
                axis: .vertical)
                .textFieldStyle(.plain)
                .foregroundStyle(.secondary)
                .lineLimit(1...3)
        }
    }
}

struct VersionStrip: View {
    @Binding var photo: PhotoItem
    @State private var thumbs: [URL: NSImage] = [:]

    var body: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(photo.results.indices, id: \.self) { i in
                        tile(i)
                    }
                }
                .padding(.vertical, 3)
            }
            Spacer(minLength: 0)
            status
        }
        .task(id: photo.results.map(\.url)) {
            for url in photo.results.map(\.url) where thumbs[url] == nil {
                thumbs[url] = await Task.detached(priority: .utility) {
                    ImageTools.thumbnail(url, maxEdge: 240)
                }.value
            }
        }
    }

    private var status: some View {
        Group {
            if let sel = photo.selectedIndex {
                Label("Saving version \(sel + 1)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label("No version selected — this photo won't be saved", systemImage: "circle.dashed")
                    .foregroundStyle(.orange)
            }
        }
        .font(.callout)
        .fixedSize()
    }

    private func tile(_ i: Int) -> some View {
        let v = photo.results[i]
        let selected = photo.selectedIndex == i
        let onScreen = photo.viewing == i
        return Button { photo.toggleSelection(i) } label: {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let img = thumbs[v.url] {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Color.secondary.opacity(0.15)
                    }
                }
                .frame(width: 96, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .opacity(selected || photo.selectedIndex == nil ? 1 : 0.7)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3).foregroundStyle(.white, .green)
                        .padding(3)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(selected ? Color.green : (onScreen ? Color.accentColor : Color.secondary.opacity(0.3)),
                                  lineWidth: selected || onScreen ? 3 : 1)
            )
            .overlay(alignment: .topLeading) {
                if photo.isNew(i) {
                    Text("NEW").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color.blue, in: Capsule())
                        .padding(4)
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text("v\(i + 1)\(v.structureSuspect ? " ⚠" : "")")
                    .font(.caption2.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(4)
            }
        }
        .buttonStyle(.plain)
        .help((selected ? "Selected for saving. Click to unselect."
                        : "Click to select this version for saving")
              + (v.requestedAt.map { "\nEdited \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""))
    }
}
#endif
