import SwiftUI
import AppKit
import SigilCore

/// CI screenshot hooks (SIGIL_DEMO=1 + SIGIL_DEMO_SCREEN).
enum DemoMode {
    static var screen: String? {
        let env = ProcessInfo.processInfo.environment
        guard env["SIGIL_DEMO"] == "1" else { return nil }
        return env["SIGIL_DEMO_SCREEN"]
    }
}

// MARK: - Navigation model

enum SidebarItem: Hashable {
    case library(LibraryFilter)
    case templates
    case actions
}

// MARK: - Root

struct ContentView: View {
    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine
    @Environment(\.openSettings) private var openSettings
    @AppStorage("onboarded") private var onboarded: Bool = false

    @State private var nav: SidebarItem = .library(.all)
    @State private var path: [UUID] = []
    @State private var showRecorder: Bool = false
    @State private var presetAction: GestureAction? = nil
    @State private var showOnboarding: Bool = false
    @State private var pendingDelete: UUID? = nil
    @State private var dismissedSaveError: String? = nil

    private var alertMessage: String? {
        if let w = store.loadWarning { return w }
        if let e = store.saveError, e != dismissedSaveError { return e }
        return nil
    }

    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(get: { nav },
                set: { newValue in
                    if let n = newValue {
                        nav = n
                        path = []
                    }
                })
    }

    private var filterBinding: Binding<LibraryFilter> {
        Binding(get: {
                    if case .library(let f) = nav { return f }
                    return .all
                },
                set: { nav = .library($0) })
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: sidebarSelection)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            detailColumn
        }
        .background(Theme.bg)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                PowerPill()
                Button {
                    showRecorder = true
                } label: {
                    Label("New Gesture", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
                .help("Draw a new gesture (⌘N)")
            }
        }
        .onChange(of: store.saveError) { _, newValue in
            // A successful save clears the error; let the same failure alert again later.
            if newValue == nil { dismissedSaveError = nil }
        }
        .sheet(isPresented: $showRecorder, onDismiss: { presetAction = nil }) {
            RecorderSheet(existingID: nil,
                          demo: DemoMode.screen == "recorder",
                          presetAction: presetAction,
                          onCreated: { id in showCreated(id) })
                .environmentObject(store)
                .environmentObject(engine)
        }
        .sheet(isPresented: $showOnboarding, onDismiss: { onboarded = true }) {
            OnboardingView(onFinish: {
                onboarded = true
                showOnboarding = false
            })
            .environmentObject(store)
            .environmentObject(engine)
        }
        .confirmationDialog("Delete this gesture?",
                            isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Gesture", role: .destructive) {
                if let id = pendingDelete { performDelete(id) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Its samples and action are removed. This can’t be undone.")
        }
        .alert("Sigil",
               isPresented: Binding(get: { alertMessage != nil },
                                    set: { newValue in
                                        if !newValue {
                                            if store.loadWarning != nil { store.loadWarning = nil }
                                            else { dismissedSaveError = store.saveError }
                                        }
                                    }),
               actions: { Button("OK", role: .cancel) {} },
               message: { Text(alertMessage ?? "") })
        .onAppear { onFirstAppear() }
    }

    // MARK: Detail

    @ViewBuilder
    private var detailColumn: some View {
        switch nav {
        case .templates:
            TemplatesView()
        case .actions:
            ActionLibraryView(onCreate: { entry in
                presetAction = ContentView.draftAction(for: entry)
                showRecorder = true
            }, onOpenGesture: { id in
                nav = .library(.all)
                path = [id]
            })
        case .library:
            NavigationStack(path: $path) {
                LibraryView(filter: filterBinding,
                            onOpen: { id in path = [id] },
                            onNew: { showRecorder = true },
                            onTemplates: { nav = .templates; path = [] },
                            onDelete: { id in pendingDelete = id })
                    .navigationDestination(for: UUID.self) { id in
                        destination(id)
                    }
            }
        }
    }

    @ViewBuilder
    private func destination(_ id: UUID) -> some View {
        if store.gesture(id) != nil {
            GestureDetailView(id: id,
                              autoOpenPicker: DemoMode.screen == "picker",
                              onDelete: { performDelete(id) })   // detail view already confirmed
                .id(id)
        } else {
            Color.clear
        }
    }

    // MARK: Actions

    /// The action a new gesture starts with when created from the Action Library.
    /// Entries that need a detail start as an incomplete draft the recorder asks to finish.
    static func draftAction(for entry: CatalogEntry) -> GestureAction {
        switch entry.kind {
        case .fixed(let a): return a
        case .chooseAppToOpen: return .openApp(path: "", name: "")
        case .chooseAppToQuit: return .quitApp(bundleID: "", name: "")
        case .enterURL: return .openURL("")
        case .chooseFile: return .openFile(path: "")
        case .chooseShortcut: return .shortcut(name: "")
        case .recordKeys: return .keystroke(keyCode: 0, modifiers: 0, display: "")
        }
    }

    private func showCreated(_ id: UUID) {
        if case .library = nav {} else { nav = .library(.all) }
        path = [id]
    }

    private func performDelete(_ id: UUID) {
        withAnimation(Theme.spring) {
            path = []
            store.delete(id)
        }
    }

    private func onFirstAppear() {
        guard let screen = DemoMode.screen else {
            if store.gestures.isEmpty && !onboarded { showOnboarding = true }
            return
        }
        DemoSeed.apply(store)
        switch screen {
        case "recorder":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showRecorder = true }
        case "picker":
            if let first = store.gestures.first { path = [first.id] }
        case "templates":
            nav = .templates
        case "actions":
            nav = .actions
        case "onboarding":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showOnboarding = true }
        case "settings":
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
        default:
            break
        }
    }
}

