import SwiftUI
import AppKit
import SigilCore

struct GestureDetailView: View {
    let id: UUID
    var autoOpenPicker: Bool = false
    var onDelete: () -> Void

    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showPicker: Bool = false
    @State private var showAddSamples: Bool = false
    @State private var confirmDelete: Bool = false
    @State private var heroAutoplay: Bool = true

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

    private var scopeBinding: Binding<[String]> {
        binding(\.scope, [String]())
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
            if reduceMotion { heroAutoplay = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { heroAutoplay = false }
        }
    }


    private func content(_ g: Gesture) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                headerRow(g)
                TestItPanel(gesture: g, trigger: Theme.trigger(triggerRaw))
                shapeSection(g)
                whereSection(g)
                actionSection(g)
                colorSection(g)
                deleteRow(g)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Header

    private func headerRow(_ g: Gesture) -> some View {
        HStack(alignment: .top, spacing: 16) {
            AnimatedGlyph(drawing: g.samples.last ?? [], hue: g.hue, lineWidth: 4, autoplay: heroAutoplay)
                .padding(10)
                .frame(width: 112, height: 112 / CGFloat(Ink.trackpadAspect))
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.tint(g.hue).opacity(0.14)))
                .animation(Theme.spring, value: Theme.snap(g.hue))
                .help("Hover to replay how this shape is drawn")
                .accessibilityLabel("Preview of the \(g.name) shape")

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    TextField("Gesture name", text: nameBinding)
                        .textFieldStyle(.plain)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                        .accessibilityLabel("Gesture name")
                    Toggle("Enabled", isOn: binding(\.enabled, true))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help("Paused gestures are ignored")
                }
                Text(usageLine(g))
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                ActionSentence(gesture: g, trigger: Theme.trigger(triggerRaw))
                    .foregroundStyle(Color.secondary)
                    .padding(.top, 4)
                    .opacity(g.enabled ? 1 : 0.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func usageLine(_ g: Gesture) -> String {
        let uses = "Used \(g.useCount) time\(g.useCount == 1 ? "" : "s")"
        if g.lastUsed == nil { return g.useCount == 0 ? "Never used" : uses }
        return uses
    }

    // MARK: Shape

    private func shapeSection(_ g: Gesture) -> some View {
        DetailSection(title: "Shape", subtitle: "\(g.samples.count) of 8 samples", symbol: "scribble.variable", tint: Color(nsColor: .systemPink)) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110, maximum: 140), spacing: 8)], spacing: 8) {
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
            ConsistencyMeter(samples: g.samples)
            if g.samples.count < 3 {
                Text("Add a few more samples so Sigil can recognize this gesture reliably.")
                    .font(.caption)
                    .foregroundStyle(Color.orange)
            }
        }
    }

    // MARK: Where

    private func whereSection(_ g: Gesture) -> some View {
        DetailSection(title: "Where", symbol: "macwindow", tint: Color(nsColor: .systemTeal)) {
            ScopePicker(scope: scopeBinding)
        }
    }

    // MARK: Action

    private func actionSection(_ g: Gesture) -> some View {
        DetailSection(title: "Action", symbol: "bolt.fill", tint: Color(nsColor: .systemOrange)) {
            HStack(spacing: 12) {
                IconTile(symbol: g.action.symbol, color: Theme.actionColor(g.action), size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(g.action.title)
                            .font(.body)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let keys = sigilKeycapText(for: g.action) {
                            KeycapRow(display: keys, size: 11)
                                .fixedSize()
                        }
                    }
                    Text(actionSubtitle(g.action))
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                Spacer()
                Button("Change…") { showPicker = true }
                    .buttonStyle(SigilButtonStyle())
                    .help("Choose a different action")
            }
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

    // MARK: Color

    private func colorSection(_ g: Gesture) -> some View {
        DetailSection(title: "Color", symbol: "paintpalette", tint: Color(nsColor: .systemPurple)) {
            HueSwatches(hue: binding(\.hue, Theme.defaultHue))
        }
    }

    // MARK: Delete

    private func deleteRow(_ g: Gesture) -> some View {
        HStack {
            Spacer()
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Text("Delete Gesture…")
            }
            .buttonStyle(SigilButtonStyle(destructive: true))
            .help("Delete this gesture. Its samples and settings are removed.")
        }
        .confirmationDialog("Delete “\(g.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Gesture", role: .destructive) { onDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can’t be undone.")
        }
    }
}

