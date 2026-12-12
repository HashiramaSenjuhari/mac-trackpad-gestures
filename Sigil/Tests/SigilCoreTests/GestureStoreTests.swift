import XCTest
@testable import SigilCore

final class GestureStoreTests: XCTestCase {
    private var dir: URL!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sigil-tests-" + UUID().uuidString, isDirectory: true)
    }

    override func tearDown() {
        if let d = dir { try? FileManager.default.removeItem(at: d) }
        super.tearDown()
    }

    private func perms(_ url: URL) -> Int {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let n = attrs?[.posixPermissions] as? NSNumber
        return (n?.intValue ?? -1) & 0o777
    }

    func testRoundTripAndPermissions() {
        let store = GestureStore(folder: dir)
        XCTAssertNil(store.loadWarning)
        for g in DemoData.gestures() { store.add(g) }
        store.flush()
        XCTAssertNil(store.saveError)
        XCTAssertEqual(perms(dir), 0o700)
        XCTAssertEqual(perms(store.file), 0o600)
        XCTAssertEqual(store.file.lastPathComponent, "gestures.json")

        let again = GestureStore(folder: dir)
        XCTAssertNil(again.loadWarning)
        XCTAssertEqual(again.gestures.count, 4)
        let original = DemoData.gestures()
        for (a, b) in zip(original, again.gestures) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual(a.name, b.name)
            XCTAssertEqual(a.action, b.action)
            XCTAssertEqual(a.samples, b.samples)
            XCTAssertEqual(a.created.timeIntervalSince1970, b.created.timeIntervalSince1970, accuracy: 1.0)
        }
    }

    func testNoTemporaryFilesLeftBehind() {
        let store = GestureStore(folder: dir)
        store.add(Gesture(name: "x"))
        store.flush()
        store.add(Gesture(name: "y"))
        store.flush()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertEqual(names, ["gestures.json"])
    }

    func testAddUpdateDeleteMoveNoteUsed() {
        let store = GestureStore(folder: dir)
        let a = Gesture(name: "A"), b = Gesture(name: "B"), c = Gesture(name: "C")
        store.add(a); store.add(b); store.add(c)
        XCTAssertEqual(store.gestures.map { $0.name }, ["A", "B", "C"])
        var b2 = b
        b2.name = "B2"
        store.update(b2)
        XCTAssertEqual(store.gesture(b.id)?.name, "B2")
        store.update(Gesture(name: "ghost"))
        XCTAssertEqual(store.gestures.count, 3)
        store.move(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(store.gestures.map { $0.name }, ["B2", "C", "A"])
        store.move(from: IndexSet(integer: 2), to: 0)
        XCTAssertEqual(store.gestures.map { $0.name }, ["A", "B2", "C"])
        store.noteUsed(a.id)
        XCTAssertEqual(store.gesture(a.id)?.useCount, 1)
        XCTAssertNotNil(store.gesture(a.id)?.lastUsed)
        store.delete(b.id)
        XCTAssertEqual(store.gestures.count, 2)
        XCTAssertNil(store.gesture(b.id))
        store.flush()
        XCTAssertEqual(GestureStore(folder: dir).gestures.count, 2)
    }

    func testUnreadableFileMovedAsideAndNotOverwritten() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("gestures.json")
        let junk = "this is not json {{{"
        try junk.write(to: file, atomically: true, encoding: .utf8)

        let store = GestureStore(folder: dir)
        XCTAssertNotNil(store.loadWarning)
        XCTAssertTrue(store.gestures.isEmpty)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        let aside = names.filter { $0.hasPrefix("gestures-unreadable-") }
        XCTAssertEqual(aside.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let kept = try String(contentsOf: dir.appendingPathComponent(aside[0]), encoding: .utf8)
        XCTAssertEqual(kept, junk)

        store.add(Gesture(name: "fresh"))
        store.flush()
        let kept2 = try String(contentsOf: dir.appendingPathComponent(aside[0]), encoding: .utf8)
        XCTAssertEqual(kept2, junk)
        XCTAssertEqual(GestureStore(folder: dir).gestures.count, 1)
    }

    func testSanitisingOnLoad() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var g = Gesture(name: String(repeating: "n", count: 100),
                        action: .openURL("ftp://evil.example"),
                        samples: [
                            [InkPoint(x: 0.1, y: 0.1, stroke: 0)],
                            DemoData.sampleInk("O"),
                        ])
        g.useCount = 3
        let k = Gesture(name: "keys",
                        action: .keystroke(keyCode: 13, modifiers: 0xFFFF_FFFF, display: "x"))
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode([g, k])
        try data.write(to: dir.appendingPathComponent("gestures.json"))

        let store = GestureStore(folder: dir)
        XCTAssertNil(store.loadWarning)
        XCTAssertEqual(store.gestures.count, 2)
        let a = store.gestures[0]
        XCTAssertEqual(a.name.count, 40)
        XCTAssertEqual(a.action, .none)
        XCTAssertEqual(a.samples.count, 1)
        XCTAssertEqual(a.useCount, 3)
        XCTAssertEqual(store.gestures[1].action,
                       .keystroke(keyCode: 13, modifiers: ModifierBits.all, display: "x"))
    }

    func testSimilarGesture() {
        let store = GestureStore(folder: dir)
        let demo = DemoData.gestures()
        for g in demo { store.add(g) }
        let probe = [DemoData.sampleInk("T", variant: 4), DemoData.sampleInk("T", variant: 5)]
        let hit = store.similarGesture(to: probe, excluding: nil, maxScore: 3)
        XCTAssertEqual(hit?.id, demo[0].id)
        let other = store.similarGesture(to: probe, excluding: demo[0].id, maxScore: 3)
        XCTAssertNotEqual(other?.id, demo[0].id)
        XCTAssertNil(store.similarGesture(to: probe, excluding: nil, maxScore: 0))
        XCTAssertNil(store.similarGesture(to: [], excluding: nil, maxScore: 3))
        var disabled = demo[0]
        disabled.enabled = false
        store.update(disabled)
        let afterDisable = store.similarGesture(to: probe, excluding: nil, maxScore: 3)
        XCTAssertNotEqual(afterDisable?.id, demo[0].id)
    }
}