// MARK: - Power toggle

struct PowerPill: View {
    @AppStorage("enabled") private var enabled: Bool = true

    var body: some View {
        Toggle("Gestures On", isOn: $enabled)
            .toggleStyle(.switch)
            .controlSize(.small)
            .help(enabled ? "Gestures are on — switch off to pause" : "Gestures are paused — switch on to resume")
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @EnvironmentObject var store: GestureStore
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Section("Library") {
                row("All Gestures", symbol: "square.grid.2x2", color: Color(nsColor: .systemBlue), count: store.gestures.count)
                    .tag(SidebarItem.library(.all))
                row("Everywhere", symbol: "globe", color: Color(nsColor: .systemTeal), count: store.gestures.filter { $0.isGlobal }.count)
                    .tag(SidebarItem.library(.everywhere))
                ForEach(scopedBundleIDs(store.gestures), id: \.self) { b in
                    appRow(b)
                        .tag(SidebarItem.library(.app(b)))
                }
            }
            Section("Discover") {
                row("Templates", symbol: "sparkles", color: Color(nsColor: .systemOrange), count: nil)
                    .tag(SidebarItem.templates)
                row("Action Library", symbol: "books.vertical", color: Color(nsColor: .systemPurple), count: nil)
                    .tag(SidebarItem.actions)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusCard()
        }
    }

    private func row(_ title: String, symbol: String, color: Color, count: Int?) -> some View {
        HStack(spacing: 9) {
            IconTile(symbol: symbol, color: color, size: 20)
            Text(title)
            Spacer(minLength: 4)
            countText(count)
        }
        .accessibilityElement(children: .combine)
    }

    private func appRow(_ bundleID: String) -> some View {
        let n: Int = store.gestures.filter { $0.scope.contains(bundleID) }.count
        return HStack(spacing: 9) {
            Group {
                if let img = appIcon(bundleID: bundleID) {
                    Image(nsImage: img).resizable().interpolation(.high)
                } else {
                    Image(systemName: "app.dashed").resizable().scaledToFit().padding(2)
                }
            }
            .frame(width: 20, height: 20)
            Text(appName(bundleID: bundleID)).lineLimit(1)
            Spacer(minLength: 4)
            countText(n)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func countText(_ n: Int?) -> some View {
        if let n = n {
            Text("\(n)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Theme.tertiary)
        }
    }
}

// MARK: - Status card

struct StatusCard: View {
    @EnvironmentObject var engine: DrawingEngine
    @AppStorage("enabled") private var enabled: Bool = true
    @AppStorage("practice") private var practice: Bool = false
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue

    private var statusColor: Color {
        if !engine.trackpadAvailable { return Color.red }
        if !enabled { return Theme.tertiary }
        return Color.green
    }

    private var statusTitle: String {
        if !engine.trackpadAvailable { return "Trackpad unavailable" }
        if !enabled { return "Paused" }
        return practice ? "Practice mode" : "Listening"
    }

    private var statusDetail: String {
        if !engine.trackpadAvailable { return "No built-in trackpad found" }
        if !enabled { return "Gestures are switched off" }
        return "hold \(Theme.trigger(triggerRaw).symbol) and draw"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title on one line, detail underneath — the sidebar is narrow.
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
                VStack(alignment: .leading, spacing: 1) {
                    Text(statusTitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text(statusDetail)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 0)
            }
            Toggle("Practice", isOn: $practice)
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Recognise and show gestures without running their actions")
        }
        .font(.subheadline)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .animation(Theme.spring, value: enabled)
    }
}

// MARK: - Empty state

struct SquiggleShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0.10, 0.72))
        path.addCurve(to: p(0.42, 0.30), control1: p(0.14, 0.30), control2: p(0.30, 0.18))
        path.addCurve(to: p(0.60, 0.78), control1: p(0.54, 0.42), control2: p(0.46, 0.80))
        path.addCurve(to: p(0.90, 0.28), control1: p(0.74, 0.76), control2: p(0.74, 0.30))
        return path
    }
}

struct EmptyStateView: View {
    var onNew: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panel)
                SquiggleShape()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .padding(20)
            }
            .frame(width: 280, height: 170)

            VStack(spacing: 6) {
                Text("Draw it. Run it.")
                    .font(.title.weight(.semibold))
                Text("Hold a key, sketch a shape on your trackpad, and Sigil runs the action you picked.")
                    .font(.body)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            Button(action: onNew) {
                Label("New Gesture", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .help("Draw your first gesture (⌘N)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
