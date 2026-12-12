import SwiftUI
import AppKit
import SigilCore

struct GestureDetailView: View {
    let id: UUID
    var autoOpenPicker: Bool = false
    var onDelete: () -> Void

    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine
    @State private var showPicker: Bool = false
    @State private var showAddSamples: Bool = false

    // MARK: Safe bindings (never index into the array)

    private func binding<T>(_ keyPath: WritableKeyPath<Gesture, T>, _ fallback: T) -> Binding<T> {
        Binding<T>(
            get: { store.gesture(id)?[keyPath: keyPath] ?? fallback },
            set: { newValue in
                if var g = store.gesture(id) {
                    g[keyPath: keyPath] = newValue
                    store.update(g)
                }
            }
        )
    }

    private var nameBinding: Binding<String> {
        Binding<String>(
            get: { store.gesture(id)?.name ?? "" },
            set: { newValue in
                if var g = store.gesture(id) {
                    g.name = String(newValue.prefix(40))
                    store.update(g)
                }
            }
        )
    }

    private var actionBinding: Binding<GestureAction> {
        binding(\.action, GestureAction.none)
    }

    private func removeSample(at index: Int) {
        guard var g = store.gesture(id), g.samples.indices.contains(index) else { return }
        g.samples.remove(at: index)
        withAnimation(Theme.spring) { store.update(g) }
    }

    // MARK: Body

    var body: some View {
        Group {
            if let g = store.gesture(id) {
                content(g)
            } else {
                Color.clear
            }
        }
        .background(Theme.bg)
        .sheet(isPresented: $showPicker) {
            ActionPickerSheet(action: actionBinding, hue: store.gesture(id)?.hue ?? Theme.defaultHue)
                .environmentObject(store)
                .environmentObject(engine)
        }
        .sheet(isPresented: $showAddSamples) {
            RecorderSheet(existingID: id, demo: false, onCreated: { _ in })
                .environmentObject(store)
                .environmentObject(engine)
        }
        .onAppear {
            if autoOpenPicker {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { showPicker = true }
            }
        }
    }

    private func content(_ g: Gesture) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                heroCard(g)
                actionSection(g)
                samplesSection(g)
                appearanceSection(g)
                deleteSection
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Hero

    private func heroCard(_ g: Gesture) -> some View {
        HStack(alignment: .center, spacing: 26) {
            GhostPreview(samples: g.samples, hue: g.hue)
                .frame(width: 340, height: 340 / CGFloat(Ink.trackpadAspect))

            VStack(alignment: .leading, spacing: 12) {
                TextField("Gesture name", text: nameBinding)
                    .textFieldStyle(.plain)
                    .font(Theme.rounded(32))
                    .lineLimit(1)
                    .accessibilityLabel("Gesture name")

                Toggle(isOn: binding(\.enabled, true)) {
                    Text("Enabled")
                        .font(.system(size: 13, weight: .medium))
                }
                .toggleStyle(.switch)
                .help("Paused gestures are ignored")

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 7) {
                    StatLine(symbol: "number", text: Text("Used \(g.useCount) time\(g.useCount == 1 ? "" : "s")"))
                    if let last = g.lastUsed {
                        StatLine(symbol: "clock", text: Text("Last used ") + Text(last, style: .relative) + Text(" ago"))
                    } else {
                        StatLine(symbol: "clock", text: Text("Never used"))
                    }
                    StatLine(symbol: "scribble.variable", text: Text("\(g.samples.count) sample\(g.samples.count == 1 ? "" : "s")"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(RadialGradient(colors: [Theme.accent(g.hue).opacity(0.14), Color.clear],
                                         center: .topLeading, startRadius: 0, endRadius: 420))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
    }

    // MARK: Action

    private func actionSection(_ g: Gesture) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Action", symbol: "bolt.fill")
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.accentSoft(g.hue))
                    Image(systemName: g.action.symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Theme.accent(g.hue))
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(g.action.title)
                        .font(.system(size: 17, weight: .semibold))
                    Text(actionSubtitle(g.action))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button("Change…") { showPicker = true }
                    .buttonStyle(SigilButtonStyle())
                    .help("Choose a different action")
            }
            .padding(14)
            .sigilCard(radius: 16)

            if g.action.needsAccessibility {
                AccessibilityBanner()
            }
        }
    }

