import SwiftUI
import AppKit
import SigilCore

// MARK: - Action Library page

struct ActionLibraryView: View {
    @EnvironmentObject var store: GestureStore
    /// Called when the user taps "Create gesture" on an action.
    var onCreate: (CatalogEntry) -> Void
    var onOpenGesture: (UUID) -> Void

    @State private var query: String = ""

    private var entries: [CatalogEntry] { ActionCatalog.search(query) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if entries.isEmpty {
                    emptyResult
                } else {
                    ForEach(ActionCategory.allCases) { cat in
                        section(cat)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 10)
            .padding(.bottom, 32)
        }
        .background(Theme.bg)
        .navigationTitle("")
        .searchable(text: $query, placement: .toolbar, prompt: "Search actions")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Action Library")
                .font(.largeTitle.weight(.bold))
            Text("\(ActionCatalog.entries.count) things a gesture can do. Pick one, then draw the shape.")
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
        }
    }

    @ViewBuilder
    private func section(_ cat: ActionCategory) -> some View {
        let items: [CatalogEntry] = entries.filter { $0.category == cat }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    IconTile(symbol: cat.symbol, color: Theme.categoryColor(cat), size: 20)
                    SectionHeader(title: cat.rawValue, symbol: cat.symbol, trailing: "\(items.count)")
                }
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                        ActionRow(entry: entry,
                                  users: users(of: entry),
                                  onCreate: { onCreate(entry) },
                                  onOpenGesture: onOpenGesture)
                        if idx < items.count - 1 {
                            Divider().overlay(Theme.hairline).padding(.leading, 52)
                        }
                    }
                }
                .sigilCard(radius: 10, fill: Theme.panel)
            }
        }
    }

    private var emptyResult: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(Theme.tertiary)
            Text("No actions match “\(query)”")
                .font(.headline)
                .foregroundStyle(Color.primary)
            Button("Clear Search") { query = "" }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    /// Gestures whose action comes from this catalog entry.
    private func users(of entry: CatalogEntry) -> [Gesture] {
        store.gestures.filter { g in
            switch entry.kind {
            case .fixed(let a): return g.action == a
            case .chooseAppToOpen: if case .openApp = g.action { return true }; return false
            case .chooseAppToQuit: if case .quitApp = g.action { return true }; return false
            case .enterURL: if case .openURL = g.action { return true }; return false
            case .chooseFile: if case .openFile = g.action { return true }; return false
            case .chooseShortcut: if case .shortcut = g.action { return true }; return false
            case .recordKeys: if case .keystroke = g.action { return true }; return false
            }
        }
    }
}

// MARK: - Row

private struct ActionRow: View {
    let entry: CatalogEntry
    let users: [Gesture]
    let onCreate: () -> Void
    let onOpenGesture: (UUID) -> Void

    @State private var hovering = false

    private var keys: String? {
        if case .fixed(let a) = entry.kind { return keyDisplay(for: a) }
        return nil
    }

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: entry.symbol, color: Theme.categoryColor(entry.category), size: 28)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.body)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    if entry.needsAccessibility {
                        accessibilityBadge
                    }
                }
                if let k = keys {
                    KeycapRow(display: k, size: 10)
                } else {
                    Text(entry.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            usedBy
            Button(action: onCreate) {
                Label("Create gesture", systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .opacity(hovering ? 1 : 0)
            .help("Draw a new gesture for “\(entry.title)”")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(hovering ? Color.primary.opacity(0.06) : Color.clear)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(entry.title). \(entry.subtitle)")
    }

    private var accessibilityBadge: some View {
        Image(systemName: "hand.raised")
            .font(.caption)
            .foregroundStyle(Color.secondary)
            .help("Needs Accessibility access to press keys")
    }

    @ViewBuilder
    private var usedBy: some View {
        if users.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: 4) {
                Text("Used by")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiary)
                ForEach(users.prefix(3)) { g in
                    Button { onOpenGesture(g.id) } label: {
                        GlyphView(drawing: g.samples.first ?? [], hue: g.hue, lineWidth: 1.8)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.tint(g.hue).opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help(g.name)
                    .accessibilityLabel("Used by \(g.name)")
                }
                if users.count > 3 {
                    Text("+\(users.count - 3)")
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}
