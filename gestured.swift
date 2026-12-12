// gestured.swift — hold Option, draw a letter on the MacBook trackpad, run a command.
// Build: swiftc -O gestured.swift -o gestured
// Train: ./gestured train t   (hold Option, draw T, release Option; do it 3-5 times, Ctrl-C)
//        ./gestured train b
// Run:   ./gestured           (hold Option, draw, release)    ./gestured --debug  shows scores
// NOTE: written on Linux, NOT compiled/run on a Mac yet. Uses the private
// MultitouchSupport.framework (raw finger positions); Finger struct offsets are
// from community headers (x @32, y @36, stride 96), not Apple docs.
// Recogniser: $P point-cloud (Vatavu/Anthony/Wobbrock 2012) — multi-stroke, any order.
import Foundation
import CoreGraphics

// ---------- config: letter -> command ----------
let actions: [String: [String]] = [
    "t": ["/usr/bin/open", "-a", "Terminal"],
    "b": ["/usr/bin/open", "-a", "Safari"],      // or "Google Chrome"
]
let maxScore = 3.0      // $P distance above this = "not recognised" (tune with --debug)

let args = CommandLine.arguments
let trainName: String? = (args.count >= 3 && args[1] == "train") ? args[2].lowercased() : nil
let debug = args.contains("--debug")

// ---------- geometry ----------
struct P { var x, y: Double; var id: Int }
func dist(_ a: P, _ b: P) -> Double { ((a.x-b.x)*(a.x-b.x) + (a.y-b.y)*(a.y-b.y)).squareRoot() }
let N = 32

func pathLength(_ p: [P]) -> Double {
    var t = 0.0
    for i in 1..<p.count where p[i].id == p[i-1].id { t += dist(p[i-1], p[i]) }
    return t
}

func resample(_ input: [P]) -> [P] {
    var pts = input
    let I = pathLength(pts) / Double(N - 1)
    var D = 0.0
    var out = [pts[0]]
    var i = 1
    while i < pts.count {
        if pts[i].id == pts[i-1].id {
            let d = dist(pts[i-1], pts[i])
            if D + d >= I && d > 0 {
                let t = (I - D) / d
                let q = P(x: pts[i-1].x + t * (pts[i].x - pts[i-1].x),
                          y: pts[i-1].y + t * (pts[i].y - pts[i-1].y), id: pts[i].id)
                out.append(q)
                pts.insert(q, at: i)
                D = 0
            } else { D += d }
        }
        i += 1
    }
    while out.count < N { out.append(pts[pts.count - 1]) }
    return Array(out.prefix(N))
}

func normalize(_ raw: [P]) -> [P]? {
    guard raw.count >= 10, pathLength(raw) > 0.05 else { return nil }   // too tiny = ignore
    var p = resample(raw)
    let xs = p.map { $0.x }, ys = p.map { $0.y }
    let size = max(xs.max()! - xs.min()!, ys.max()! - ys.min()!)
    guard size > 0 else { return nil }
    let minX = xs.min()!, minY = ys.min()!
    for i in p.indices { p[i].x = (p[i].x - minX) / size; p[i].y = (p[i].y - minY) / size }
    let cx = p.map { $0.x }.reduce(0, +) / Double(N), cy = p.map { $0.y }.reduce(0, +) / Double(N)
    for i in p.indices { p[i].x -= cx; p[i].y -= cy }
    return p
}

func cloudDist(_ a: [P], _ b: [P], _ start: Int) -> Double {
    var matched = [Bool](repeating: false, count: N)
    var sum = 0.0, i = start
    repeat {
        var best = Double.infinity, idx = 0
        for j in 0..<N where !matched[j] {
            let d = dist(a[i], b[j]); if d < best { best = d; idx = j }
        }
        matched[idx] = true
        sum += (1.0 - Double((i - start + N) % N) / Double(N)) * best
        i = (i + 1) % N
    } while i != start
    return sum
}

func match(_ a: [P], _ b: [P]) -> Double {
    let step = Int(Double(N).squareRoot())
    var m = Double.infinity
    for s in stride(from: 0, to: N, by: step) { m = min(m, cloudDist(a, b, s), cloudDist(b, a, s)) }
    return m
}

