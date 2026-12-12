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
            RadialGradient(colors: [Theme.accent(heroHue).opacity(0.16), Color.clear],
                           center: .top, startRadius: 0, endRadius: 420)
                .animation(.easeInOut(duration: 0.6), value: page)
            VStack(spacing: 0) {
                pageContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
        }
        .frame(width: 720, height: 520)
    }

    private var heroHue: Double {
        switch page {
        case 0: return 0.58
        case 1: return 0.38
        default: return 0.80
        }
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
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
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
                Capsule()
                    .fill(i == page ? Theme.accent(heroHue) : Color.white.opacity(0.2))
                    .frame(width: i == page ? 22 : 7, height: 7)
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
                Label(page == 0 ? "Get Started" : "Continue", systemImage: "arrow.right")
            }
            .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(heroHue)))
            .keyboardShortcut(.defaultAction)
        } else {
            Button { finishWithSelection() } label: {
                Text(addLabel)
            }
            .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(heroHue)))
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
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.black.opacity(0.55))
                DottedGrid(spacing: 20, dot: 1.3, opacity: 0.09)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                AnimatedGlyph(drawing: current.samples.first ?? [], hue: current.hue, lineWidth: 6, autoplay: true)
                    .id(current.id)
                    .padding(18)
                    .transition(.opacity)
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.accent(current.hue).opacity(0.3), lineWidth: 1)
            }
            .frame(width: 230, height: 230 / CGFloat(Ink.trackpadAspect) * 1.25)
            .shadow(color: Theme.accent(current.hue).opacity(0.3), radius: 30)
            .animation(.easeInOut(duration: 0.5), value: index)
            .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("Draw it. Done.")
                    .font(Theme.rounded(44))
                Text("Hold \(trigger.symbol), sketch a shape on your trackpad, and let go. Sigil runs whatever you’ve taught that shape to do.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 430)
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                Text("Everything stays on your Mac.")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.tertiary)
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
    @State private var celebrate: Bool = false

    private let hue: Double = 0.38

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Give it a try")
                    .font(Theme.rounded(30))
                Text("Nothing will run — this is just for practice.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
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
        .onChange(of: model.count) { _, _ in
            celebrate = false
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.45, dampingFraction: 0.55)) {
                celebrate = true
            }
        }
    }

    private func startRecording() {
        let m = model
        engine.beginRecording { d in
            DispatchQueue.main.async { m.capture(d) }
        }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.6))
            DottedGrid()
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            LiveCanvas(live: engine.live, hue: hue, lineWidth: 6)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            if let d = model.drawn, !engine.drawing {
                GlyphView(drawing: d, hue: hue, lineWidth: 6, glow: 1)
                    .padding(26)
                    .scaleEffect(celebrate ? 1 : 0.6)
                    .opacity(celebrate ? 1 : 0)
                    .transition(.opacity)
            }

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(engine.drawing ? AnyShapeStyle(Theme.gradient(hue)) : AnyShapeStyle(Theme.hairline),
                              lineWidth: engine.drawing ? 2.5 : 1)
        }
        .aspectRatio(CGFloat(Ink.trackpadAspect), contentMode: .fit)
        .shadow(color: Theme.accent(hue).opacity(engine.drawing || model.drawn != nil ? 0.35 : 0), radius: 26)
        .animation(.easeOut(duration: 0.2), value: engine.drawing)
        .accessibilityLabel("Practice drawing area")
    }

    @ViewBuilder
    private var footer: some View {
        if !engine.trackpadAvailable {
            HStack(spacing: 10) {
                Image(systemName: "hand.point.up.left")
                    .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
                Text("No trackpad found right now. Sigil works with a Mac’s built-in trackpad or a Magic Trackpad — you can carry on and set up your gestures anyway.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: 480)
        } else if model.drawn != nil && !engine.drawing {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.accent(hue))
                    .scaleEffect(celebrate ? 1 : 0.3)
                Text("That’s all there is to it.")
                    .font(Theme.rounded(20, .semibold))
                Button("Try again") {
                    withAnimation(Theme.spring) { model.drawn = nil; celebrate = false }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondary)
            }
            .transition(.opacity)
        } else {
            HStack(spacing: 8) {
                Text("Hold")
                Text(trigger.symbol)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.14)))
                Text("and draw anything on your trackpad")
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.85))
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
                    .font(Theme.rounded(30))
                Text("Add a few ready-made gestures now. You can add your own shapes later.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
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
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(on ? Theme.accentSoft(template.hue) : Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(on ? Theme.accent(template.hue).opacity(0.8)
                                         : (hovering ? Color.white.opacity(0.25) : Theme.hairline),
                                      lineWidth: on ? 1.5 : 1)
                )
                .overlay(alignment: .topTrailing) { badge }
                .opacity(alreadyAdded ? 0.55 : 1)
                .scaleEffect(hovering && !alreadyAdded ? 1.02 : 1)
        }
        .buttonStyle(.plain)
        .disabled(alreadyAdded)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .accessibilityLabel("\(template.name), \(template.action.title)")
        .accessibilityValue(alreadyAdded ? "Already added" : (on ? "Selected" : "Not selected"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var badge: some View {
        if alreadyAdded {
            Text("Added")
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .padding(8)
        } else {
            ZStack {
                Circle()
                    .fill(on ? Theme.accent(template.hue) : Color.black.opacity(0.5))
                    .frame(width: 20, height: 20)
                Circle()
                    .strokeBorder(on ? Color.clear : Color.white.opacity(0.3), lineWidth: 1)
                    .frame(width: 20, height: 20)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(8)
        }
    }
}