    private func actionSubtitle(_ a: GestureAction) -> String {
        if a == GestureAction.none { return "Choose what this gesture should do" }
        if a.isIncomplete { return "Needs a bit more setup" }
        return a.category?.rawValue ?? "Action"
    }

    // MARK: Samples

    private func samplesSection(_ g: Gesture) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Samples", symbol: "scribble.variable", trailing: "\(g.samples.count) of 8")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 12)], spacing: 12) {
                ForEach(Array(g.samples.enumerated()), id: \.offset) { pair in
                    SampleTile(drawing: pair.element, hue: g.hue) {
                        removeSample(at: pair.offset)
                    }
                    .aspectRatio(1.3, contentMode: .fit)
                }
                if g.samples.count < 8 {
                    AddSampleTile { showAddSamples = true }
                        .aspectRatio(1.3, contentMode: .fit)
                }
            }
            HStack {
                ConsistencyMeter(samples: g.samples)
                Spacer()
            }
            .padding(.top, 2)
            if g.samples.count < 3 {
                Text("Record at least 3 samples so Sigil can recognise this gesture reliably.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
            }
        }
    }

    // MARK: Appearance & delete

    private func appearanceSection(_ g: Gesture) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Appearance", symbol: "paintpalette")
            HStack {
                HueSwatches(hue: binding(\.hue, Theme.defaultHue))
                Spacer()
            }
            .padding(14)
            .sigilCard(radius: 16)
        }
    }

    private var deleteSection: some View {
        HStack {
            Spacer()
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete Gesture…", systemImage: "trash")
            }
            .buttonStyle(SigilButtonStyle(destructive: true))
            .help("Delete this gesture (⌫ in the sidebar)")
        }
        .padding(.top, 4)
    }
}

// MARK: - Pieces

struct StatLine: View {
    let symbol: String
    let text: Text

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .frame(width: 14)
                .foregroundStyle(Theme.tertiary)
            text
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
        }
    }
}

/// All samples overlaid faintly, the latest one bright with glow.
struct GhostPreview: View {
    let samples: [Drawing]
    let hue: Double

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.55))
            DottedGrid(spacing: 20, dot: 1.3, opacity: 0.09)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            ForEach(Array(samples.enumerated()), id: \.offset) { pair in
                let isLast = pair.offset == samples.count - 1
                GlyphView(drawing: pair.element,
                          hue: hue,
                          lineWidth: isLast ? 5 : 3,
                          glow: isLast ? 1.0 : 0.0,
                          opacity: isLast ? 1.0 : 0.22)
                    .aspectRatio(1, contentMode: .fit)
                    .padding(6)
            }
            if samples.isEmpty {
                Text("No samples yet")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
            }
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.accent(hue).opacity(0.25), lineWidth: 1)
        }
        .shadow(color: Theme.accent(hue).opacity(0.18), radius: 22)
        .accessibilityLabel("Preview of recorded samples")
    }
}

struct SampleTile: View {
    let drawing: Drawing
    let hue: Double
    var onDelete: (() -> Void)? = nil
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panel)
            GlyphView(drawing: drawing, hue: hue, lineWidth: 3, glow: 0.5)
                .aspectRatio(1, contentMode: .fit)
                .padding(8)
            if hovering, let onDelete = onDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, Color.black.opacity(0.7))
                }
                .buttonStyle(.plain)
                .padding(6)
                .help("Delete this sample")
                .accessibilityLabel("Delete sample")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(hovering ? Theme.accent(hue).opacity(0.5) : Theme.hairline, lineWidth: 1)
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .transition(.asymmetric(
            insertion: .scale(scale: 0.4).combined(with: .opacity),
            removal: .scale(scale: 0.6).combined(with: .opacity)))
    }
}

struct AddSampleTile: View {
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                Text("Add samples")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(hovering ? Color.white : Theme.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.06 : 0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help("Record more samples for this gesture")
    }
}
