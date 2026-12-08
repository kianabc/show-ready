#if os(macOS)
import SwiftUI
import AppKit

struct ShowreadyApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var updates = UpdateController()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Needed when launched with `swift run` instead of as a bundled .app.
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async { NSApp.activate() }
    }

    var body: some Scene {
        // One main window. A WindowGroup let the window close for good: clicking
        // the Dock icon afterwards activated the app with no window at all.
        Window("Rocco Show Ready", id: "main") {
            ContentView()
                .environmentObject(store)
                .modifier(RememberOpenWindow())
                .frame(minWidth: 1100, minHeight: 700)
                .onAppear { updates.start() }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Import Photos…") { ImportPanel.run(store) }
                    .keyboardShortcut("o")
            }
        }

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(updates)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// SwiftUI's openWindow action, captured from the window when it first
    /// appears, so the window can be rebuilt after it was closed.
    @MainActor static var openMainWindow: (() -> Void)?

    /// Closing the window keeps the app running, like other Mac apps.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Dock icon clicked with no window on screen: bring the main window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        if let window = sender.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            AppDelegate.openMainWindow?()
        }
        return true
    }
}

private struct RememberOpenWindow: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    func body(content: Content) -> some View {
        content.onAppear {
            let open = openWindow
            AppDelegate.openMainWindow = { open(id: "main") }
        }
    }
}

enum ImportPanel {
    @MainActor static func run(_ store: AppStore) {
        // Hop off SwiftUI's action dispatch first. NSOpenPanel spins a nested run
        // loop even during init, which deadlocks inside a SwiftUI update
        // transaction and freezes the whole app (seen on macOS 26).
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = true
            panel.canChooseDirectories = true
            panel.allowedContentTypes = ImageTools.supportedTypes
            panel.prompt = "Import"
            if panel.runModal() == .OK { store.importURLs(panel.urls) }
        }
    }
}
#endif
