import Foundation
import Combine

public final class GestureStore: ObservableObject {
    /// Data folder: SIGIL_DATA_DIR, else (SIGIL_DEMO == "1") a fresh seeded temp folder,
    /// else ~/Library/Application Support/Sigil.
    public static let shared: GestureStore = {
        let env = ProcessInfo.processInfo.environment
        if let dir = env["SIGIL_DATA_DIR"], !dir.isEmpty {
            let path = (dir as NSString).expandingTildeInPath
            return GestureStore(folder: URL(fileURLWithPath: path, isDirectory: true))
        }
        if env["SIGIL_DEMO"] == "1" {
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("sigil-demo-" + UUID().uuidString, isDirectory: true)
            let store = GestureStore(folder: tmp)
            for g in DemoData.gestures() { store.add(g) }
            store.flush()
            return store
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Library/Application Support", isDirectory: true)
        return GestureStore(folder: base.appendingPathComponent("Sigil", isDirectory: true))
    }()

    @Published public private(set) var gestures: [Gesture] = []
    @Published public var loadWarning: String? = nil
    @Published public private(set) var saveError: String? = nil

    public let folder: URL
    public let file: URL

    private var dirty = false
    private var readOnly = false
    private var pendingSave: DispatchWorkItem? = nil

    public init(folder: URL) {
        self.folder = folder
        self.file = folder.appendingPathComponent("gestures.json")
        ensureFolder()
        load()
    }

    deinit {
        pendingSave?.cancel()
        if dirty { writeNow() }
    }

    // MARK: - Queries

    public func gesture(_ id: UUID) -> Gesture? {
        return gestures.first(where: { $0.id == id })
    }

    // MARK: - Mutations

    public func add(_ g: Gesture) {
        if let i = gestures.firstIndex(where: { $0.id == g.id }) {
            gestures[i] = g
        } else {
            gestures.append(g)
        }
        scheduleSave()
    }

    public func update(_ g: Gesture) {
        guard let i = gestures.firstIndex(where: { $0.id == g.id }) else { return }
        gestures[i] = g
        scheduleSave()
    }

    public func delete(_ id: UUID) {
        let before = gestures.count
        gestures.removeAll(where: { $0.id == id })
        if gestures.count != before { scheduleSave() }
    }

    public func move(from: IndexSet, to: Int) {
        let valid = from.filter { $0 >= 0 && $0 < gestures.count }
        if valid.isEmpty { return }
        let moving = valid.sorted().map { gestures[$0] }
        let validSet = Set(valid)
        var rest: [Gesture] = []
        for (i, g) in gestures.enumerated() where !validSet.contains(i) { rest.append(g) }
        let target = min(max(to, 0), gestures.count)
        let before = valid.filter { $0 < target }.count
        let insertAt = min(max(target - before, 0), rest.count)
        rest.insert(contentsOf: moving, at: insertAt)
        gestures = rest
        scheduleSave()
    }

    public func noteUsed(_ id: UUID) {
        guard let i = gestures.firstIndex(where: { $0.id == id }) else { return }
        if gestures[i].useCount < Int.max { gestures[i].useCount += 1 }   // saturate, never trap
        gestures[i].lastUsed = Date()
        scheduleSave()
    }

    /// Write pending changes synchronously.
    public func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        if dirty { writeNow() }
    }

    /// The other enabled gesture whose samples are closest to `samples`
    /// (average best distance), if it is closer than maxScore * 0.75.
    public func similarGesture(to samples: [Drawing], excluding: UUID?, maxScore: Double) -> Gesture? {
        if samples.isEmpty || !maxScore.isFinite { return nil }
        var bestGesture: Gesture? = nil
        var bestAvg = Double.infinity
        for g in gestures {
            if !g.enabled { continue }
            if let ex = excluding, g.id == ex { continue }
            if g.samples.isEmpty { continue }
            var sum = 0.0
            var n = 0
            for s in samples {
                var bestD = Double.infinity
                for t in g.samples {
                    if let d = Recognizer.distance(s, t), d < bestD { bestD = d }
                }
                if bestD.isFinite {
                    sum += bestD
                    n += 1
                }
            }
            if n == 0 { continue }
            let avg = sum / Double(n)
            if avg < bestAvg {
                bestAvg = avg
                bestGesture = g
            }
        }
        if bestAvg < maxScore * 0.75 { return bestGesture }
        return nil
    }

    // MARK: - Persistence

    private func ensureFolder() {
        do {
            try FileManager.default.createDirectory(
                at: folder, withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)])
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: folder.path)
        } catch {
            // surfaced on first save
        }
    }

    private func scheduleSave() {
        dirty = true
        pendingSave?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.flush()
        }
        pendingSave = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }

    private func writeNow() {
        if readOnly {
            dirty = false   // can never succeed; don't retry forever
            saveError = "Gestures are read-only because the existing file could not be moved aside."
            return
        }
        do {
            ensureFolder()
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(gestures)
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: file.path)
            dirty = false   // only once the write really succeeded; failures stay dirty for flush() to retry
            if saveError != nil { saveError = nil }
        } catch {
            saveError = "Couldn't save gestures: \(error.localizedDescription)"
        }
    }

    private func load() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: file.path) { return }
        do {
            let data = try Data(contentsOf: file)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([Gesture].self, from: data)
            gestures = GestureStore.sanitise(decoded)
        } catch {
            moveAside()
        }
    }

    private func moveAside() {
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        var dest = folder.appendingPathComponent("gestures-unreadable-\(stamp).json")
        var n = 1
        while fm.fileExists(atPath: dest.path) && n < 1000 {
            dest = folder.appendingPathComponent("gestures-unreadable-\(stamp)-\(n).json")
            n += 1
        }
        do {
            try fm.moveItem(at: file, to: dest)
            loadWarning = "Your gestures file couldn't be read. It was saved as \(dest.lastPathComponent) and Sigil started with an empty list."
        } catch {
            readOnly = true
            loadWarning = "Your gestures file couldn't be read and couldn't be moved aside, so Sigil will not change it. New gestures won't be saved."
        }
    }

    static func sanitise(_ list: [Gesture]) -> [Gesture] {
        var seen = Set<UUID>()
        var out: [Gesture] = []
        for var g in list {
            if seen.contains(g.id) { continue }
            seen.insert(g.id)
            g.name = String(g.name.prefix(40))
            var cleaned: [Drawing] = []
            for s in g.samples {
                let pts = s.filter { $0.x.isFinite && $0.y.isFinite && $0.size.isFinite }
                if pts.count >= 2 { cleaned.append(pts) }
            }
            g.samples = cleaned
            g.action = ActionValidation.validated(g.action)
            if !g.hue.isFinite { g.hue = 0.55 }
            g.hue = min(max(g.hue, 0), 1)
            if g.useCount < 0 { g.useCount = 0 }
            out.append(g)
        }
        return out
    }
}