// MARK: - Section container

struct DetailSection<Content: View>: View {
    let title: String
    var subtitle: String = ""
    var symbol: String? = nil
    var tint: Color = Color.accentColor
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let symbol = symbol {
                    IconTile(symbol: symbol, color: tint, size: 18)
                }
                Text(title)
                    .font(.headline)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sigilCard(radius: 10)
        }
    }
}

// MARK: - Test it

/// Live check: draw the gesture with the trigger held and see it recognized right here.
struct TestItPanel: View {
    let gesture: Gesture
    let trigger: TriggerKey

    @EnvironmentObject var engine: DrawingEngine

    private enum Outcome: Equatable {
        case hit(confidence: Double)
        case other(name: String)
        case miss
    }

    @State private var outcome: Outcome? = nil
    @State private var token: Int = 0
    @State private var bounce: Int = 0

    var body: some View {
        HStack(spacing: 8) {
            if isHit {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.tint(gesture.hue))
                    .symbolEffect(.bounce, value: bounce)
                    .onAppear { bounce += 1 }
            } else {
                Image(systemName: "hand.draw")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sigilCard(radius: 10)
        .animation(Theme.spring, value: outcome)
        .onChange(of: engine.result) { _, r in handle(r) }
        .accessibilityElement(children: .combine)
    }

    private var isHit: Bool {
        if case .hit = outcome { return true }
        return false
    }

    private var title: String {
        switch outcome {
        case .hit(let c): return "Recognized · \(Int((c * 100).rounded()))%"
        case .other(let n): return "That looked like “\(n)”"
        case .miss: return "Not recognized"
        case nil: return "Hold \(trigger.symbol) and draw it to test"
        }
    }

    private func handle(_ r: DrawResult?) {
        guard let r = r else { return }
        switch r {
        case .matched(let id, let name, let c, _):
            if id == gesture.id {
                outcome = .hit(confidence: c)
            } else {
                outcome = .other(name: name)
            }
        case .rejected:
            outcome = .miss
        }
        token += 1
        let mine = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            if token == mine { outcome = nil }
        }
    }
}

// MARK: - Pieces

struct StatLine: View {
    let symbol: String
    let text: Text

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.caption)
                .frame(width: 14)
                .foregroundStyle(Theme.tertiary)
            text
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
    }
}

/// All samples overlaid faintly, the latest one solid.
struct GhostPreview: View {
    let samples: [Drawing]
    let hue: Double

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.panel)
            ForEach(Array(samples.enumerated()), id: \.offset) { pair in
                let isLast = pair.offset == samples.count - 1
                GlyphView(drawing: pair.element,
                          hue: hue,
                          lineWidth: isLast ? 5 : 3,
                          opacity: isLast ? 1.0 : 0.22)
                    .aspectRatio(1, contentMode: .fit)
                    .padding(6)
            }
            if samples.isEmpty {
                Text("No samples yet")
                    .font(.subheadline)
                    .foregroundStyle(Theme.tertiary)
            }
        }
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
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.tint(hue).opacity(hovering ? 0.20 : 0.12))
            GlyphView(drawing: drawing, hue: hue, lineWidth: 3)
                .aspectRatio(1, contentMode: .fit)
                .padding(8)
            if hovering, let onDelete = onDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.secondary)
                }
                .buttonStyle(.plain)
                .padding(5)
                .help("Delete this sample")
                .accessibilityLabel("Delete sample")
                .transition(.opacity)
            }
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .transition(.opacity)
    }
}

struct AddSampleTile: View {
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.body)
                Text("Add samples")
                    .font(.caption)
            }
            .foregroundStyle(Color.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovering ? Theme.panelRaised : Theme.panel)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help("Record more samples for this gesture")
    }
}
