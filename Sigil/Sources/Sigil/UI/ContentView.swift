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

// MARK: - Power pill

struct PowerPill: View {
    @AppStorage("enabled") private var enabled: Bool = true
    @State private var hovering = false

    private var tint: Color {
        enabled ? Color(red: 0.35, green: 0.85, blue: 0.55) : Color.white.opacity(0.45)
    }

    var body: some View {
        Button {
            withAnimation(Theme.spring) { enabled.toggle() }
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(tint)
                    .frame(width: 8, height: 8)
                    .shadow(color: tint.opacity(enabled ? 0.9 : 0), radius: 4)
                Text(enabled ? "Active" : "Paused")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .frame(minWidth: 42, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(enabled ? tint.opacity(hovering ? 0.26 : 0.16)
                                               : Color.white.opacity(hovering ? 0.14 : 0.08)))
            .overlay(Capsule().strokeBorder(enabled ? tint.opacity(0.4) : Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(enabled ? "Gestures are on — click to pause" : "Gestures are paused — click to resume")
        .accessibilityLabel("Gestures")
        .accessibilityValue(enabled ? "Active" : "Paused")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @EnvironmentObject var store: GestureStore
    @Binding var selection: SidebarItem?

    var body: some View {
        List(selection: $selection) {
            Section("Library") {
                row("All Gestures", symbol: "square.grid.2x2", count: store.gestures.count)
                    .tag(SidebarItem.library(.all))
                row("Everywhere", symbol: "globe", count: store.gestures.filter { $0.isGlobal }.count)
                    .tag(SidebarItem.library(.everywhere))
                ForEach(scopedBundleIDs(store.gestures), id: \.self) { b in
                    appRow(b)
                        .tag(SidebarItem.library(.app(b)))
                }
            }
            Section("Discover") {
                row("Templates", symbol: "wand.and.stars", count: nil)
                    .tag(SidebarItem.templates)
                row("Action Library", symbol: "square.stack.3d.up", count: nil)
                    .tag(SidebarItem.actions)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusCard()
        }
    }

    private func row(_ title: String, symbol: String, count: Int?) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 18)
            Text(title).font(.system(size: 13))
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
            .frame(width: 18, height: 18)
            Text(appName(bundleID: bundleID)).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 4)
            countText(n)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func countText(_ n: Int?) -> some View {
        if let n = n {
            Text("\(n)")
                .font(.system(size: 11, weight: .medium))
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
        if !engine.trackpadAvailable { return Color(red: 1.0, green: 0.45, blue: 0.40) }
        if !enabled { return Color.white.opacity(0.35) }
        return Color(red: 0.35, green: 0.85, blue: 0.55)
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
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                PulsingDot(color: statusColor, pulsing: enabled && engine.trackpadAvailable)
                VStack(alignment: .leading, spacing: 1) {
                    Text(statusTitle)
                        .font(.system(size: 13, weight: .semibold))
                    Text(statusDetail)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
            }
            Divider().overlay(Theme.hairline)
            Toggle("Gestures On", isOn: $enabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Turn gesture recognition on or off")
            Toggle("Practice", isOn: $practice)
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Recognise and show gestures without running their actions")
        }
        .font(.system(size: 12))
        .padding(12)
        .sigilCard(radius: 14, fill: Theme.panel)
        .padding(10)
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
    @State private var progress: CGFloat = 0.02

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Theme.panel)
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
                DottedGrid()
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                SquiggleShape()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.accent(0.58), style: StrokeStyle(lineWidth: 12, lineCap: .round, lineJoin: .round))
                    .blur(radius: 12)
                    .opacity(0.8)
                SquiggleShape()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.gradient(0.58), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                SquiggleShape()
                    .trim(from: 0, to: progress)
                    .stroke(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 320, height: 200)
            .shadow(color: Theme.accent(0.58).opacity(0.12), radius: 30)

            VStack(spacing: 6) {
                Text("Draw it. Run it.")
                    .font(Theme.rounded(30))
                Text("Hold a key, sketch a shape on your trackpad, and Sigil runs the action you picked.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            Button(action: onNew) {
                Label("New Gesture", systemImage: "plus")
            }
            .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(0.58)))
            .keyboardShortcut(.defaultAction)
            .help("Draw your first gesture (⌘N)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                progress = 1
            }
        }
    }
}
