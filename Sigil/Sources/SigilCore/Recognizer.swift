import Foundation

public struct Match: Equatable {
    public let id: UUID
    public let score: Double
    public init(id: UUID, score: Double) {
        self.id = id
        self.score = score
    }
}

/// $P point-cloud recogniser (multi-stroke, N = 32).
public struct Recognizer {
    private struct Pt {
        var x: Double
        var y: Double
        var s: Int
    }

    private struct Template {
        let id: UUID
        let clouds: [[Pt]]
    }

    private static let N = 32

    private let templates: [Template]

    public init(gestures: [Gesture]) {
        var list: [Template] = []
        for g in gestures where g.enabled {
            var clouds: [[Pt]] = []
            for sample in g.samples {
                if let c = Recognizer.normalize(sample) { clouds.append(c) }
            }
            if !clouds.isEmpty { list.append(Template(id: g.id, clouds: clouds)) }
        }
        self.templates = list
    }

    public var isEmpty: Bool { return templates.isEmpty }

    public func best(_ d: Drawing) -> Match? {
        if templates.isEmpty { return nil }
        guard Recognizer.isDrawable(d), let q = Recognizer.normalize(d) else { return nil }
        var result: Match? = nil
        for t in templates {
            for c in t.clouds {
                let s = Recognizer.cloudMatch(q, c)
                if !s.isFinite { continue }
                if let r = result {
                    if s < r.score { result = Match(id: t.id, score: s) }
                } else {
                    result = Match(id: t.id, score: s)
                }
            }
        }
        return result
    }

    public static func distance(_ a: Drawing, _ b: Drawing) -> Double? {
        guard let ca = normalize(a), let cb = normalize(b) else { return nil }
        let s = cloudMatch(ca, cb)
        return s.isFinite ? s : nil
    }

    /// Mean pairwise distance between samples; nil if fewer than 2 usable pairs.
    public static func consistency(_ samples: [Drawing]) -> Double? {
        if samples.count < 2 { return nil }
        var sum = 0.0
        var n = 0
        for i in 0..<samples.count {
            for j in (i + 1)..<samples.count {
                if let d = distance(samples[i], samples[j]) {
                    sum += d
                    n += 1
                }
            }
        }
        if n == 0 { return nil }
        return sum / Double(n)
    }

    public static func confidence(score: Double, maxScore: Double) -> Double {
        if !score.isFinite || !maxScore.isFinite || maxScore <= 0 { return 0 }
        let c = 1.0 - score / (maxScore * 1.6)
        return min(max(c, 0), 1)
    }

    public static func isDrawable(_ d: Drawing) -> Bool {
        if d.count < 8 { return false }
        for p in d where !(p.x.isFinite && p.y.isFinite) { return false }
        return Ink.pathLength(d) > 0.04
    }

    // MARK: - $P internals

    private static func dist(_ a: Pt, _ b: Pt) -> Double {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    private static func pathLen(_ p: [Pt]) -> Double {
        if p.count < 2 { return 0 }
        var t = 0.0
        for i in 1..<p.count where p[i].s == p[i - 1].s {
            t += dist(p[i - 1], p[i])
        }
        return t
    }

    private static func resample(_ input: [Pt]) -> [Pt]? {
        guard !input.isEmpty else { return nil }
        let total = pathLen(input)
        guard total.isFinite, total > 1e-12 else { return nil }
        let interval = total / Double(N - 1)
        var pts = input
        var acc = 0.0
        var out: [Pt] = [pts[0]]
        var i = 1
        while i < pts.count && out.count < N {
            if pts[i].s == pts[i - 1].s {
                let d = dist(pts[i - 1], pts[i])
                if d > 0 && acc + d >= interval {
                    let t = (interval - acc) / d
                    let q = Pt(x: pts[i - 1].x + t * (pts[i].x - pts[i - 1].x),
                               y: pts[i - 1].y + t * (pts[i].y - pts[i - 1].y),
                               s: pts[i].s)
                    out.append(q)
                    pts.insert(q, at: i)
                    acc = 0
                } else {
                    acc += d
                }
            }
            i += 1
        }
        let last = pts[pts.count - 1]
        while out.count < N { out.append(last) }
        if out.count > N { out = Array(out.prefix(N)) }
        return out
    }

    private static func normalize(_ d: Drawing) -> [Pt]? {
        if d.count < 2 { return nil }
        var raw: [Pt] = []
        raw.reserveCapacity(d.count)
        for p in d {
            if !(p.x.isFinite && p.y.isFinite) { return nil }
            raw.append(Pt(x: p.x, y: p.y, s: p.stroke))
        }
        guard var p = resample(raw), p.count == N else { return nil }
        var minX = p[0].x, maxX = p[0].x, minY = p[0].y, maxY = p[0].y
        for q in p {
            if q.x < minX { minX = q.x }
            if q.x > maxX { maxX = q.x }
            if q.y < minY { minY = q.y }
            if q.y > maxY { maxY = q.y }
        }
        let size = max(maxX - minX, maxY - minY)
        guard size.isFinite, size > 1e-12 else { return nil }
        var cx = 0.0
        var cy = 0.0
        for i in 0..<N {
            p[i].x = (p[i].x - minX) / size
            p[i].y = (p[i].y - minY) / size
            cx += p[i].x
            cy += p[i].y
        }
        cx /= Double(N)
        cy /= Double(N)
        for i in 0..<N {
            p[i].x -= cx
            p[i].y -= cy
        }
        return p
    }

    private static func cloudDist(_ a: [Pt], _ b: [Pt], _ start: Int) -> Double {
        var matched = [Bool](repeating: false, count: N)
        var sum = 0.0
        var i = start
        var count = 0
        while count < N {
            var bestD = Double.infinity
            var idx = -1
            for j in 0..<N where !matched[j] {
                let d = dist(a[i], b[j])
                if d < bestD {
                    bestD = d
                    idx = j
                }
            }
            if idx < 0 { break }
            matched[idx] = true
            let weight = 1.0 - Double((i - start + N) % N) / Double(N)
            sum += weight * bestD
            i = (i + 1) % N
            count += 1
        }
        return sum
    }

    private static func cloudMatch(_ a: [Pt], _ b: [Pt]) -> Double {
        if a.count != N || b.count != N { return Double.infinity }
        let step = Int(Double(N).squareRoot())
        var m = Double.infinity
        var s = 0
        while s < N {
            m = min(m, cloudDist(a, b, s), cloudDist(b, a, s))
            s += step
        }
        return m
    }
}