// ---------- templates (~/.config/gestured/templates.json) ----------
struct Sample: Codable {
    let name: String
    let pts: [[Double]]
    var points: [P] { pts.map { P(x: $0[0], y: $0[1], id: Int($0[2])) } }
}
let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/gestured")
let file = dir.appendingPathComponent("templates.json")
var samples: [Sample] = {
    guard FileManager.default.fileExists(atPath: file.path) else { return [] }
    do { return try JSONDecoder().decode([Sample].self, from: Data(contentsOf: file)) }
    catch {
        // Don't start empty: the next save would overwrite the user's training data.
        print("cannot read \(file.path): \(error)\nfix or move that file, then retry")
        exit(1)
    }
}()
func save() throws {
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try JSONEncoder().encode(samples).write(to: file, options: .atomic)   // no half-written file on Ctrl-C
}

func run(_ cmd: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: cmd[0])
    p.arguments = Array(cmd.dropFirst())
    do { try p.run() } catch { print("action failed: \(error)") }
}

func handle(_ raw: [P]) {
    guard let g = normalize(raw) else { return }
    if let name = trainName {
        samples.append(Sample(name: name, pts: g.map { [$0.x, $0.y, Double($0.id)] }))
        do { try save() } catch {
            samples.removeLast()
            print("could not save sample: \(error)")
            return
        }
        print("saved sample \(samples.filter { $0.name == name }.count) for '\(name)'")
        return
    }
    guard !samples.isEmpty else { print("no templates yet — run: ./gestured train t"); return }
    var bestName = "", bestScore = Double.infinity
    for s in samples { let d = match(g, s.points); if d < bestScore { bestScore = d; bestName = s.name } }
    if debug { print("best '\(bestName)' score \(String(format: "%.2f", bestScore))") }
    guard bestScore <= maxScore else { print("not recognised"); return }
    print("drew '\(bestName)'")
    if let cmd = actions[bestName] { run(cmd) }
}

// ---------- raw trackpad touches (private MultitouchSupport) ----------
typealias MTContactCallback = @convention(c) (Int32, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
guard let mt = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
else { fatalError("cannot load MultitouchSupport") }
func sym<T>(_ name: String, _ t: T.Type) -> T {
    guard let p = dlsym(mt, name) else { fatalError("missing \(name)") }
    return unsafeBitCast(p, to: t)
}
let MTDeviceCreateDefault = sym("MTDeviceCreateDefault", (@convention(c) () -> UnsafeMutableRawPointer?).self)
let MTRegisterContactFrameCallback = sym("MTRegisterContactFrameCallback",
    (@convention(c) (UnsafeMutableRawPointer, MTContactCallback) -> Void).self)
let MTDeviceStart = sym("MTDeviceStart", (@convention(c) (UnsafeMutableRawPointer, Int32) -> Void).self)

let lock = NSLock()
var drawing = false, fingerDown = false, strokeId = 0
var points: [P] = []

let contactCB: MTContactCallback = { _, data, n, _, _ in
    lock.lock(); defer { lock.unlock() }
    guard drawing else { return 0 }
    if n >= 1, let f = data {                       // first finger only
        let x = Double(f.load(fromByteOffset: 32, as: Float.self))
        let y = Double(f.load(fromByteOffset: 36, as: Float.self))
        if !fingerDown { fingerDown = true; strokeId += 1 }   // new stroke (T = 2 strokes)
        points.append(P(x: x, y: y, id: strokeId))
    } else {
        fingerDown = false
    }
    return 0
}

guard let dev = MTDeviceCreateDefault() else { fatalError("no trackpad found") }
MTRegisterContactFrameCallback(dev, contactCB)
MTDeviceStart(dev, 0)

// Option held = drawing; Option released = recognise.
Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { _ in
    let held = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
    var finished: [P]? = nil
    lock.lock()
    if held && !drawing { drawing = true; points = []; strokeId = 0; fingerDown = false }
    if !held && drawing { drawing = false; finished = points }
    lock.unlock()
    if let pts = finished { handle(pts) }
}

if let name = trainName {
    print("training '\(name)': hold Option, draw it, release. Repeat 3-5 times, then Ctrl-C.")
} else {
    print("hold Option + draw: \(actions.keys.sorted().joined(separator: ", "))  (Ctrl-C to quit)")
}
RunLoop.main.run()
