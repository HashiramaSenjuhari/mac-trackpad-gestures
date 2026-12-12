import SwiftUI
import AppKit
import SigilCore

// MARK: - Model

final class RecorderModel: ObservableObject {
    @Published var samples: [Drawing] = []
    @Published var flashTick: Int = 0
    @Published var hint: String? = nil
    var limit: Int = 8

    func capture(_ d: Drawing) {
        guard Recognizer.isDrawable(d) else {
            hint = "That one was too short — draw a bigger shape."
            return
        }
        guard samples.count < limit else {
            hint = "You’ve reached the maximum number of samples."
            return
        }
        hint = nil
        withAnimation(Theme.spring) { samples.append(d) }
        flashTick += 1
    }

    func undoLast() {
        guard !samples.isEmpty else { return }
        withAnimation(Theme.spring) { _ = samples.removeLast() }
        hint = nil
    }

    func remove(at index: Int) {
        guard samples.indices.contains(index) else { return }
        withAnimation(Theme.spring) { _ = samples.remove(at: index) }
    }
}

// MARK: - Sheet

struct RecorderSheet: View {
    let existingID: UUID?
    var demo: Bool = false
    var presetAction: GestureAction? = nil
    var onCreated: (UUID) -> Void

    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = RecorderModel()
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue

    @State private var step: Int = 1
    @State private var name: String = ""
    @State private var hue: Double = Theme.defaultHue
    @State private var action: GestureAction = GestureAction.none
    @State private var scope: [String] = []

    private let requiredSamples = 3

    private var existing: Gesture? {
        if let id = existingID { return store.gesture(id) }
        return nil
    }

    private var displayHue: Double { existing?.hue ?? hue }

    private var allSamples: [Drawing] { (existing?.samples ?? []) + model.samples }

    private var canContinue: Bool {
        if existingID == nil { return model.samples.count >= requiredSamples }
        return !model.samples.isEmpty
    }

    var body: some View {
        Group {
            if step == 1 {
                captureStep
            } else {
                detailsStep
            }
        }
        .background(Theme.bg)
        .onAppear { onAppearSetup() }
        .onDisappear { engine.endRecording() }
        .onChange(of: step) { _, newStep in
            if newStep == 1 { startRecording() } else { engine.endRecording() }
        }
    }

    // MARK: Lifecycle

    private func startRecording() {
        let m = model
        engine.beginRecording { drawing in
            DispatchQueue.main.async { m.capture(drawing) }
        }
    }

    private func onAppearSetup() {
        model.limit = max(0, 8 - (existing?.samples.count ?? 0))
        if existingID == nil {
            hue = Theme.hues[store.gestures.count % Theme.hues.count]
            if let p = presetAction { action = p }
        }
        startRecording()
        if demo {
            let t = DemoData.sampleInk("T")
            model.samples = [t, t]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                engine.debugShow(ink: t, result: nil, overlay: false)
            }
        }
    }

    // MARK: Step 1 — capture

    private var captureStep: some View {
        VStack(spacing: 16) {
            header(title: existingID == nil ? "New Gesture" : "Add Samples to “\(existing?.name ?? "")”",
                   subtitle: existingID == nil
                       ? "Step 1 of 2 · Draw your shape a few times so Sigil learns it."
                       : "Draw the shape again — more samples make recognition steadier.")

            RecorderCanvas(hue: displayHue,
                           triggerSymbol: Theme.trigger(triggerRaw).symbol,
                           flashTick: model.flashTick)
                .overlay(alignment: .topLeading) {
                    StrokeBadge(live: engine.live, hue: displayHue)
                        .padding(12)
                }
                .frame(maxWidth: 580)

            HStack(alignment: .center, spacing: 10) {
                SampleTray(model: model,
                           hue: displayHue,
                           placeholders: placeholderCount)
                Button {
                    model.undoLast()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SigilButtonStyle())
                .keyboardShortcut("z", modifiers: .command)
                .disabled(model.samples.isEmpty)
                .help("Undo last sample (⌘Z)")
                .accessibilityLabel("Undo last sample")
            }

            infoRow

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(SigilButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if existingID == nil {
                    Button {
                        withAnimation(Theme.softSpring) { step = 2 }
                    } label: {
                        Label("Continue", systemImage: "arrow.right")
                    }
                    .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(displayHue)))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canContinue)
                } else {
                    Button {
                        commitExisting()
                    } label: {
                        Text(model.samples.count == 1 ? "Add 1 Sample" : "Add \(model.samples.count) Samples")
                    }
                    .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(displayHue)))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canContinue)
                }
            }
        }
        .padding(24)
        .frame(width: 660)
    }

    private var placeholderCount: Int {
        if existingID == nil { return max(0, requiredSamples - model.samples.count) }
        return model.samples.isEmpty ? 1 : 0
    }

    private var infoRow: some View {
        let conflict: Gesture? = model.samples.isEmpty
            ? nil
            : store.similarGesture(to: model.samples, excluding: existingID, maxScore: Prefs.maxScore)
        return VStack(spacing: 8) {
            ConsistencyMeter(samples: allSamples)
            if let c = conflict {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text("Looks a lot like “\(c.name)” — they may get mixed up.")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
                .transition(.opacity)
            }
            if let hint = model.hint {
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: 44)
        .animation(Theme.spring, value: conflict?.id)
        .animation(Theme.spring, value: model.hint)
    }

    private func commitExisting() {
        if var g = existing {
            g.samples.append(contentsOf: model.samples)
            store.update(g)
        }
        dismiss()
    }

    // MARK: Step 2 — name, color, action

    private var detailsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            header(title: "Name & Action",
                   subtitle: "Step 2 of 2 · Name it, choose where it works, then pick what it does.")

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    nameCard
                    whereCard
                    Spacer(minLength: 0)
                }
                .frame(width: 320)

                ActionPicker(action: $action, hue: hue)
                    .frame(height: 380)
            }

            ActionSentence(gesture: previewGesture, trigger: Theme.trigger(triggerRaw))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft(hue).opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.accent(hue).opacity(0.28), lineWidth: 1))

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(SigilButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button {
                    withAnimation(Theme.softSpring) { step = 1 }
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(SigilButtonStyle())
                Spacer()
                Button("Create Gesture") { create() }
                    .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(hue)))
                    .keyboardShortcut(.defaultAction)
                    .disabled(action.isIncomplete)
            }
        }
        .padding(24)
        .frame(width: 960)
    }

    private var previewGesture: Gesture {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = trimmed.isEmpty ? "Gesture \(store.gestures.count + 1)" : String(trimmed.prefix(40))
        return Gesture(name: shown, action: action, samples: model.samples, hue: hue, scope: scope)
    }

    private var nameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft(hue))
                    GlyphView(drawing: model.samples.last ?? [], hue: hue, lineWidth: 3, glow: 0.6)
                        .padding(5)
                }
                .frame(width: 56, height: 56)

                TextField("Gesture name", text: $name)
                    .textFieldStyle(.plain)
                    .font(Theme.rounded(22))
                    .onChange(of: name) { _, v in
                        if v.count > 40 { name = String(v.prefix(40)) }
                    }
                    .accessibilityLabel("Gesture name")
            }
            HueSwatches(hue: $hue)
                .scaleEffect(0.8, anchor: .leading)
                .frame(height: 28, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sigilCard(radius: 16)
    }

    private var whereCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Where", symbol: "app.dashed")
            ScopePicker(scope: $scope)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sigilCard(radius: 16)
    }

    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "Gesture \(store.gestures.count + 1)" : String(trimmed.prefix(40))
        let g = Gesture(name: finalName, action: action, samples: model.samples, hue: hue, scope: scope)
        store.add(g)
        onCreated(g.id)
        dismiss()
    }

    // MARK: Header

    private func header(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.rounded(24))
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Canvas

