import SwiftUI
import AppKit
import SigilCore

// MARK: - Try-it model

final class TryItModel: ObservableObject {
    @Published var drawn: Drawing? = nil
    @Published var count: Int = 0

    func capture(_ d: Drawing) {
        guard Recognizer.isDrawable(d) else { return }
        drawn = d
        count += 1
    }
}

// MARK: - Onboarding

struct OnboardingView: View {
    var onFinish: () -> Void

    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine
    @AppStorage("trigger") private var triggerRaw: String = TriggerKey.option.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page: Int = 0
    @State private var forward: Bool = true
    @State private var selected: Set<String> = Set(["check", "circle", "t", "l"])

    private let pageCount: Int = 3

    private var trigger: TriggerKey { Theme.trigger(triggerRaw) }

    var body: some View {
        ZStack {
            Theme.bg
            VStack(spacing: 0) {
                pageContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
        }
        .frame(width: 720, height: 520)
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let ins: Edge = forward ? .trailing : .leading
        let rem: Edge = forward ? .leading : .trailing
        return .asymmetric(insertion: .move(edge: ins).combined(with: .opacity),
                           removal: .move(edge: rem).combined(with: .opacity))
    }

    @ViewBuilder
    private var pageContent: some View {
        ZStack {
            if page == 0 {
                WelcomePage(trigger: trigger)
                    .transition(pageTransition)
            } else if page == 1 {
                TryItPage(trigger: trigger)
                    .transition(pageTransition)
            } else {
                StarterPage(selected: $selected)
                    .transition(pageTransition)
            }
        }
        .clipped()
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack {
            Button("Skip") { onFinish() }
                .buttonStyle(.plain)
                .font(.body)
                .foregroundStyle(Color.secondary)
                .keyboardShortcut(.cancelAction)
                .help("Skip setup — you can add gestures any time")
                .frame(width: 160, alignment: .leading)

            Spacer()
            pageDots
            Spacer()

            HStack(spacing: 10) {
                if page > 0 {
                    Button { go(to: page - 1) } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(SigilButtonStyle())
                    .accessibilityLabel("Back")
                }
                primaryButton
            }
            .frame(width: 160, alignment: .trailing)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<pageCount, id: \.self) { i in
                Circle()
                    .fill(i == page ? Color.accentColor : Color.primary.opacity(0.2))
                    .frame(width: 7, height: 7)
            }
        }
        .animation(Theme.spring, value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(pageCount)")
    }

    @ViewBuilder
    private var primaryButton: some View {
        if page < pageCount - 1 {
            Button { go(to: page + 1) } label: {
                Text(page == 0 ? "Get Started" : "Continue")
            }
            .buttonStyle(SigilButtonStyle(prominent: true))
            .keyboardShortcut(.defaultAction)
        } else {
            Button { finishWithSelection() } label: {
                Text(addLabel)
            }
            .buttonStyle(SigilButtonStyle(prominent: true))
            .keyboardShortcut(.defaultAction)
        }
    }

    private var chosenTemplates: [StarterTemplate] {
        StarterTemplates.all.filter { selected.contains($0.id) && !sigilTemplateIsAdded($0, in: store.gestures) }
    }

    private var addLabel: String {
        let n = chosenTemplates.count
        if n == 0 { return "Finish" }
        return n == 1 ? "Add 1 gesture" : "Add \(n) gestures"
    }

    private func go(to newPage: Int) {
        forward = newPage > page
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.softSpring) { page = newPage }
    }

    private func finishWithSelection() {
        for t in chosenTemplates { store.add(t.makeGesture()) }
        onFinish()
    }
}

// MARK: - Page 1 · Welcome

private struct WelcomePage: View {
    let trigger: TriggerKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index: Int = 0

    private let cycle: [StarterTemplate] = Array(StarterTemplates.all.prefix(5))
    private let timer = Timer.publish(every: 3.6, on: .main, in: .common).autoconnect()

