import Foundation

public enum Ink {
    /// Trackpad width / height.
    public static let trackpadAspect: Double = 1.6

    /// Sum of within-stroke segment lengths, in raw trackpad coordinates.
    public static func pathLength(_ d: Drawing) -> Double {
        if d.count < 2 { return 0 }
        var total = 0.0
        for i in 1..<d.count {
            let a = d[i - 1]
            let b = d[i]
            if a.stroke != b.stroke { continue }
            let dx = b.x - a.x
            let dy = b.y - a.y
            let seg = (dx * dx + dy * dy).squareRoot()
            if seg.isFinite { total += seg }
        }
        return total
    }

    /// Fit a drawing into a 0...1 square (y up) keeping the true aspect ratio
    /// (x is multiplied by `trackpadAspect`), centred, with `padding` on each side.
    public static func fitted(_ d: Drawing, padding: Double = 0.08) -> Drawing {
        let pts = d.filter { $0.x.isFinite && $0.y.isFinite }
        guard let first = pts.first else { return [] }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in pts {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        let aspect = trackpadAspect
        let w = (maxX - minX) * aspect
        let h = maxY - minY
        let side = max(w, h)
        let pad = min(max(padding.isFinite ? padding : 0.08, 0), 0.45)
        let avail = 1.0 - 2.0 * pad
        let scale: Double = side > 1e-12 ? avail / side : 0
        let cx = (minX + maxX) / 2
        let cy = (minY + maxY) / 2
        var out: Drawing = []
        out.reserveCapacity(pts.count)
        for p in pts {
            var q = p
            q.x = 0.5 + (p.x - cx) * aspect * scale
            q.y = 0.5 + (p.y - cy) * scale
            out.append(q)
        }
        return out
    }
}
