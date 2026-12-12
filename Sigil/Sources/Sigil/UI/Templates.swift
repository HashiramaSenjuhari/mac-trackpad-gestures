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
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .foregroundStyle(Theme.accent(hue))
                .frame(width: 16)
            Text(action.title)
                .font(.system(size: compact ? 12 : 13, weight: .medium))
                .foregroundStyle(Theme.text.opacity(0.88))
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
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.5))
                DottedGrid(spacing: 16, dot: 1.1, opacity: 0.08)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                AnimatedGlyph(drawing: template.samples.first ?? [],
                              hue: template.hue,
                              lineWidth: 3.5,
                              autoplay: autoplay)
                    .padding(10)
            }
            .aspectRatio(1.45, contentMode: .fit)

            VStack(alignment: .leading, spacing: 5) {
                Text(template.name)
                    .font(Theme.rounded(17, .semibold))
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

    private let columns: [GridItem] = [GridItem(.adaptive(minimum: 210, maximum: 260), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                LazyVGrid(columns: columns, spacing: 16) {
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
                .font(Theme.rounded(30))
            Text("Ready-made gestures. Add one, hold ⌥ and draw it — it works straight away.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
        }
    }

    private var hint: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .foregroundStyle(Theme.accent(Theme.defaultHue))
            Text("Templates are a starting point. Open a gesture and add a few of your own samples — Sigil then recognises your handwriting, not ours.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sigilCard(radius: 14)
    }
}

private struct TemplateGalleryCard: View {
    let template: StarterTemplate
    let added: Bool
    let onAdd: () -> Void
    @State private var hovering: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TemplateCardBody(template: template)
            HStack {
                Spacer()
                if added {
                    Label("Added", systemImage: "checkmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.brandLight)
                        .accessibilityLabel("\(template.name) already added")
                } else {
                    Button(action: onAdd) {
                        Label("Add", systemImage: "plus")
                    }
                    .buttonStyle(SigilButtonStyle(prominent: true, tint: Theme.accent(template.hue)))
                    .accessibilityLabel("Add \(template.name) gesture")
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(hovering ? Theme.accent(template.hue).opacity(0.45) : Theme.hairline, lineWidth: 1)
        )
        .shadow(color: Theme.accent(template.hue).opacity(hovering ? 0.18 : 0), radius: 16)
        .scaleEffect(hovering ? 1.015 : 1)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(Theme.spring, value: added)
        .accessibilityElement(children: .contain)
    }
}
