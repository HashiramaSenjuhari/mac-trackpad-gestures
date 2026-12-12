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
                .font(Theme.rounded(28, .bold))
            Text("\(ActionCatalog.entries.count) things a gesture can do. Pick one, then draw the shape.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
        }
    }

    @ViewBuilder
    private func section(_ cat: ActionCategory) -> some View {
        let items: [CatalogEntry] = entries.filter { $0.category == cat }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: cat.rawValue, symbol: cat.symbol, trailing: "\(items.count)")
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                        ActionRow(entry: entry,
                                  users: users(of: entry),
                                  onCreate: { onCreate(entry) },
                                  onOpenGesture: onOpenGesture)
                        if idx < items.count - 1 {
                            Divider().overlay(Theme.hairline).padding(.leading, 60)
                        }
                    }
                }
                .sigilCard(radius: 16, fill: Theme.panel)
            }
        }
    }

    private var emptyResult: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("No actions match “\(query)”")
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.secondary)
            Button("Clear Search") { query = "" }
                .buttonStyle(SigilButtonStyle())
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
            Image(systemName: entry.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent(Theme.defaultHue))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accentSoft(Theme.defaultHue)))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    if entry.needsAccessibility {
                        accessibilityBadge
                    }
                }
                if let k = keys {
                    KeycapRow(display: k, size: 10)
                } else {
                    Text(entry.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            usedBy
            Button(action: onCreate) {
                Label("Create gesture", systemImage: "plus")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(SigilButtonStyle())
            .opacity(hovering ? 1 : 0.85)
            .help("Draw a new gesture for “\(entry.title)”")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(hovering ? Color.white.opacity(0.035) : Color.clear)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(entry.title). \(entry.subtitle)")
    }

    private var accessibilityBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "hand.raised.fill").font(.system(size: 8, weight: .bold))
            Text("Accessibility").font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color(red: 1.0, green: 0.74, blue: 0.30).opacity(0.12)))
        .help("Needs Accessibility access to press keys")
    }

    @ViewBuilder
    private var usedBy: some View {
        if users.isEmpty {
            EmptyView()
        } else {
            HStack(spacing: 4) {
                Text("Used by")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                ForEach(users.prefix(3)) { g in
                    Button { onOpenGesture(g.id) } label: {
                        GlyphView(drawing: g.samples.first ?? [], hue: g.hue, lineWidth: 1.8, glow: 0.3)
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Theme.accentSoft(g.hue)))
                    }
                    .buttonStyle(.plain)
                    .help(g.name)
                    .accessibilityLabel("Used by \(g.name)")
                }
                if users.count > 3 {
                    Text("+\(users.count - 3)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}