    private var current: StarterTemplate {
        cycle.isEmpty ? StarterTemplates.all[0] : cycle[index % cycle.count]
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            AnimatedGlyph(drawing: current.samples.first ?? [], hue: current.hue, lineWidth: 5, autoplay: true)
                .id(current.id)
                .padding(18)
                .frame(width: 200, height: 200 / CGFloat(Ink.trackpadAspect) * 1.25)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.tint(current.hue).opacity(0.14)))
                .animation(.easeInOut(duration: 0.5), value: index)
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("Draw it. Done.")
                    .font(.largeTitle.weight(.bold))
                Text("Hold \(trigger.symbol), sketch a shape on your trackpad, and let go. Sigil runs whatever you’ve taught that shape to do.")
                    .font(.body)
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)
            }

            Text("Everything stays on your Mac.")
                .font(.caption)
                .foregroundStyle(Color.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 40)
        .onReceive(timer) { _ in
            if !reduceMotion { index += 1 }
        }
    }
}

// MARK: - Page 2 · Try it

private struct TryItPage: View {
    let trigger: TriggerKey

    @EnvironmentObject var engine: DrawingEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var model = TryItModel()

    private let hue: Double = 0.38

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Give it a try")
                    .font(.title.weight(.bold))
                Text("Nothing will run — this is just for practice.")
                    .font(.body)
                    .foregroundStyle(Color.secondary)
            }

            canvas
                .frame(width: 430)

            footer
                .frame(height: 44)
        }
        .padding(.horizontal, 40)
        .padding(.top, 10)
        .onAppear { startRecording() }
        .onDisappear { engine.endRecording() }
    }

    private func startRecording() {
        let m = model
        engine.beginRecording { d in
            DispatchQueue.main.async { m.capture(d) }
        }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel)
            LiveCanvas(live: engine.live, hue: hue, lineWidth: 5)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let d = model.drawn, !engine.drawing {
                GlyphView(drawing: d, hue: hue, lineWidth: 5)
                    .padding(26)
                    .transition(.opacity)
            }
        }
        .aspectRatio(CGFloat(Ink.trackpadAspect), contentMode: .fit)
        .animation(.easeOut(duration: 0.2), value: engine.drawing)
        .accessibilityLabel("Practice drawing area")
    }

    @ViewBuilder
    private var footer: some View {
        if !engine.trackpadAvailable {
            HStack(spacing: 10) {
                Image(systemName: "hand.point.up.left")
                    .foregroundStyle(Color.orange)
                Text("No trackpad found right now. Sigil works with a Mac’s built-in trackpad or a Magic Trackpad — you can carry on and set up your gestures anyway.")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: 480)
        } else if model.drawn != nil && !engine.drawing {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text("That’s all there is to it.")
                    .font(.headline)
                Button("Try again") {
                    withAnimation(Theme.spring) { model.drawn = nil }
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
            }
            .transition(.opacity)
        } else {
            Text("Hold \(trigger.symbol) and draw anything on your trackpad.")
                .font(.body)
                .foregroundStyle(Color.secondary)
        }
    }
}

// MARK: - Page 3 · Starter set

private struct StarterPage: View {
    @Binding var selected: Set<String>
    @EnvironmentObject var store: GestureStore

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("Pick a starter set")
                    .font(.title.weight(.bold))
                Text("Add a few ready-made gestures now. You can add your own shapes later.")
                    .font(.body)
                    .foregroundStyle(Color.secondary)
            }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(StarterTemplates.all) { t in
                        StarterCard(template: t,
                                    alreadyAdded: sigilTemplateIsAdded(t, in: store.gestures),
                                    isOn: selected.contains(t.id)) {
                            toggle(t.id)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 10)
    }

    private func toggle(_ id: String) {
        withAnimation(Theme.spring) {
            if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
        }
    }
}

private struct StarterCard: View {
    let template: StarterTemplate
    let alreadyAdded: Bool
    let isOn: Bool
    let onTap: () -> Void
    @State private var hovering: Bool = false

    private var on: Bool { isOn && !alreadyAdded }

    var body: some View {
        Button(action: onTap) {
            TemplateCardBody(template: template)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.tint(template.hue).opacity(hovering && !alreadyAdded ? 0.20 : 0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(on ? 0.55 : 0), lineWidth: 1.5)
                )
                .overlay(alignment: .topTrailing) { badge }
                .opacity(alreadyAdded ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(alreadyAdded)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .animation(Theme.spring, value: on)
        .accessibilityLabel("\(template.name), \(template.action.title)")
        .accessibilityValue(alreadyAdded ? "Already added" : (on ? "Selected" : "Not selected"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var badge: some View {
        if alreadyAdded {
            Text("Added")
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .padding(8)
        } else {
            Image(systemName: "checkmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .symbolEffect(.bounce, value: on)
                .opacity(on ? 1 : 0)
                .padding(8)
        }
    }
}