struct RecorderCanvas: View {
    @EnvironmentObject var engine: DrawingEngine
    let hue: Double
    let triggerSymbol: String
    let flashTick: Int
    @State private var flash: Bool = false

    var body: some View {
        let active = engine.drawing
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.black.opacity(0.6))
            DottedGrid()
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            LiveCanvas(live: engine.live, hue: hue, lineWidth: 6)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            VStack {
                Spacer()
                if !active {
                    instruction
                        .padding(.bottom, 16)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.accent(hue).opacity(0.3))
                .opacity(flash ? 1 : 0)
                .allowsHitTesting(false)

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(active ? AnyShapeStyle(Theme.gradient(hue)) : AnyShapeStyle(Theme.hairline),
                              lineWidth: active ? 2.5 : 1)
        }
        .aspectRatio(CGFloat(Ink.trackpadAspect), contentMode: .fit)
        .shadow(color: Theme.accent(hue).opacity(active ? 0.4 : 0), radius: 26)
        .animation(.easeOut(duration: 0.2), value: active)
        .onChange(of: flashTick) { _, _ in
            flash = true
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.55)) { flash = false }
            }
        }
        .accessibilityLabel("Gesture drawing area")
    }

    private var instruction: some View {
        HStack(spacing: 8) {
            Text("Hold")
            Text(triggerSymbol)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.14)))
            Text("and draw on your trackpad — let go to capture")
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.8))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.white.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

// MARK: - Tray

struct SampleTray: View {
    @ObservedObject var model: RecorderModel
    let hue: Double
    let placeholders: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(model.samples.enumerated()), id: \.offset) { pair in
                    SampleTile(drawing: pair.element, hue: hue) {
                        model.remove(at: pair.offset)
                    }
                    .frame(width: 100, height: 76)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.3).combined(with: .opacity).combined(with: .offset(y: -80)),
                        removal: .scale(scale: 0.5).combined(with: .opacity)))
                }
                ForEach(0..<placeholders, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .frame(width: 100, height: 76)
                        .overlay(
                            Image(systemName: "scribble.variable")
                                .foregroundStyle(Theme.tertiary)
                        )
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
        }
        .frame(height: 88)
        .animation(Theme.spring, value: model.samples.count)
    }
}

// MARK: - Stroke badge

/// Shows "Stroke N" only while the user is mid-way through a multi-stroke shape.
/// Observes the high-frequency ink so the rest of the sheet does not re-render.
struct StrokeBadge: View {
    @ObservedObject var live: LiveInk
    let hue: Double

    var body: some View {
        let count: Int = (live.ink.last?.stroke ?? 0) + 1
        Group {
            if live.ink.count > 1 && count >= 2 {
                HStack(spacing: 8) {
                    Text("Stroke \(count)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accent(hue))
                    Text("Lift your finger between strokes · keep the key held")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: count)
        .allowsHitTesting(false)
    }
}
