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
                    .font(Theme.rounded(28, .bold))
                Text(subtitle)
                    .font(.system(size: 13))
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
        LazyVStack(spacing: 10) {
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
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text(query.isEmpty ? "No gestures here" : "No gestures match “\(query)”")
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.secondary)
            Text(query.isEmpty ? "Nothing is in this filter yet." : "Try a different name, action or app.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.tertiary)
            HStack(spacing: 8) {
                if !query.isEmpty {
                    Button("Clear Search") { query = "" }
                        .buttonStyle(SigilButtonStyle())
                }
                if filter != .all {
                    Button("Show All") { filter = .all }
                        .buttonStyle(SigilButtonStyle())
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
            HStack(spacing: 8) {
                chip("All", symbol: "square.grid.2x2", count: store.gestures.count, target: .all)
                chip("Everywhere", symbol: "globe",
                     count: store.gestures.filter { $0.isGlobal }.count, target: .everywhere)
                ForEach(scopedBundleIDs(store.gestures), id: \.self) { b in
                    FilterChip(title: appName(bundleID: b),
                               symbol: nil,
                               icon: appIcon(bundleID: b),
                               count: store.gestures.filter { $0.scope.contains(b) }.count,
                               selected: filter == .app(b),
                               action: { withAnimation(Theme.spring) { filter = .app(b) } })
                }
                chip("Disabled", symbol: "pause.circle",
                     count: store.gestures.filter { !$0.enabled }.count, target: .disabled)
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(_ title: String, symbol: String, count: Int, target: LibraryFilter) -> some View {
        FilterChip(title: title, symbol: symbol, icon: nil, count: count,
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

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 15, height: 15)
                } else if let symbol = symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                if let c = count {
                    Text("\(c)")
                        .font(.system(size: 11, weight: .medium))
                        .opacity(0.55)
                        .monospacedDigit()
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(selected ? Color.black.opacity(0.88) : Color.white.opacity(0.82))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(selected ? Color.white.opacity(0.92)
                                                : Color.white.opacity(hovering ? 0.13 : 0.07)))
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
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
            .tint(Theme.accent(gesture.hue))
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

    private var hue: Double { gesture.hue }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            tile
            VStack(alignment: .leading, spacing: 7) {
                Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
                    .font(Theme.rounded(16, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                ActionLine(action: gesture.action, hue: hue)
            }
            HStack {
                Text(usageText(gesture))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                Spacer()
                EnabledToggle(gesture: gesture)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: 258)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(borderColor, lineWidth: hovering || focused ? 1.4 : 1)
        )
        .shadow(color: Theme.accent(hue).opacity(hovering ? 0.22 : 0), radius: 20, y: 8)
        .scaleEffect(hovering ? 1.018 : 1)
        .offset(y: hovering ? -2 : 0)
        .opacity(gesture.enabled ? 1 : 0.62)
        .zIndex(hovering ? 1 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onHover { inside in
            withAnimation(Theme.spring) { hovering = inside }
            if inside { replay += 1 }
        }
        .contextMenu {
            GestureMenu(gesture: gesture, onOpen: onOpen, onDuplicate: onDuplicate, onDelete: onDelete)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(gesture.name), \(gesture.action.title), \(gesture.enabled ? "enabled" : "disabled")")
    }

    private var borderColor: Color {
        if hovering || focused { return Theme.accent(hue).opacity(focused ? 0.9 : 0.55) }
        return Theme.hairline
    }

    private var tile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.black.opacity(0.45))
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(RadialGradient(colors: [Theme.accent(hue).opacity(hovering ? 0.30 : 0.20),
                                              Theme.accent(hue).opacity(0.03)],
                                     center: .center, startRadius: 4, endRadius: 130))
            DottedGrid(spacing: 14, dot: 1.1, opacity: 0.07)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            AnimatedGlyph(drawing: gesture.samples.first ?? [], hue: hue, lineWidth: 3.5)
                .replaying(replay)
                .frame(width: 106, height: 106)
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Theme.accent(hue).opacity(hovering ? 0.40 : 0.14), lineWidth: 1)
        }
        .frame(height: 128)
        .overlay(alignment: .bottomLeading) {
            ScopeBadge(scope: gesture.scope).padding(8)
        }
        .overlay(alignment: .topLeading) {
            statusBadge.padding(8)
        }
        .overlay(alignment: .topTrailing) {
            openPill.padding(8)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if gestureNeedsAction(gesture) {
            Badge(text: "Needs action", symbol: "exclamationmark.circle.fill",
                  tint: Color(red: 1.0, green: 0.74, blue: 0.30))
        } else if !gesture.enabled {
            Badge(text: "Paused", symbol: "pause.fill", tint: Color.white.opacity(0.7))
        }
    }

    private var openPill: some View {
        Button(action: onOpen) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.9))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .opacity(hovering ? 1 : 0)
        .help("Open")
        .accessibilityLabel("Open \(gesture.name)")
    }
}

