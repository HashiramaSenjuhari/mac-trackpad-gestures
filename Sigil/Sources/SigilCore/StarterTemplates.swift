import Foundation

/// Ready-made gestures a new user can add in one click, then personalise by
/// recording their own samples on top. Shapes are chosen to be clearly
/// different as point clouds ($P ignores stroke direction, so no pairs like
/// "line left" / "line right").
public struct StarterTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let action: GestureAction
    public let hue: Double
    /// 3 slightly different drawings in raw trackpad coordinates (0...1, y up).
    public let samples: [Drawing]

    public func makeGesture() -> Gesture {
        Gesture(name: name, action: action, samples: samples, hue: hue)
    }
}

public enum StarterTemplates {
    public static let all: [StarterTemplate] = [
        make("check", "Check", .system(.spotlight), 0.36,
             [[(0.30, 0.55), (0.42, 0.38), (0.68, 0.75)]]),
        make("circle", "Circle", .system(.missionControl), 0.55,
             [circle(cx: 0.5, cy: 0.55, r: 0.2)]),
        make("t", "T", .openApp(path: "/System/Applications/Utilities/Terminal.app", name: "Terminal"), 0.62,
             [[(0.30, 0.78), (0.70, 0.78)], [(0.50, 0.78), (0.50, 0.28)]]),
        make("b", "B", .openApp(path: "/Applications/Safari.app", name: "Safari"), 0.08,
             [[(0.38, 0.80), (0.38, 0.28)],
              [(0.38, 0.80), (0.55, 0.78), (0.60, 0.70), (0.55, 0.57), (0.38, 0.55),
               (0.60, 0.52), (0.66, 0.41), (0.60, 0.30), (0.38, 0.28)]]),
        make("z", "Z", .system(.closeWindow), 0.97,
             [[(0.32, 0.75), (0.68, 0.75), (0.32, 0.30), (0.68, 0.30)]]),
        make("l", "L", .system(.showDesktop), 0.13,
             [[(0.36, 0.80), (0.36, 0.30), (0.66, 0.30)]]),
        make("s", "S", .system(.screenshotArea), 0.80,
             [[(0.66, 0.74), (0.55, 0.80), (0.40, 0.78), (0.34, 0.68), (0.42, 0.57),
               (0.58, 0.50), (0.66, 0.40), (0.60, 0.29), (0.44, 0.26), (0.32, 0.32)]]),
        make("triangle", "Triangle", .system(.hideApp), 0.70,
             [[(0.50, 0.80), (0.70, 0.32), (0.30, 0.32), (0.50, 0.80)]]),
    ]

    // MARK: - Builders

    /// strokes: polylines in trackpad coords. Produces 3 deterministic variants.
    static func make(_ id: String, _ name: String, _ action: GestureAction, _ hue: Double,
                     _ strokes: [[(Double, Double)]]) -> StarterTemplate {
        let samples = (0..<3).map { variant(strokes, $0) }
        return StarterTemplate(id: id, name: name, action: action, hue: hue, samples: samples)
    }

    static func circle(cx: Double, cy: Double, r: Double) -> [(Double, Double)] {
        // starts at the top, goes anticlockwise like most people draw an O
        (0...24).map { i in
            let a = Double.pi / 2 + Double(i) / 24 * 2 * Double.pi
            return (cx + r * cos(a) / Ink.trackpadAspect, cy + r * sin(a))
        }
    }

    static func variant(_ strokes: [[(Double, Double)]], _ k: Int) -> Drawing {
        let scale = 0.92 + 0.08 * Double(k)
        let dx = 0.03 * Double(k) - 0.03
        let dy = -0.02 * Double(k) + 0.02
        var out: Drawing = []
        for (s, poly) in strokes.enumerated() {
            let dense = densify(poly, step: 0.012)
            for (i, p) in dense.enumerated() {
                // small deterministic wobble, different per variant
                let wobble = 0.0025 * sin(Double(i) * 0.22 + Double(k) * 1.7)   // gentle, hand-drawn
                let x = 0.5 + (p.0 - 0.5) * scale + dx + wobble
                let y = 0.5 + (p.1 - 0.5) * scale + dy - wobble
                out.append(InkPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1), stroke: s))
            }
        }
        return out
    }

    /// Insert points along each segment so the drawing looks like sampled touch input.
    static func densify(_ poly: [(Double, Double)], step: Double) -> [(Double, Double)] {
        guard let first = poly.first else { return [] }
        var out = [first]
        for i in 1..<max(poly.count, 1) where i < poly.count {
            let a = poly[i - 1], b = poly[i]
            let len = ((b.0 - a.0) * (b.0 - a.0) + (b.1 - a.1) * (b.1 - a.1)).squareRoot()
            let n = max(1, Int(len / step))
            for j in 1...n {
                let t = Double(j) / Double(n)
                out.append((a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t))
            }
        }
        return out
    }
}
