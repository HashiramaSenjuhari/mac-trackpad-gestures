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

struct ContentView: View {
    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine

    @State private var selection: UUID? = nil
    @State private var showRecorder: Bool = false
    @State private var pendingDelete: UUID? = nil
    @State private var dismissedSaveError: String? = nil

    private var alertMessage: String? {
        if let w = store.loadWarning { return w }
        if let e = store.saveError, e != dismissedSaveError { return e }
        return nil
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selection,
                        onDelete: { id in pendingDelete = id },
                        onNew: { showRecorder = true })
                .navigationSplitViewColumnWidth(min: 250, ideal: 290, max: 360)
        } detail: {
            detailContent
        }
        .background(Theme.bg)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showRecorder = true
                } label: {
                    Label("New Gesture", systemImage: "plus")
                }
                .keyboardShortcut("n", modifiers: .command)
                .help("Draw a new gesture (⌘N)")
            }
        }
        .sheet(isPresented: $showRecorder) {
            RecorderSheet(existingID: nil,
                          demo: DemoMode.screen == "recorder",
                          onCreated: { id in selection = id })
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

    @ViewBuilder
    private var detailContent: some View {
        if let id = selection, store.gesture(id) != nil {
            GestureDetailView(id: id,
                              autoOpenPicker: DemoMode.screen == "picker",
                              onDelete: { pendingDelete = id })
                .id(id)
        } else if store.gestures.isEmpty {
            EmptyStateView(onNew: { showRecorder = true })
        } else {
            VStack(spacing: 10) {
                Image(systemName: "scribble.variable")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.tertiary)
                Text("Select a gesture")
                    .font(Theme.rounded(17, .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func performDelete(_ id: UUID) {
        let ids = store.gestures.map { $0.id }
        let idx = ids.firstIndex(of: id) ?? 0
        withAnimation(Theme.spring) {
            store.delete(id)
            let remaining = store.gestures
            if remaining.isEmpty {
                selection = nil
            } else {
                selection = remaining[min(idx, remaining.count - 1)].id
            }
        }
    }

    private func onFirstAppear() {
        if selection == nil || (selection != nil && store.gesture(selection!) == nil) {
            selection = store.gestures.first?.id
        }
        if DemoMode.screen == "recorder" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showRecorder = true }
        }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @EnvironmentObject var store: GestureStore
    @Binding var selection: UUID?
    var onDelete: (UUID) -> Void
    var onNew: () -> Void

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(store.gestures) { g in
                    GestureRow(gesture: g)
                        .tag(g.id)
                        .contextMenu { rowMenu(g) }
                }
                .onMove { from, to in store.move(from: from, to: to) }
            } header: {
                Text("Gestures")
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.sidebar)
        .onDeleteCommand {
            if let s = selection { onDelete(s) }
        }
        .overlay {
            if store.gestures.isEmpty {
                VStack(spacing: 8) {
                    Text("No gestures yet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                    Button("New Gesture", action: onNew)
                        .buttonStyle(SigilButtonStyle())
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusCard()
        }
    }

    @ViewBuilder
    private func rowMenu(_ g: Gesture) -> some View {
        Button(g.enabled ? "Disable" : "Enable") {
            var n = g
            n.enabled.toggle()
            store.update(n)
        }
        Divider()
        Button("Delete…", role: .destructive) { onDelete(g.id) }
    }
}

struct GestureRow: View {
    let gesture: Gesture

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accentSoft(gesture.hue))
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.accent(gesture.hue).opacity(0.25), lineWidth: 1)
                GlyphView(drawing: gesture.samples.last ?? [], hue: gesture.hue, lineWidth: 2.4, glow: 0.4)
                    .padding(3)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    if gesture.action.isIncomplete || gesture.action == GestureAction.none {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
                    }
                    Text(gesture.action.title)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if !gesture.enabled {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(Theme.tertiary)
                    .help("Paused")
                    .accessibilityLabel("Paused")
            }
        }
        .padding(.vertical, 3)
        .opacity(gesture.enabled ? 1 : 0.55)
        .accessibilityElement(children: .combine)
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
