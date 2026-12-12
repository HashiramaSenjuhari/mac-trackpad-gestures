import XCTest
@testable import SigilCore

final class StarterTemplateTests: XCTestCase {
    func testTemplatesAreWellFormed() {
        let ids = StarterTemplates.all.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count, "duplicate template ids")
        for t in StarterTemplates.all {
            XCTAssertEqual(t.samples.count, 3, t.id)
            for s in t.samples {
                XCTAssertTrue(Recognizer.isDrawable(s), "\(t.id) sample not drawable")
                XCTAssertTrue(s.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }, t.id)
            }
            XCTAssertFalse(t.action.isIncomplete, t.id)
            XCTAssertEqual(t.makeGesture().samples.count, 3)
        }
    }

    /// Each template must be recognised as itself when all templates are installed together.
    func testTemplatesDoNotConfuseEachOther() {
        let gestures = StarterTemplates.all.map { $0.makeGesture() }
        let names = Dictionary(uniqueKeysWithValues: gestures.map { ($0.id, $0.name) })
        for g in gestures {
            // Remove this sample from the pool so we test generalisation, not memorisation.
            for (i, probe) in g.samples.enumerated() {
                var pool = gestures
                if let gi = pool.firstIndex(where: { $0.id == g.id }) {
                    pool[gi].samples.remove(at: i)
                }
                let m = Recognizer(gestures: pool).best(probe)
                XCTAssertEqual(m.flatMap { names[$0.id] }, g.name, "sample \(i) of \(g.name)")
            }
        }
    }

    func testScopeFiltering() {
        var g = Gesture(name: "x", samples: StarterTemplates.all[0].samples)
        XCTAssertTrue(g.applies(to: "com.apple.Safari"))
        XCTAssertTrue(g.applies(to: nil))
        g.scope = ["com.apple.Safari"]
        XCTAssertTrue(g.applies(to: "com.apple.Safari"))
        XCTAssertFalse(g.applies(to: "com.apple.finder"))
        XCTAssertFalse(g.applies(to: nil))
        g.enabled = false
        XCTAssertFalse(g.applies(to: "com.apple.Safari"))
    }

    func testDecodingWithoutScopeDefaultsToGlobal() throws {
        let g = Gesture(name: "old", action: .system(.closeWindow), samples: [])
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(g)) as! [String: Any]
        obj.removeValue(forKey: "scope")
        let data = try JSONSerialization.data(withJSONObject: obj)
        let back = try JSONDecoder().decode(Gesture.self, from: data)
        XCTAssertEqual(back.scope, [])
        XCTAssertEqual(back.action, .system(.closeWindow))
    }
}
