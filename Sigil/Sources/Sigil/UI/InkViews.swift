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
    var glow: CGFloat = 1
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

        let base = Theme.accent(hue)
        let deep = Theme.accentDeep(hue)
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

        // Finger halos
        for f in fingers {
            let c = CGPoint(x: rect.minX + CGFloat(f.x) * rect.width,
                            y: rect.minY + CGFloat(1.0 - f.y) * rect.height)
            let r: CGFloat = 22
            let area = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: area),
                         with: .radialGradient(Gradient(colors: [base.opacity(0.32), base.opacity(0.0)]),
                                               center: c, startRadius: 0, endRadius: r))
            context.stroke(Path(ellipseIn: area.insetBy(dx: 5, dy: 5)),
                           with: .color(base.opacity(0.45)), lineWidth: 1)
        }

        // Glow pass
        if glow > 0 {
            var glowCtx = context
            glowCtx.addFilter(.blur(radius: max(2, lineWidth * 1.8 * glow)))
            glowCtx.opacity = min(1, 0.85 * Double(glow) + 0.15) * opacity
            let glowStyle = StrokeStyle(lineWidth: lineWidth * 2.0, lineCap: .round, lineJoin: .round)
            for p in paths { glowCtx.stroke(p, with: .color(base), style: glowStyle) }
            for d in dots {
                let a = CGRect(x: d.x - lineWidth, y: d.y - lineWidth, width: lineWidth * 2, height: lineWidth * 2)
                glowCtx.fill(Path(ellipseIn: a), with: .color(base))
            }
        }

        var core = context
        core.opacity = opacity
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [base, deep]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY),
            endPoint: CGPoint(x: rect.maxX, y: rect.maxY))
        for p in paths { core.stroke(p, with: shading, style: style) }
        for d in dots {
            let a = CGRect(x: d.x - lineWidth / 2, y: d.y - lineWidth / 2, width: lineWidth, height: lineWidth)
            core.fill(Path(ellipseIn: a), with: shading)
        }

        // Thin highlight
        let hi = StrokeStyle(lineWidth: max(0.8, lineWidth * 0.28), lineCap: .round, lineJoin: .round)
        for p in paths { core.stroke(p, with: .color(Color.white.opacity(0.55)), style: hi) }

        // Pen tip
        if showPenTip, let last = ink.last {
            let t = InkGeometry.point(last, in: rect)
            let r = lineWidth * 1.3
            var tipGlow = context
            tipGlow.addFilter(.blur(radius: r * 1.4))
            tipGlow.fill(Path(ellipseIn: CGRect(x: t.x - r * 1.6, y: t.y - r * 1.6, width: r * 3.2, height: r * 3.2)),
                         with: .color(base))
            context.fill(Path(ellipseIn: CGRect(x: t.x - r, y: t.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color.white))
        }
    }
}

// MARK: - GlyphView (thumbnails)

struct GlyphView: View {
    var drawing: Drawing
    var hue: Double = Theme.defaultHue
    var lineWidth: CGFloat = 3
    var glow: CGFloat = 0.5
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

    var body: some View {
        InkCanvas(ink: live.ink,
                  hue: hue,
                  fingers: showFingers ? live.fingers : [],
                  showPenTip: !live.fingers.isEmpty && !live.ink.isEmpty,
                  lineWidth: lineWidth)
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
                RadialGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.55)],
                               center: .center, startRadius: min(geo.size.width, geo.size.height) * 0.25,
                               endRadius: max(geo.size.width, geo.size.height) * 0.75)
                    .opacity(visible ? 1 : 0)

                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Color.black.opacity(0.22))
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Theme.accent(hue).opacity(0.28), lineWidth: 1)
                    LiveCanvas(live: live, hue: hue, lineWidth: 7)
                }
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
                .transition(.scale(scale: 0.6).combined(with: .opacity))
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
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.4), radius: 14, y: 6)
        .scaleEffect(shown ? 1 : 0.5)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.62)) { shown = true }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch result {
        case .matched(_, let name, let confidence, let practice):
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent(hue))
            Text(name)
            Text("\(Int((confidence * 100).rounded()))%")
                .foregroundStyle(Color.white.opacity(0.6))
            if practice {
                Text("PRACTICE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
            }
        case .rejected:
            Image(systemName: "questionmark.circle").foregroundStyle(Color.white.opacity(0.7))
            Text("Not recognized")
        }
    }
}
