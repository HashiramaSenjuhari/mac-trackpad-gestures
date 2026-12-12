import SwiftUI
import AppKit
import SigilCore

// MARK: - Shared helpers

/// The key combo an action presses, if it is a keystroke-style action ("⌃⌘F"); nil otherwise.
func sigilKeycapText(for action: GestureAction) -> String? {
    switch action {
    case .keystroke(_, _, let d):
        return d.isEmpty ? nil : d
    case .system(let s):
        if case .keys(let k) = s.implementation { return k.display }
        return nil
    default:
        return nil
    }
}

/// "Does" line used on cards: SF Symbol + action title + optional keycaps.
struct ActionSummaryLine: View {
    let action: GestureAction
    let hue: Double
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: action.symbol)
                .font(compact ? .caption : .subheadline)
                .foregroundStyle(Color.secondary)
                .frame(width: 16)
            Text(action.title)
                .font(compact ? .caption : .subheadline)
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            if let keys = sigilKeycapText(for: action) {
                KeycapRow(display: keys, size: 10)
                    .fixedSize()
                    .layoutPriority(1)
            }
        }
    }
}

/// Already-added check shared by Onboarding and Templates.
func sigilTemplateIsAdded(_ t: StarterTemplate, in gestures: [Gesture]) -> Bool {
    gestures.contains { $0.name == t.name && $0.action == t.action }
}

// MARK: - Card

/// Visual body of a template card (glyph on top, name + action below).
struct TemplateCardBody: View {
    let template: StarterTemplate
    var autoplay: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AnimatedGlyph(drawing: template.samples.first ?? [],
                          hue: template.hue,
                          lineWidth: 3,
                          autoplay: autoplay)
                .padding(10)
                .aspectRatio(1.45, contentMode: .fit)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 3) {
                Text(template.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                ActionSummaryLine(action: template.action, hue: template.hue, compact: true)
            }
        }
    }
}

// MARK: - Templates page

struct TemplatesView: View {
    @EnvironmentObject var store: GestureStore
    @EnvironmentObject var engine: DrawingEngine

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 210, maximum: 260), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(StarterTemplates.all) { t in
                        TemplateGalleryCard(template: t,
                                     added: sigilTemplateIsAdded(t, in: store.gestures)) {
                            withAnimation(Theme.spring) { store.add(t.makeGesture()) }
                        }
                    }
                }
                hint
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Templates")
                .font(.largeTitle.weight(.bold))
            Text("Ready-made gestures. Add one, hold ⌥ and draw it — it works straight away.")
                .font(.body)
                .foregroundStyle(Color.secondary)
        }
    }

    private var hint: some View {
        Text("Templates are a starting point. Open a gesture and add a few of your own samples — Sigil then recognizes your handwriting, not ours.")
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TemplateGalleryCard: View {
    let template: StarterTemplate
    let added: Bool
    let onAdd: () -> Void
    @State private var hovering: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TemplateCardBody(template: template)
            HStack {
                Spacer()
                if added {
                    Label("Added", systemImage: "checkmark")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .accessibilityLabel("\(template.name) already added")
                } else {
                    Button(action: onAdd) {
                        Text("Add")
                    }
                    .buttonStyle(SigilButtonStyle())
                    .controlSize(.small)
                    .accessibilityLabel("Add \(template.name) gesture")
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? Theme.panelRaised : Theme.panel)
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityElement(children: .contain)
    }
}