private struct Badge: View {
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            Text(text).font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 0.75))
    }
}

// MARK: - Create cards

struct NewGestureCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.accent(Theme.defaultHue).opacity(hovering ? 0.25 : 0.14))
                        .frame(width: 58, height: 58)
                    Image(systemName: "plus")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Theme.accent(Theme.defaultHue))
                }
                Text("New Gesture")
                    .font(Theme.rounded(16, .semibold))
                Text("Draw a shape, pick an action")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(height: 258)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.05 : 0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(hovering ? 0.35 : 0.18),
                                  style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
            )
            .scaleEffect(hovering ? 1.015 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Theme.spring) { hovering = inside } }
        .help("Draw a new gesture (⌘N)")
        .accessibilityLabel("New Gesture")
    }
}

struct TemplateCard: View {
    let action: () -> Void
    @State private var hovering = false

    private var samples: [StarterTemplate] { Array(StarterTemplates.all.prefix(3)) }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                HStack(spacing: -6) {
                    ForEach(samples) { t in
                        GlyphView(drawing: t.samples.first ?? [], hue: t.hue, lineWidth: 2.2, glow: 0.4)
                            .frame(width: 46, height: 46)
                            .background(Circle().fill(Color.black.opacity(0.6)))
                            .overlay(Circle().strokeBorder(Theme.accent(t.hue).opacity(0.5), lineWidth: 1))
                    }
                }
                Text("Start from a template")
                    .font(Theme.rounded(16, .semibold))
                Text("Ready-made shapes and actions")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .frame(height: 258)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.panel.opacity(hovering ? 1 : 0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .scaleEffect(hovering ? 1.015 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(Theme.spring) { hovering = inside } }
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

    var body: some View {
        HStack(spacing: 14) {
            glyphTile
            VStack(alignment: .leading, spacing: 3) {
                Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
                    .font(Theme.rounded(15, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(usageText(gesture))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
            }
            .frame(width: 130, alignment: .leading)
            ActionLine(action: gesture.action, hue: hue)
                .frame(minWidth: 150)
            ScopeBadge(scope: gesture.scope)
            EnabledToggle(gesture: gesture)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hovering ? Theme.secondary : Theme.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(hovering || focused ? Theme.accent(hue).opacity(focused ? 0.9 : 0.5) : Theme.hairline,
                              lineWidth: hovering || focused ? 1.4 : 1)
        )
        .opacity(gesture.enabled ? 1 : 0.62)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { inside in
            withAnimation(.easeOut(duration: 0.14)) { hovering = inside }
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
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.45))
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.accentSoft(hue))
            AnimatedGlyph(drawing: gesture.samples.first ?? [], hue: hue, lineWidth: 2.6)
                .replaying(replay)
                .padding(4)
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.accent(hue).opacity(0.25), lineWidth: 1)
        }
        .frame(width: 56, height: 56)
    }
}

struct NewGestureRow: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                Text("New Gesture").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color.white.opacity(0.85))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(hovering ? 0.35 : 0.18),
                                  style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
            )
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
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars").font(.system(size: 13, weight: .semibold))
                Text("Start from a template").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color.white.opacity(0.85))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
