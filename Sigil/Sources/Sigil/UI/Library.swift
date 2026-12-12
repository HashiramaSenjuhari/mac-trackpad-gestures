import SwiftUI
import AppKit
import SigilCore

// MARK: - Filter

enum LibraryFilter: Hashable {
    case all
    case everywhere
    case app(String)
    case disabled

    func matches(_ g: Gesture) -> Bool {
        switch self {
        case .all: return true
        case .everywhere: return g.isGlobal
        case .app(let b): return g.scope.contains(b)
        case .disabled: return !g.enabled
        }
    }

    var title: String {
        switch self {
        case .all: return "All Gestures"
        case .everywhere: return "Everywhere"
        case .app(let b): return appName(bundleID: b)
        case .disabled: return "Disabled"
        }
    }
}

// MARK: - Library page

struct LibraryView: View {
    @EnvironmentObject var store: GestureStore
    @Binding var filter: LibraryFilter
    var onOpen: (UUID) -> Void
    var onNew: () -> Void
    var onTemplates: () -> Void
    var onDelete: (UUID) -> Void

    @AppStorage("libraryLayout") private var layoutRaw: String = "grid"
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue
    @State private var query: String = ""
    @FocusState private var focusedID: UUID?

    private var isList: Bool { layoutRaw == "list" }

    private var filtered: [Gesture] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.gestures.filter { g in
            guard filter.matches(g) else { return false }
            if q.isEmpty { return true }
            return searchText(g).contains(q)
        }
    }

    private func searchText(_ g: Gesture) -> String {
        var parts: [String] = [g.name, g.action.title]
        if let c = g.action.category { parts.append(c.rawValue) }
        for b in g.scope { parts.append(appName(bundleID: b)) }
        if let k = keyDisplay(for: g.action) { parts.append(k) }
        return parts.joined(separator: " ").lowercased()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if !store.gestures.isEmpty {
                    FilterChipRow(filter: $filter)
                }
                content
            }
            .padding(.horizontal, 28)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(Theme.bg)
        .navigationTitle("")
        .searchable(text: $query, placement: .toolbar, prompt: "Search gestures or actions")
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(filter.title)
                    .font(.largeTitle.weight(.bold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Picker("Layout", selection: $layoutRaw) {
                Image(systemName: "square.grid.2x2").tag("grid")
                    .accessibilityLabel("Grid")
                Image(systemName: "list.bullet").tag("list")
                    .accessibilityLabel("List")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 84)
            .help("Switch between grid and list")
        }
    }

    private var subtitle: String {
        let total = store.gestures.count
        if total == 0 { return "Nothing drawn yet" }
        let active = store.gestures.filter { $0.enabled }.count
        let shown = filtered.count
        if shown != total {
            return "\(shown) of \(total) gestures"
        }
        return "\(total) gesture\(total == 1 ? "" : "s") · \(active) active"
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if store.gestures.isEmpty {
            EmptyStateView(onNew: onNew)
                .frame(minHeight: 440)
        } else if filtered.isEmpty {
            noResults
        } else if isList {
            listBody
        } else {
            gridBody
        }
    }

    private var gridBody: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 236, maximum: 320), spacing: 16)], spacing: 16) {
            ForEach(filtered) { g in
                focusable(GestureCard(gesture: g,
                                      focused: focusedID == g.id,
                                      onOpen: { onOpen(g.id) },
                                      onDuplicate: { duplicate(g) },
                                      onDelete: { onDelete(g.id) }),
                          g)
            }
            if query.isEmpty {
                NewGestureCard(action: onNew)
                TemplateCard(action: onTemplates)
            }
        }
        .animation(Theme.spring, value: filtered.map { $0.id })
    }

    private var listBody: some View {
        LazyVStack(spacing: 6) {
            ForEach(filtered) { g in
                focusable(GestureListRow(gesture: g,
                                         focused: focusedID == g.id,
                                         onOpen: { onOpen(g.id) },
                                         onDuplicate: { duplicate(g) },
                                         onDelete: { onDelete(g.id) }),
                          g)
            }
            if query.isEmpty {
                HStack(spacing: 12) {
                    NewGestureRow(action: onNew)
                    TemplateRow(action: onTemplates)
                }
            }
        }
        .animation(Theme.spring, value: filtered.map { $0.id })
    }

    /// Keyboard + click behaviour shared by cards and rows.
    private func focusable<V: View>(_ view: V, _ g: Gesture) -> some View {
        view
            .focusable()
            .focused($focusedID, equals: g.id)
            .focusEffectDisabled()
            .onTapGesture(count: 2) { onOpen(g.id) }
            .onTapGesture { focusedID = g.id }
            .onKeyPress(.return) {
                onOpen(g.id)
                return .handled
            }
            .onKeyPress(.space) {
                toggle(g)
                return .handled
            }
            .onKeyPress(.delete) {
                onDelete(g.id)
                return .handled
            }
            .onKeyPress(.leftArrow) { move(from: g.id, by: -1) }
            .onKeyPress(.rightArrow) { move(from: g.id, by: 1) }
            .onKeyPress(.upArrow) { isList ? move(from: g.id, by: -1) : .ignored }
            .onKeyPress(.downArrow) { isList ? move(from: g.id, by: 1) : .ignored }
    }

    private func move(from id: UUID, by delta: Int) -> KeyPress.Result {
        let ids: [UUID] = filtered.map { $0.id }
        guard let i = ids.firstIndex(of: id) else { return .ignored }
        let n = i + delta
        guard n >= 0 && n < ids.count else { return .handled }
        focusedID = ids[n]
        return .handled
    }

    private func toggle(_ g: Gesture) {
        var n = g
        n.enabled.toggle()
        store.update(n)
    }

    private func duplicate(_ g: Gesture) {
        var copy = g
        copy.id = UUID()
        copy.name = String((g.name + " Copy").prefix(40))
        copy.created = Date()
        copy.lastUsed = nil
        copy.useCount = 0
        store.add(copy)
        focusedID = copy.id
    }

    private var noResults: some View {
        VStack(spacing: 10) {
            Image(systemName: query.isEmpty ? "tray" : "magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(Theme.tertiary)
            Text(query.isEmpty ? "No gestures here" : "No gestures match “\(query)”")
                .font(.headline)
                .foregroundStyle(Color.primary)
            Text(query.isEmpty ? "Nothing is in this filter yet." : "Try a different name, action or app.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
            HStack(spacing: 8) {
                if !query.isEmpty {
                    Button("Clear Search") { query = "" }
                        .buttonStyle(.bordered)
                }
                if filter != .all {
                    Button("Show All") { filter = .all }
                        .buttonStyle(.bordered)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, minHeight: 320)
    }
}

// MARK: - Filter chips

struct FilterChipRow: View {
    @EnvironmentObject var store: GestureStore
    @Binding var filter: LibraryFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("All", count: store.gestures.count, target: .all)
                chip("Everywhere", count: store.gestures.filter { $0.isGlobal }.count, target: .everywhere)
                ForEach(scopedBundleIDs(store.gestures), id: \.self) { b in
                    FilterChip(title: appName(bundleID: b),
                               symbol: nil,
                               icon: appIcon(bundleID: b),
                               count: store.gestures.filter { $0.scope.contains(b) }.count,
                               selected: filter == .app(b),
                               action: { withAnimation(Theme.spring) { filter = .app(b) } })
                }
                chip("Disabled", count: store.gestures.filter { !$0.enabled }.count, target: .disabled)
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(_ title: String, count: Int, target: LibraryFilter) -> some View {
        FilterChip(title: title, symbol: nil, icon: nil, count: count,
                   selected: filter == target,
                   action: { withAnimation(Theme.spring) { filter = target } })
    }
}

struct FilterChip: View {
    let title: String
    let symbol: String?
    let icon: NSImage?
    let count: Int?
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    private var fill: Color {
        if selected { return Color.accentColor }
        return Color.primary.opacity(hovering ? 0.10 : 0.06)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 14, height: 14)
                }
                Text(title)
                if let c = count {
                    Text("\(c)")
                        .foregroundStyle(selected ? Color.white.opacity(0.8) : Color.secondary)
                        .monospacedDigit()
                }
            }
            .font(.subheadline)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(fill))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Theme.spring, value: selected)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Usage text

