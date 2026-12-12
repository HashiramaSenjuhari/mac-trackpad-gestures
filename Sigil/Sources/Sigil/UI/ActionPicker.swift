import SwiftUI
import AppKit
import SigilCore

// MARK: - Helpers

enum PickerLogic {
    static func entryID(for action: GestureAction) -> String? {
        switch action {
        case .none: return nil
        case .system(let s): return "system.\(s.rawValue)"
        case .openApp: return "openApp"
        case .quitApp: return "quitApp"
        case .openURL: return "openURL"
        case .openFile: return "openFile"
        case .shortcut: return "shortcut"
        case .keystroke: return "keystroke"
        }
    }

    static func entry(id: String) -> CatalogEntry? {
        ActionCatalog.entries.first { $0.id == id }
    }

    static func isParameterised(_ e: CatalogEntry) -> Bool {
        if case .fixed = e.kind { return false }
        return true
    }

    /// Empty action of the entry's kind, so Create/Choose stay disabled until it is filled in.
    static func placeholder(for e: CatalogEntry) -> GestureAction? {
        switch e.kind {
        case .fixed(let a): return a
        case .chooseAppToOpen: return GestureAction.openApp(path: "", name: "")
        case .chooseAppToQuit: return GestureAction.quitApp(bundleID: "", name: "")
        case .enterURL: return GestureAction.openURL("")
        case .chooseFile: return GestureAction.openFile(path: "")
        case .chooseShortcut: return GestureAction.shortcut(name: "")
        case .recordKeys: return GestureAction.keystroke(keyCode: 0, modifiers: 0, display: "")
        }
    }
}

// MARK: - Sheet wrapper

struct ActionPickerSheet: View {
    @Binding var action: GestureAction
    var hue: Double
    @State private var draft: GestureAction
    @Environment(\.dismiss) private var dismiss

    init(action: Binding<GestureAction>, hue: Double) {
        self._action = action
        self.hue = hue
        self._draft = State(initialValue: action.wrappedValue)
    }

    private var canChoose: Bool {
        !draft.isIncomplete && draft != GestureAction.none
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose an Action")
                    .font(.title2.weight(.semibold))
                Text("Pick one from the list. Some actions need one more detail.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
            }
            ActionPicker(action: $draft, hue: hue)
                .frame(height: 440)
            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(SigilButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Choose") {
                    action = draft
                    dismiss()
                }
                .buttonStyle(SigilButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(!canChoose)
            }
        }
        .padding(24)
        .frame(width: 860)
        .background(Theme.bg)
    }
}

// MARK: - Picker

struct ActionPicker: View {
    @Binding var action: GestureAction
    var hue: Double = Theme.defaultHue

    @State private var search: String = ""
    @State private var category: ActionCategory? = nil
    @State private var configuring: CatalogEntry? = nil

    private var selectedID: String? {
        configuring?.id ?? PickerLogic.entryID(for: action)
    }

    private var visibleEntries: [CatalogEntry] {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty {
            return ActionCatalog.search(search)
        }
        if let c = category { return ActionCatalog.entries(in: c) }
        return ActionCatalog.entries
    }

