import SwiftUI
import AppKit
import SigilCore

// MARK: - Scope picker

/// "Where does this gesture work?" — Everywhere, or only inside chosen apps.
/// Stores bundle IDs; an empty list means "everywhere".
struct ScopePicker: View {
    @Binding var scope: [String]

    private enum Mode: String, CaseIterable, Identifiable {
        case everywhere, only
        var id: String { rawValue }
        var title: String { self == .everywhere ? "Everywhere" : "Only in…" }
    }

    @State private var mode: Mode
    @State private var showAdd: Bool = false
    /// Remembered when the user flips to "Everywhere" so flipping back restores the list.
    @State private var stash: [String] = []

    init(scope: Binding<[String]>) {
        self._scope = scope
        self._mode = State(initialValue: scope.wrappedValue.isEmpty ? Mode.everywhere : Mode.only)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Where", selection: modeBinding) {
                ForEach(Mode.allCases) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 260)
            .accessibilityLabel("Where this gesture works")

            if mode == .everywhere {
                Text("Works in every app.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .transition(.opacity)
            } else {
                onlyContent
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Theme.spring, value: mode)
        .animation(Theme.spring, value: scope)
    }

    private var modeBinding: Binding<Mode> {
        Binding<Mode>(
            get: { mode },
            set: { newMode in
                if newMode == .everywhere, mode == .only {
                    stash = scope
                    scope = []
                } else if newMode == .only, mode == .everywhere {
                    scope = stash
                }
                mode = newMode
            }
        )
    }

    private var onlyContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScopeFlowLayout(spacing: 8) {
                ForEach(scope, id: \.self) { bid in
                    ScopeChip(bundleID: bid) { remove(bid) }
                }
                addButton
            }
            if scope.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("Add an app — until you do, this gesture still works everywhere.")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
                .transition(.opacity)
            } else {
                Text("Only fires while one of these apps is in front.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    private var addButton: some View {
        Button {
            showAdd = true
        } label: {
            Label("Add App", systemImage: "plus")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white.opacity(0.9))
        .popover(isPresented: $showAdd, arrowEdge: .bottom) {
            AddAppPopover(scope: $scope)
        }
        .accessibilityLabel("Add app")
    }

    private func remove(_ bid: String) {
        withAnimation(Theme.spring) {
            if scope == [bid] {
                // An empty list means "everywhere" in the model, so removing the last app
                // must say so honestly: switch to Everywhere (and remember the app).
                stash = scope
                scope = []
                mode = .everywhere
            } else {
                scope.removeAll { $0 == bid }
            }
        }
    }
}

// MARK: - Chip

private struct ScopeChip: View {
    let bundleID: String
    let onRemove: () -> Void
    @State private var hovering: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            Group {
                if let img = appIcon(bundleID: bundleID) {
                    Image(nsImage: img).resizable().interpolation(.high)
                } else {
                    Image(systemName: "app.dashed").foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: 18, height: 18)

            Text(appName(bundleID: bundleID))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(hovering ? Color.white : Theme.secondary)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.white.opacity(hovering ? 0.18 : 0.08)))
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("Remove \(appName(bundleID: bundleID))")
            .accessibilityLabel("Remove \(appName(bundleID: bundleID))")
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .transition(.scale(scale: 0.8).combined(with: .opacity))
    }
}

// MARK: - Add-app popover

private struct AddAppPopover: View {
    @Binding var scope: [String]
    @State private var search: String = ""
    @State private var running: [InstalledApp] = []
    @State private var installed: [InstalledApp] = []
    @State private var loaded: Bool = false

    private func matches(_ a: InstalledApp) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return true }
        return a.name.lowercased().contains(q)
    }

    private var runningShown: [InstalledApp] {
        running.filter { matches($0) }
    }

    private var installedShown: [InstalledApp] {
        let runningIDs = Set(running.compactMap { $0.bundleID })
        return installed.filter { app in
            guard let b = app.bundleID else { return false }
            return !runningIDs.contains(b) && matches(app)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Search apps", text: $search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.07)))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !runningShown.isEmpty {
                        header("Running now")
                        ForEach(runningShown) { app in row(app) }
                    }
                    if !installedShown.isEmpty {
                        header("All apps")
                        ForEach(installedShown) { app in row(app) }
                    }
                    if loaded && runningShown.isEmpty && installedShown.isEmpty {
                        Text("No apps match “\(search)”")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .padding(.top, 20)
                            .frame(maxWidth: .infinity)
                    }
                    if !loaded {
                        ProgressView().controlSize(.small).padding(.top, 20).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 300, height: 380)
        .onAppear { load() }
    }

    private func header(_ t: String) -> some View {
        Text(t.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.tertiary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 3)
    }

    private func row(_ app: InstalledApp) -> some View {
        let bid: String = app.bundleID ?? ""
        let chosen: Bool = scope.contains(bid)
        return AppPopoverRow(app: app, chosen: chosen) {
            toggle(bid)
        }
    }

    private func toggle(_ bid: String) {
        guard !bid.isEmpty else { return }
        withAnimation(Theme.spring) {
            if let i = scope.firstIndex(of: bid) {
                scope.remove(at: i)
            } else {
                scope.append(bid)
            }
        }
    }

    private func load() {
        running = InstalledApps.running()
        DispatchQueue.global(qos: .userInitiated).async {
            let all: [InstalledApp] = InstalledApps.all()
            DispatchQueue.main.async {
                installed = all
                loaded = true
            }
        }
    }
}

private struct AppPopoverRow: View {
    let app: InstalledApp
    let chosen: Bool
    let action: () -> Void
    @State private var hovering: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: InstalledApps.icon(forPath: app.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 24, height: 24)
                Text(app.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.accent(Theme.defaultHue))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.08 : 0))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(app.name)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - Flow layout

struct ScopeFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW: CGFloat = proposal.width ?? CGFloat.infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        var widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(ProposedViewSize.unspecified)
            if x > 0 && x + sz.width > maxW {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: widest, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX
        var y: CGFloat = bounds.minY
        var rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(ProposedViewSize.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}
