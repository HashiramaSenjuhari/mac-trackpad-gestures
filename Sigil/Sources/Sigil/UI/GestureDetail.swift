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
                sentenceBar(g)
                heroCard(g)
                TestItPanel(gesture: g, trigger: Theme.trigger(triggerRaw))
                shapeSection(g)
                whereSection(g)
                doesSection(g)
                appearanceSection(g)
                dangerSection(g)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Sentence (logic preview)

    private func sentenceBar(_ g: Gesture) -> some View {
        ActionSentence(gesture: g, trigger: Theme.trigger(triggerRaw))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.accentSoft(g.hue).opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.accent(g.hue).opacity(0.28), lineWidth: 1)
            )
            .opacity(g.enabled ? 1 : 0.5)
            .accessibilityElement(children: .combine)
    }

    // MARK: Hero

    private func heroCard(_ g: Gesture) -> some View {
        HStack(alignment: .center, spacing: 26) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.55))
                DottedGrid(spacing: 20, dot: 1.3, opacity: 0.09)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                AnimatedGlyph(drawing: g.samples.last ?? [], hue: g.hue, lineWidth: 5, autoplay: heroAutoplay)
                    .padding(14)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.accent(g.hue).opacity(0.25), lineWidth: 1)
            }
            .frame(width: 300, height: 300 / CGFloat(Ink.trackpadAspect))
            .shadow(color: Theme.accent(g.hue).opacity(0.18), radius: 22)
            .help("Hover to replay how this shape is drawn")
            .accessibilityLabel("Preview of the \(g.name) shape")

            VStack(alignment: .leading, spacing: 12) {
                TextField("Gesture name", text: nameBinding)
                    .textFieldStyle(.plain)
                    .font(Theme.rounded(34))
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

    // MARK: 1 · Shape

    private func shapeSection(_ g: Gesture) -> some View {
        DetailSection(number: 1, title: "Shape", subtitle: "\(g.samples.count) of 8 samples") {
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
            if g.samples.count < 3 {
                Text("Add a few more samples so Sigil can recognise this gesture reliably.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
            }
        }
    }

    // MARK: 2 · Where

    private func whereSection(_ g: Gesture) -> some View {
        DetailSection(number: 2, title: "Where", subtitle: "Which apps it works in") {
            ScopePicker(scope: scopeBinding)
        }
    }

    // MARK: 3 · Does

    private func doesSection(_ g: Gesture) -> some View {
        DetailSection(number: 3, title: "Does", subtitle: "What happens when you draw it") {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.accentSoft(g.hue))
                    Image(systemName: g.action.symbol)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Theme.accent(g.hue))
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(g.action.title)
                            .font(.system(size: 17, weight: .semibold))
                        if let keys = sigilKeycapText(for: g.action) {
                            KeycapRow(display: keys, size: 11)
                        }
                    }
                    Text(actionSubtitle(g.action))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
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

    // MARK: Appearance & danger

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

    private func dangerSection(_ g: Gesture) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Danger zone", symbol: "exclamationmark.triangle")
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Delete this gesture")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Its samples and settings are removed. This can’t be undone.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete…", systemImage: "trash")
                }
                .buttonStyle(SigilButtonStyle(destructive: true))
                .help("Delete this gesture")
            }
            .padding(14)
            .sigilCard(radius: 16)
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
    let number: Int
    let title: String
    var subtitle: String = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("\(number)")
                    .font(Theme.rounded(12))
                    .foregroundStyle(Color.black.opacity(0.8))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.white.opacity(0.85)))
                    .accessibilityHidden(true)
                Text(title)
                    .font(Theme.rounded(20, .semibold))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
                Spacer()
            }
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sigilCard(radius: 16)
        }
    }
}

// MARK: - Test it

/// Live check: draw the gesture with the trigger held and see it recognised right here.
struct TestItPanel: View {
    let gesture: Gesture
    let trigger: TriggerKey

    @EnvironmentObject var engine: DrawingEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Outcome: Equatable {
        case hit(confidence: Double)
        case other(name: String)
        case miss
    }

    @State private var outcome: Outcome? = nil
    @State private var tick: Int = 0
    @State private var token: Int = 0

    private let green = Color(red: 0.35, green: 0.85, blue: 0.55)

    var body: some View {
        HStack(spacing: 14) {
            icon
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(titleColor)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            if engine.drawing {
                Text("Drawing…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent(gesture.hue))
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isHit ? green.opacity(0.10) : Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isHit ? green.opacity(0.4) : Theme.hairline, lineWidth: 1)
        )
        .animation(Theme.spring, value: outcome)
        .onChange(of: engine.result) { _, r in handle(r) }
        .accessibilityElement(children: .combine)
    }

    private var isHit: Bool {
        if case .hit = outcome { return true }
        return false
    }

    private var icon: some View {
        ZStack {
            Circle().fill(isHit ? green.opacity(0.18) : Color.white.opacity(0.06))
            Image(systemName: iconName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isHit ? green : Theme.secondary)
                .symbolEffect(.bounce, value: reduceMotion ? 0 : tick)
        }
        .frame(width: 38, height: 38)
    }

    private var iconName: String {
        switch outcome {
        case .hit: return "checkmark"
        case .other: return "arrow.triangle.swap"
        case .miss: return "questionmark"
        case nil: return "hand.draw"
        }
    }

    private var title: String {
        switch outcome {
        case .hit(let c): return "Recognised · \(Int((c * 100).rounded()))% match"
        case .other(let n): return "That looked like “\(n)”"
        case .miss: return "Not recognised"
        case nil: return "Test it"
        }
    }

    private var titleColor: Color {
        isHit ? green : Color.white
    }

    private var detail: String {
        switch outcome {
        case .hit: return "Nice — this gesture works. Its action will have run too unless Practice mode is on."
        case .other: return "Add more samples to tell the two shapes apart."
        case .miss: return "Try drawing it a little larger, or add another sample."
        case nil: return "Hold \(trigger.symbol) and draw it anywhere."
        }
    }

    private func handle(_ r: DrawResult?) {
        guard let r = r else { return }
        switch r {
        case .matched(let id, let name, let c, _):
            if id == gesture.id {
                outcome = .hit(confidence: c)
                tick += 1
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
