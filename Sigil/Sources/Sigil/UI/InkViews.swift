import SwiftUI
import AppKit
import SigilCore

// MARK: - Geometry

enum InkGeometry {
    static func strokes(_ d: Drawing) -> [[InkPoint]] {
        var out: [[InkPoint]] = []
        var cur: [InkPoint] = []
        var lastStroke: Int? = nil
        for p in d {
            if let l = lastStroke, l != p.stroke {
                out.append(cur)
                cur = []
            }
            cur.append(p)
            lastStroke = p.stroke
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Raw trackpad coords (x → width, (1 − y) → height) mapped into `rect`.
    static func point(_ p: InkPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + CGFloat(p.x) * rect.width,
                y: rect.minY + CGFloat(1.0 - p.y) * rect.height)
    }

    /// Quad-curve smoothing through segment midpoints.
    static func smoothPath(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard pts.count >= 2 else { return path }
        path.move(to: pts[0])
        if pts.count == 2 {
            path.addLine(to: pts[1])
            return path
        }
        for i in 1..<(pts.count - 1) {
            let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
            path.addQuadCurve(to: mid, control: pts[i])
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }
}

// MARK: - InkCanvas

struct InkCanvas: View {
    var ink: Drawing
    var hue: Double = Theme.defaultHue
    var fingers: [Finger] = []
    var showPenTip: Bool = false
    var lineWidth: CGFloat = 5
    /// Glow strength multiplier; 0 disables the blur pass.
    var glow: CGFloat = 1   // neutral (black) halo strength; 0 = none
    var inset: CGFloat = 0
    var opacity: Double = 1

    var body: some View {
        Canvas { context, size in
            render(context, size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func render(_ context: GraphicsContext, _ size: CGSize) {
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
        let strokes = InkGeometry.strokes(ink)
        var paths: [Path] = []
        var dots: [CGPoint] = []
        for s in strokes {
            let pts: [CGPoint] = s.map { InkGeometry.point($0, in: rect) }
            if pts.count >= 2 {
                paths.append(InkGeometry.smoothPath(pts))
            } else if let one = pts.first {
                dots.append(one)
            }
        }

        let base = Theme.tint(hue)   // the gesture's own colour (Apple system palette)
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

        // Fingers: a quiet ring where each finger rests (like a touch indicator).
        for f in fingers {
            let c = CGPoint(x: rect.minX + CGFloat(f.x) * rect.width,
                            y: rect.minY + CGFloat(1.0 - f.y) * rect.height)
            let r: CGFloat = 12
            context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color.primary.opacity(0.25)), lineWidth: 1)
        }

        // Glow: a soft NEUTRAL halo (black, blurred, low opacity) — never coloured.
        // Reads as gentle depth on light backgrounds, a quiet lift on dark ones, and
        // keeps ink legible over any screen content. `glow` scales its strength.
        if glow > 0 {
            var halo = context
            halo.addFilter(.blur(radius: max(1.5, lineWidth * 1.1 * glow)))
            halo.opacity = min(0.6, 0.38 * Double(glow)) * opacity
            let haloStyle = StrokeStyle(lineWidth: lineWidth * (1.4 + 0.6 * glow), lineCap: .round, lineJoin: .round)
            for p in paths { halo.stroke(p, with: .color(Color.black), style: haloStyle) }
            for d in dots {
                let r = lineWidth * 1.2
                halo.fill(Path(ellipseIn: CGRect(x: d.x - r, y: d.y - r, width: r * 2, height: r * 2)), with: .color(Color.black))
            }
        }

        // Ink: one solid stroke in the accent colour — like Notes or Freeform.
        var core = context
        core.opacity = opacity
        for p in paths { core.stroke(p, with: .color(base), style: style) }
        for d in dots {
            let a = CGRect(x: d.x - lineWidth / 2, y: d.y - lineWidth / 2, width: lineWidth, height: lineWidth)
            core.fill(Path(ellipseIn: a), with: .color(base))
        }

        // Pen tip: a small solid dot.
        if showPenTip, let last = ink.last {
            let t = InkGeometry.point(last, in: rect)
            let r = lineWidth * 0.9
            context.fill(Path(ellipseIn: CGRect(x: t.x - r, y: t.y - r, width: r * 2, height: r * 2)),
                         with: .color(base))
        }
    }
}

// MARK: - GlyphView (thumbnails)

struct GlyphView: View {
    var drawing: Drawing
    var hue: Double = Theme.defaultHue
    var lineWidth: CGFloat = 3
    var glow: CGFloat = 0.8
    var opacity: Double = 1

    var body: some View {
        InkCanvas(ink: Ink.fitted(drawing), hue: hue, lineWidth: lineWidth, glow: glow, opacity: opacity)
    }
}

// MARK: - LiveCanvas

/// The only view that observes `LiveInk` — keeps 100 Hz updates out of everything else.
struct LiveCanvas: View {
    @ObservedObject var live: LiveInk
    var hue: Double = Theme.defaultHue
    var lineWidth: CGFloat = 5
    var showFingers: Bool = true
    /// Adds a soft neutral under-stroke so ink reads over any screen content.
    var legible: Bool = false

    var body: some View {
        InkCanvas(ink: live.ink,
                  hue: hue,
                  fingers: showFingers ? live.fingers : [],
                  showPenTip: !live.fingers.isEmpty && !live.ink.isEmpty,
                  lineWidth: lineWidth,
                  glow: legible ? 1.6 : 1)
    }
}

// MARK: - Overlay

struct InkOverlayView: View {
    @ObservedObject var engine: DrawingEngine
    let live: LiveInk
    @ObservedObject var store: GestureStore

    init(engine: DrawingEngine, live: LiveInk, store: GestureStore) {
        self.engine = engine
        self.live = live
        self.store = store
    }

    private var hue: Double {
        if let r = engine.result, case .matched(let id, _, _, _) = r, let g = store.gesture(id) {
            return g.hue
        }
        return Theme.defaultHue
    }

    private var visible: Bool { engine.drawing || engine.result != nil }

    var body: some View {
        GeometryReader { geo in
            let h = min(geo.size.height * 0.6, geo.size.width * 0.9 / CGFloat(Ink.trackpadAspect))
            let w = h * CGFloat(Ink.trackpadAspect)
            ZStack {
                // Just the ink on top of whatever is on screen — no vignette, no frame.
                LiveCanvas(live: live, hue: hue, lineWidth: 6, showFingers: false, legible: true)
                    .frame(width: w, height: h)
                    .opacity(visible ? 1 : 0)

                badge
                    .position(x: geo.size.width / 2, y: geo.size.height / 2 + h / 2 + 48)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeOut(duration: 0.18), value: visible)
        }
        .allowsHitTesting(false)
    }

    private func resultKey(_ r: DrawResult) -> String {
        switch r {
        case .matched(let id, _, let c, let p): return "m-\(id.uuidString)-\(c)-\(p)"
        case .rejected: return "rejected"
        }
    }

    @ViewBuilder
    private var badge: some View {
        if let r = engine.result {
            ResultBadge(result: r, hue: hue)
                .transition(.opacity)
                .id(resultKey(r))
        }
    }
}

struct ResultBadge: View {
    let result: DrawResult
    let hue: Double
    @State private var shown = false

    var body: some View {
        HStack(spacing: 8) {
            content
        }
        // Like the system volume/brightness HUD: material, quiet, fades in.
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(Color.primary)
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.18)) { shown = true }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch result {
        case .matched(_, let name, let confidence, let practice):
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.tint(hue)).symbolEffect(.bounce, value: name)
            Text(name)
            Text("\(Int((confidence * 100).rounded()))%")
                .foregroundStyle(Color.secondary)
            if practice {
                Text("Practice")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
        case .rejected:
            Image(systemName: "questionmark.circle").foregroundStyle(Color.white.opacity(0.7))
            Text("Not recognized")
        }
    }
}