func usageText(_ g: Gesture) -> String {
    if g.useCount == 0 { return "Not used yet" }
    var s = "\(g.useCount)×"
    if let d = g.lastUsed {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        s += " · " + f.localizedString(for: d, relativeTo: Date())
    }
    return s
}

// MARK: - Context menu

private struct GestureMenu: View {
    @EnvironmentObject var store: GestureStore
    let gesture: Gesture
    let onOpen: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button("Open", action: onOpen)
        Button(gesture.enabled ? "Disable" : "Enable") {
            var n = gesture
            n.enabled.toggle()
            store.update(n)
        }
        Button("Duplicate", action: onDuplicate)
        Divider()
        Button("Delete…", role: .destructive, action: onDelete)
    }
}

private struct EnabledToggle: View {
    @EnvironmentObject var store: GestureStore
    let gesture: Gesture

    var body: some View {
        Toggle("Enabled", isOn: Binding(get: { gesture.enabled },
                                        set: { v in
                                            var n = gesture
                                            n.enabled = v
                                            store.update(n)
                                        }))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .help(gesture.enabled ? "Enabled" : "Disabled")
    }
}

// MARK: - Gesture card

struct GestureCard: View {
    let gesture: Gesture
    let focused: Bool
    let onOpen: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false
    @State private var replay = 0
    @State private var pressed = false