    var body: some View {
        VStack(spacing: 12) {
            searchField
            HStack(alignment: .top, spacing: 14) {
                categoryList
                    .frame(width: 190)
                rightPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if action.needsAccessibility {
                AccessibilityBanner()
            }
        }
        .onAppear {
            if let id = PickerLogic.entryID(for: action),
               let e = PickerLogic.entry(id: id),
               PickerLogic.isParameterised(e) {
                configuring = e
            }
        }
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.secondary)
            TextField("Search actions", text: $search)
                .textFieldStyle(.plain)
                .font(.body)
                .onChange(of: search) { _, _ in
                    if configuring != nil { configuring = nil }
                }
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .help("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .sigilCard(radius: 8, fill: Theme.panel)
    }

    // MARK: Categories

    private var categoryList: some View {
        ScrollView {
            VStack(spacing: 3) {
                CategoryRow(title: "All Actions", symbol: "square.grid.3x3", selected: category == nil && search.isEmpty, hue: hue, color: Theme.categoryColor(nil)) {
                    withAnimation(Theme.spring) { category = nil; search = ""; configuring = nil }
                }
                ForEach(ActionCategory.allCases) { c in
                    CategoryRow(title: c.rawValue, symbol: c.symbol, selected: category == c && search.isEmpty, hue: hue, color: Theme.categoryColor(c)) {
                        withAnimation(Theme.spring) { category = c; search = ""; configuring = nil }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: Right pane

    @ViewBuilder
    private var rightPane: some View {
        if let c = configuring {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(Theme.spring) { configuring = nil }
                    } label: {
                        Label("All Actions", systemImage: "chevron.left")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent(hue))
                    .font(.subheadline)
                    .help("Back to the list of actions")
                    Spacer()
                    HStack(spacing: 8) {
                        IconTile(symbol: c.symbol, color: Theme.categoryColor(c.category), size: 20)
                        Text(c.title)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                    }
                }
                configurator(c)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .transition(.opacity)
        } else {
            ScrollView {
                if visibleEntries.isEmpty {
                    Text("No actions match “\(search)”")
                        .font(.body)
                        .foregroundStyle(Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
                        ForEach(visibleEntries) { e in
                            ActionTile(entry: e, selected: selectedID == e.id, hue: hue) {
                                choose(e)
                            }
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func configurator(_ e: CatalogEntry) -> some View {
        switch e.kind {
        case .chooseAppToOpen:
            AppChooser(mode: .open, action: $action, hue: hue)
        case .chooseAppToQuit:
            AppChooser(mode: .quit, action: $action, hue: hue)
        case .enterURL:
            URLConfigurator(action: $action, hue: hue)
        case .chooseFile:
            FileConfigurator(action: $action, hue: hue)
        case .chooseShortcut:
            ShortcutConfigurator(action: $action, hue: hue)
        case .recordKeys:
            KeyConfigurator(action: $action, hue: hue)
        case .fixed:
            EmptyView()
        }
    }

    private func choose(_ e: CatalogEntry) {
        if case .fixed(let a) = e.kind {
            withAnimation(Theme.spring) {
                action = a
                configuring = nil
            }
            return
        }
        if PickerLogic.entryID(for: action) != e.id, let p = PickerLogic.placeholder(for: e) {
            action = p
        }
        withAnimation(Theme.spring) { configuring = e }
    }
}

// MARK: - Category row & tile

struct CategoryRow: View {
    let title: String
    let symbol: String
    let selected: Bool
    let hue: Double
    var color: Color = Color(nsColor: .systemGray)
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconTile(symbol: symbol, color: color, size: 20)
                Text(title)
                    .font(.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Theme.panelRaised : (hovering ? Theme.panel : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ActionTile: View {
    let entry: CatalogEntry
    let selected: Bool
    let hue: Double
    let action: () -> Void
    @State private var hovering = false

    private var fill: Color {
        if selected { return Color.accentColor.opacity(hovering ? 0.20 : 0.14) }
        return hovering ? Color.primary.opacity(0.10) : Theme.panel
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    IconTile(symbol: entry.symbol, color: Theme.categoryColor(entry.category), size: 28)
                    Spacer(minLength: 0)
                    if entry.needsAccessibility {
                        Image(systemName: "hand.raised")
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                            .help("Needs Accessibility access to press keys")
                    }
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Spacer(minLength: 0)
                Text(entry.title)
                    .font(.body)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(entry.subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(selected ? 0.55 : 0), lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(Theme.spring, value: selected)
        .accessibilityLabel("\(entry.title), \(entry.subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - App chooser

struct AppChooser: View {
    enum Mode { case open, quit }
    let mode: Mode
    @Binding var action: GestureAction
    var hue: Double

    @State private var installed: [InstalledApp] = []
    @State private var running: [InstalledApp] = []
    @State private var loading: Bool = true
    @State private var query: String = ""

    private func matches(_ app: InstalledApp) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        return app.name.localizedCaseInsensitiveContains(q)
    }

    private var runningRows: [InstalledApp] {
        mode == .quit ? running.filter { matches($0) } : []
    }

    private var installedRows: [InstalledApp] {
        let runningIDs = Set(runningRows.compactMap { $0.bundleID })
        return installed.filter { app in
            guard matches(app) else { return false }
            if mode == .quit {
                guard let b = app.bundleID else { return false }
                return !runningIDs.contains(b)
            }
            return true
        }
    }

    private func isSelected(_ app: InstalledApp) -> Bool {
        switch action {
        case .openApp(let p, _): return mode == .open && p == app.path
        case .quitApp(let b, _): return mode == .quit && b == app.bundleID
        default: return false
        }
    }

    private func pick(_ app: InstalledApp) {
        if mode == .open {
            action = GestureAction.openApp(path: app.path, name: app.name)
        } else if let b = app.bundleID {
            action = GestureAction.quitApp(bundleID: b, name: app.name)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.secondary)
                TextField(mode == .open ? "Search installed apps" : "Search apps", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .sigilCard(radius: 8, fill: Theme.panel)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2, pinnedViews: []) {
                    if mode == .quit && !runningRows.isEmpty {
                        listHeader("Running")
                        ForEach(runningRows) { app in row(app) }
                    }
                    if !installedRows.isEmpty {
                        listHeader(mode == .quit ? "Installed" : "Applications")
                        ForEach(installedRows) { app in row(app) }
                    }
                    if loading {
                        HStack { Spacer(); ProgressView().controlSize(.small); Spacer() }.padding(.top, 16)
                    } else if runningRows.isEmpty && installedRows.isEmpty {
                        Text("No apps found")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 20)
                    }
                }
            }
            .sigilCard(radius: 10, fill: Theme.panel)
        }
        .onAppear { running = InstalledApps.running() }
        .task {
            let apps: [InstalledApp] = await Task.detached(priority: .userInitiated) {
                InstalledApps.all()
            }.value
            installed = apps
            loading = false
        }
    }

    private func listHeader(_ t: String) -> some View {
        Text(t)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    private func row(_ app: InstalledApp) -> some View {
        AppRow(app: app, selected: isSelected(app), hue: hue) { pick(app) }
    }
}

struct AppRow: View {
    let app: InstalledApp
    let selected: Bool
    let hue: Double
    let onTap: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(nsImage: InstalledApps.icon(forPath: app.path))
                    .resizable()
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.body)
                    Text((app.path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : (hovering ? Theme.panelRaised : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.horizontal, 4)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - URL

struct URLConfigurator: View {
    @Binding var action: GestureAction
    var hue: Double
    @State private var text: String = ""

    private var parsed: URL? { ActionValidation.url(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                IconTile(symbol: "globe", color: Theme.categoryColor(.web), size: 22)
                Text("Website address")
                    .font(.headline)
            }
            TextField("https://example.com", text: $text)
                .textFieldStyle(.plain)
                .font(.body)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .sigilCard(radius: 8, fill: Theme.panelRaised)
                .onSubmit { apply() }
                .onChange(of: text) { _, _ in apply() }
            if text.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Only http and https links are allowed.")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            } else if let u = parsed {
                Label("Opens \(u.host ?? u.absoluteString)", systemImage: "checkmark")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            } else {
                Label("That doesn’t look like a valid web address.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color.orange)
            }
            Spacer()
        }
        .padding(16)
        .sigilCard(radius: 10)
        .onAppear {
            if case .openURL(let s) = action { text = s }
        }
    }

    private func apply() {
        // Invalid/empty input must not leave an older valid URL bound.
        action = GestureAction.openURL(parsed?.absoluteString ?? "")
    }
}

// MARK: - File

struct FileConfigurator: View {
    @Binding var action: GestureAction
    var hue: Double

    private var currentPath: String? {
        if case .openFile(let p) = action, !p.isEmpty { return p }
        return nil
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            if let p = currentPath {
                Image(nsImage: InstalledApps.icon(forPath: p))
                    .resizable()
                    .frame(width: 56, height: 56)
                Text((p as NSString).lastPathComponent)
                    .font(.headline)
                Text((p as NSString).abbreviatingWithTildeInPath)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
            } else {
                IconTile(symbol: "doc.badge.plus", color: Theme.categoryColor(.web), size: 44)
                Text("Pick a file or folder to open")
                    .font(.body)
                    .foregroundStyle(Color.secondary)
            }
            Button(currentPath == nil ? "Choose File or Folder…" : "Choose Another…") {
                choose()
            }
            .buttonStyle(SigilButtonStyle(prominent: currentPath == nil))
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .sigilCard(radius: 10)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            action = GestureAction.openFile(path: url.path)
        }
    }
}

// MARK: - Shortcuts

struct ShortcutConfigurator: View {
    @Binding var action: GestureAction
    var hue: Double

    @State private var names: [String] = []
    @State private var loading: Bool = true
    @State private var query: String = ""
    @State private var manual: String = ""

    private var filtered: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return names }
        return names.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    private var selectedName: String? {
        if case .shortcut(let n) = action, !n.isEmpty { return n }
        return nil
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.secondary)
                TextField("Search your shortcuts", text: $query)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .sigilCard(radius: 8, fill: Theme.panel)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filtered, id: \.self) { n in
                        shortcutRow(n)
                    }
                    if loading {
                        HStack { Spacer(); ProgressView().controlSize(.small); Spacer() }.padding(.top, 16)
                    } else if names.isEmpty {
                        Text("No shortcuts found. Type the name of one below.")
                            .font(.subheadline)
                            .foregroundStyle(Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 20)
                    }
                }
            }
            .sigilCard(radius: 10, fill: Theme.panel)

            HStack(spacing: 8) {
                Text("Or type its name")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                TextField("Shortcut name", text: $manual)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .sigilCard(radius: 8, fill: Theme.panel)
                    .onChange(of: manual) { _, v in
                        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                        action = GestureAction.shortcut(name: t)   // empty → incomplete, can't be saved
                    }
            }
        }
        .onAppear {
            if let n = selectedName, !names.contains(n) { manual = n }
        }
        .task {
            let found: [String] = await Task.detached(priority: .userInitiated) {
                ShortcutsList.fetch()
            }.value
            names = found
            loading = false
        }
    }

    private func shortcutRow(_ n: String) -> some View {
        let sel = selectedName == n
        return Button {
            action = GestureAction.shortcut(name: n)
        } label: {
            HStack(spacing: 10) {
                IconTile(symbol: "square.2.layers.3d", color: Theme.categoryColor(.automation), size: 22)
                Text(n).font(.body)
                Spacer()
                if sel { Image(systemName: "checkmark").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(sel ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
    }
}

// MARK: - Key recorder

enum KeyNames {
    private static let special: [UInt16: String] = [
        36: "↩", 76: "⌤", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    private static let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    static func isFunctionKey(_ code: UInt16) -> Bool { functionKeys.contains(code) }

    static func name(code: UInt16, characters: String?) -> String {
        if let s = special[code] { return s }
        if let c = characters?.uppercased(), !c.isEmpty { return c }
        return "Key \(code)"
    }
}

final class KeyCapture: ObservableObject {
    @Published var capturing: Bool = false
    @Published var hint: String? = nil
    var onKey: ((UInt16, UInt, String) -> Void)?
    private var monitor: Any?

    func start() {
        stop()
        capturing = true
        hint = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            return self.handle(event)
        }
    }

    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        if capturing { capturing = false }
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        let mods: UInt = event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue & ModifierBits.all
        let code = event.keyCode
        if code == 53 && mods == 0 {
            stop()
            return nil
        }
        if event.isARepeat { return nil }
        if mods == 0 && !KeyNames.isFunctionKey(code) {
            hint = "Hold ⌘, ⌃, ⌥ or ⇧ together with a key."
            return nil
        }
        let display = ModifierBits.symbols(mods) + KeyNames.name(code: code, characters: event.charactersIgnoringModifiers)
        stop()
        onKey?(code, mods, display)
        return nil
    }

    deinit {
        if let m = monitor { NSEvent.removeMonitor(m) }
    }
}

struct KeyConfigurator: View {
    @Binding var action: GestureAction
    var hue: Double
    @StateObject private var capture = KeyCapture()

    private var display: String? {
        if case .keystroke(_, _, let d) = action, !d.isEmpty { return d }
        return nil
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Button {
                if capture.capturing { capture.stop() } else { capture.start() }
            } label: {
                VStack(spacing: 6) {
                    Text(capture.capturing ? "Press your shortcut…" : (display ?? "Click to record"))
                        .font(capture.capturing || display == nil ? .title3 : .largeTitle)
                        .foregroundStyle(display == nil && !capture.capturing ? Color.secondary : Color.primary)
                    if capture.capturing {
                        Text("Esc to cancel")
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }
                .frame(maxWidth: 360, minHeight: 88)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(capture.capturing ? Color.accentColor.opacity(0.14) : Theme.panelRaised)
                )
            }
            .buttonStyle(.plain)
            .help("Click, then press the keys to send")
            .accessibilityLabel("Record keyboard shortcut")

            if let h = capture.hint {
                Text(h)
                    .font(.caption)
                    .foregroundStyle(Color.orange)
            } else {
                Text("Sigil will press these keys in the front app when the gesture is drawn.")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .sigilCard(radius: 10)
        .animation(Theme.spring, value: capture.capturing)
        .onAppear {
            capture.onKey = { code, mods, text in
                action = GestureAction.keystroke(keyCode: code, modifiers: mods, display: text)
            }
            if display == nil { capture.start() }
        }
        .onDisappear { capture.stop() }
    }
}
