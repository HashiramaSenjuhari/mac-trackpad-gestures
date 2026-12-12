import Foundation

public enum DemoData {
    private static let letters = ["T", "B", "O", "Z"]

    private static let ids: [String: String] = [
        "T": "5A1C0001-0000-4000-8000-000000000001",
        "B": "5A1C0002-0000-4000-8000-000000000002",
        "O": "5A1C0003-0000-4000-8000-000000000003",
        "Z": "5A1C0004-0000-4000-8000-000000000004",
    ]

    public static func gestures() -> [Gesture] {
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        var out: [Gesture] = []
        var index = 0
        for letter in letters {
            let id = UUID(uuidString: ids[letter] ?? "") ?? UUID()
            var name = letter
            var action: GestureAction = .none
            var hue = 0.5
            var uses = 0
            switch letter {
            case "T":
                name = "T"
                action = .openApp(path: "/System/Applications/Utilities/Terminal.app", name: "Terminal")
                hue = 0.08
                uses = 42
            case "B":
                name = "B"
                action = .openURL("https://github.com")
                hue = 0.58
                uses = 17
            case "O":
                name = "Circle"
                action = .system(.missionControl)
                hue = 0.33
                uses = 9
            default:
                name = "Zig-zag"
                action = .system(.closeWindow)
                hue = 0.83
                uses = 3
            }
            var samples: [Drawing] = []
            for v in 0..<3 { samples.append(sampleInk(letter, variant: v)) }
            out.append(Gesture(id: id, name: name, action: action, samples: samples,
                               enabled: true, hue: hue,
                               created: base.addingTimeInterval(Double(index) * 86_400),
                               lastUsed: base.addingTimeInterval(Double(index) * 3_600 + 400_000),
                               useCount: uses))
            index += 1
        }
        return out
    }

    public static func sampleInk(_ letter: String) -> Drawing {
        return sampleInk(letter, variant: 0)
    }

    /// Deterministic jittered variant (scale, offset and per-point noise derive from `variant`).
    public static func sampleInk(_ letter: String, variant: Int) -> Drawing {
        let key = letter.uppercased()
        var strokes: [[(Double, Double)]] = []
        switch key {
        case "T":
            strokes = [densify([(0, 1), (1, 1)]), densify([(0.5, 1), (0.5, 0)])]
        case "B":
            strokes = [densify([(0, 1), (0, 0), (0.6, 0), (0.85, 0.12), (0.9, 0.28), (0.8, 0.43),
                                (0.55, 0.5), (0.75, 0.58), (0.82, 0.75), (0.72, 0.92), (0.5, 1), (0, 1)])]
        case "O":
            var pts: [(Double, Double)] = []
            let n = 48
            for i in 0...n {
                let a = Double.pi / 2 + 2 * Double.pi * Double(i) / Double(n)
                pts.append((0.5 + 0.5 * cos(a), 0.5 + 0.5 * sin(a)))
            }
            strokes = [pts]
        case "Z":
            strokes = [densify([(0, 1), (1, 1), (0, 0), (1, 0)])]
        default:
            return []
        }
        let scales: [Double] = [1.0, 0.85, 1.15]
        let scale = scales[((variant % 3) + 3) % 3]
        let ox = noise(variant * 7 + 1) * 0.05
        let oy = noise(variant * 7 + 2) * 0.05
        var out: Drawing = []
        var seed = variant * 1000 + 17
        for (si, stroke) in strokes.enumerated() {
            for (ux, uy) in stroke {
                seed += 1
                // smooth, low-frequency wobble (looks hand-drawn, not jagged)
                let jx = 0.004 * sin(Double(seed) * 0.21 + Double(variant) * 1.3)
                let jy = 0.004 * cos(Double(seed) * 0.17 + Double(variant) * 0.7)
                var x = 0.5 + (ux - 0.5) * 0.30 * scale + ox + jx
                var y = 0.5 + (uy - 0.5) * 0.45 * scale + oy + jy
                x = min(max(x, 0), 1)
                y = min(max(y, 0), 1)
                out.append(InkPoint(x: x, y: y, stroke: si, size: 1))
            }
        }
        return out
    }

    // MARK: - helpers

    /// Deterministic pseudo-noise in -1...1.
    private static func noise(_ seed: Int) -> Double {
        let v = sin(Double(seed) * 12.9898 + 78.233) * 43758.5453
        return (v - v.rounded(.down)) * 2 - 1
    }

    private static func densify(_ poly: [(Double, Double)]) -> [(Double, Double)] {
        guard let first = poly.first else { return [] }
        var out: [(Double, Double)] = [first]
        if poly.count < 2 { return out }
        for i in 1..<poly.count {
            let a = poly[i - 1]
            let b = poly[i]
            let len = ((b.0 - a.0) * (b.0 - a.0) + (b.1 - a.1) * (b.1 - a.1)).squareRoot()
            let steps = max(1, Int((len / 0.04).rounded(.up)))
            for k in 1...steps {
                let t = Double(k) / Double(steps)
                out.append((a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t))
            }
        }
        return out
    }
}