    private var hue: Double { gesture.hue }

    private var fill: Color {
        if focused { return Color.accentColor.opacity(0.14) }
        return hovering ? Theme.panelRaised : Theme.panel
    }

    var body: some View {
        cardBody
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: pressed)
            .opacity(gesture.enabled ? 1 : 0.45)
            .animation(Theme.spring, value: gesture.enabled)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in pressed = true }
                    .onEnded { _ in pressed = false }
            )
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            tile
            Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
                .font(.headline)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .truncationMode(.tail)
            ActionLine(action: gesture.action, hue: hue)
            HStack(spacing: 8) {
                ScopeBadge(scope: gesture.scope)
                Spacer(minLength: 4)
                EnabledToggle(gesture: gesture)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) { hovering = inside }
            if inside { replay += 1 }
        }
        .contextMenu {
            GestureMenu(gesture: gesture, onOpen: onOpen, onDuplicate: onDuplicate, onDelete: onDelete)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(gesture.name), \(gesture.action.title), \(gesture.enabled ? "enabled" : "disabled")")
    }

    private var tile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.tint(hue).opacity(hovering ? 0.20 : 0.14))
            AnimatedGlyph(drawing: gesture.samples.first ?? [], hue: hue, lineWidth: 3)
                .replaying(replay)
                .frame(width: 88, height: 88)
        }
        .frame(height: 112)
        .overlay(alignment: .topLeading) {
            statusBadge.padding(8)
        }
        .overlay(alignment: .topTrailing) {
            openButton.padding(8)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if gestureNeedsAction(gesture) {
            Image(systemName: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(Color.orange)
                .help("Needs an action")
        } else if !gesture.enabled {
            Image(systemName: "pause.circle")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .help("Paused")
        }
    }

    private var openButton: some View {
        Button(action: onOpen) {
            Image(systemName: "arrow.up.right")
                .font(.caption)
                .foregroundStyle(Color.secondary)
        }
        .buttonStyle(.plain)
        .opacity(hovering ? 1 : 0)
        .help("Open")
        .accessibilityLabel("Open \(gesture.name)")
    }
}

// MARK: - Create cards

struct NewGestureCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                IconTile(symbol: "plus", color: Color(nsColor: .systemBlue), size: 36)
                Text("New Gesture")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text("Draw a shape, pick an action")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 200)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hovering ? Theme.panelRaised : Theme.panel)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { hovering = inside } }
        .help("Draw a new gesture (⌘N)")
        .accessibilityLabel("New Gesture")
    }
}

struct TemplateCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                IconTile(symbol: "sparkles", color: Color(nsColor: .systemOrange), size: 36)
                Text("Start from a template")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text("Ready-made shapes and actions")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(minHeight: 200)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hovering ? Theme.panelRaised : Theme.panel)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { hovering = inside } }
        .accessibilityLabel("Start from a template")
    }
}

// MARK: - List rows

struct GestureListRow: View {
    let gesture: Gesture
    let focused: Bool
    let onOpen: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var hovering = false
    @State private var replay = 0

    private var hue: Double { gesture.hue }

    private var fill: Color {
        if focused { return Color.accentColor.opacity(0.14) }
        return hovering ? Theme.panelRaised : Theme.panel
    }

    var body: some View {
        HStack(spacing: 14) {
            glyphTile
            VStack(alignment: .leading, spacing: 2) {
                Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(usageText(gesture))
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(width: 130, alignment: .leading)
            ActionLine(action: gesture.action, hue: hue)
                .frame(minWidth: 150)
            ScopeBadge(scope: gesture.scope)
            EnabledToggle(gesture: gesture)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(hovering ? Theme.secondary : Theme.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill)
        )
        .opacity(gesture.enabled ? 1 : 0.45)
        .animation(Theme.spring, value: gesture.enabled)
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.12)) { hovering = inside }
            if inside { replay += 1 }
        }
        .contextMenu {
            GestureMenu(gesture: gesture, onOpen: onOpen, onDuplicate: onDuplicate, onDelete: onDelete)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(gesture.name), \(gesture.action.title), \(gesture.enabled ? "enabled" : "disabled")")
    }

    private var glyphTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.tint(hue).opacity(hovering ? 0.20 : 0.14))
            AnimatedGlyph(drawing: gesture.samples.first ?? [], hue: hue, lineWidth: 2.6)
                .replaying(replay)
                .padding(6)
        }
        .frame(width: 48, height: 48)
    }
}

struct NewGestureRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                IconTile(symbol: "plus", color: Color(nsColor: .systemBlue), size: 22)
                Text("New Gesture")
            }
            .font(.body)
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct TemplateRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                IconTile(symbol: "sparkles", color: Color(nsColor: .systemOrange), size: 22)
                Text("Start from a template")
            }
            .font(.body)
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
