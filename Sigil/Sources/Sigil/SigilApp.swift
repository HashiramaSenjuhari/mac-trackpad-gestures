import SwiftUI
import AppKit
import SigilCore

@main
struct SigilApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = GestureStore.shared
    @StateObject private var engine = DrawingEngine.shared

    var body: some Scene {
        Window("Sigil", id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(engine)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1000, height: 660)

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(engine)
        }

        MenuBarExtra("Sigil", systemImage: "scribble.variable") {
            MenuBarContent()
                .environmentObject(store)
                .environmentObject(engine)
        }
    }
}

// MARK: - Menu bar

struct MenuBarContent: View {
    @EnvironmentObject var engine: DrawingEngine
    @Environment(\.openWindow) private var openWindow
    @AppStorage("enabled") private var enabled: Bool = true
    @AppStorage("practice") private var practice: Bool = false

    var body: some View {
        Toggle("Gestures On", isOn: $enabled)
        Toggle("Practice Mode", isOn: $practice)

        if !engine.history.isEmpty {
            Divider()
            Text("Recent")
            ForEach(engine.history) { item in
                Text(historyTitle(item))
            }
        }

        Divider()
        Button("Open Sigil…") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main")
        }
        SettingsLink {
            Text("Settings…")
        }
        .keyboardShortcut(",", modifiers: .command)
        Divider()
        Button("Quit Sigil") { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }

    private func historyTitle(_ item: HistoryItem) -> String {
        item.practice ? "✓ \(item.name) (practice)" : "✓ \(item.name)"
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppAppearance.apply(AppAppearance.current)
        NSApp.setActivationPolicy(Prefs.showInDock ? .regular : .accessory)
        DrawingEngine.shared.start()
        runDemoHooks()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        DrawingEngine.shared.restorePointer()
        GestureStore.shared.flush()
    }

    // MARK: Demo (CI screenshots)

    private func runDemoHooks() {
        guard let screen = DemoMode.screen else { return }
        switch screen {
        case "overlay":
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let first = GestureStore.shared.gestures.first
                let result = DrawResult.matched(id: first?.id ?? UUID(),
                                                name: first?.name ?? "T",
                                                confidence: 0.93,
                                                practice: true)
                DrawingEngine.shared.debugShow(ink: DemoData.sampleInk("T"), result: result, overlay: true)
            }
        default:
            // "main", "library", "templates", "onboarding", "actions", "recorder", "picker"
            // and "settings" are driven by ContentView (settings via @Environment(\.openSettings)).
            break
        }
    }
}

// MARK: - Demo data (CI screenshots only; never touches the real store)

enum DemoSeed {
    /// Fills the (temporary) demo store so the Library grid looks full and the
    /// per-app filter chips show up.
    static func apply(_ store: GestureStore) {
        // Freshen usage times of the built-in demo gestures.
        for (i, g) in store.gestures.enumerated() {
            var n = g
            n.lastUsed = Date().addingTimeInterval(-Double(i + 1) * 3_000 - 600)
            if n.name == "B", n.scope.isEmpty { n.scope = ["com.apple.Safari"] }
            store.update(n)
        }
        let have = Set(store.gestures.map { $0.name })
        for (i, t) in StarterTemplates.all.enumerated() where !have.contains(t.name) {
            var g = t.makeGesture()
            g.useCount = 3 + i * 5
            g.lastUsed = Date().addingTimeInterval(-Double(i + 1) * 5_400)
            switch t.id {
            case "z": g.scope = ["com.apple.Safari", "com.apple.finder"]
            case "l": g.scope = ["com.apple.finder"]
            case "s": g.scope = ["com.apple.Safari"]
            case "triangle": g.enabled = false
            default: break
            }
            store.add(g)
        }
    }
}


// MARK: - Appearance

/// System (follow macOS), Light or Dark. Defaults to Dark, the look the user asked for;
/// "System" behaves like any first-party Mac app.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    static var current: AppAppearance {
        AppAppearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .dark
    }
    static func apply(_ a: AppAppearance) {
        switch a {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
