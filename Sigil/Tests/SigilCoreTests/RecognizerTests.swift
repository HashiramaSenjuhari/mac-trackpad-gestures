import XCTest
@testable import SigilCore

final class RecognizerTests: XCTestCase {

    private func transform(_ d: Drawing, scale: Double, dx: Double, dy: Double) -> Drawing {
        return d.map { p in
            var q = p
            q.x = 0.5 + (p.x - 0.5) * scale + dx
            q.y = 0.5 + (p.y - 0.5) * scale + dy
            return q
        }
    }

    func testRecognisesEachDemoLetter() {
        let gestures = DemoData.gestures()
        let r = Recognizer(gestures: gestures)
        XCTAssertFalse(r.isEmpty)
        let letters = ["T", "B", "O", "Z"]
        for (i, letter) in letters.enumerated() {
            let probe = transform(DemoData.sampleInk(letter, variant: 5), scale: 0.7, dx: 0.12, dy: -0.1)
            guard let m = r.best(probe) else {
                XCTFail("no match for \(letter)")
                continue
            }
            XCTAssertEqual(m.id, gestures[i].id, "letter \(letter) mismatched")
            XCTAssertLessThan(m.score, 1.0)
        }
    }

    func testLettersAreNotConfused() {
        let letters = ["T", "B", "O", "Z"]
        for a in letters {
            let probe = DemoData.sampleInk(a, variant: 4)
            guard let same = Recognizer.distance(probe, DemoData.sampleInk(a, variant: 1)) else {
                XCTFail("nil distance")
                continue
            }
            for b in letters where b != a {
                guard let other = Recognizer.distance(probe, DemoData.sampleInk(b, variant: 1)) else {
                    XCTFail("nil distance")
                    continue
                }
                XCTAssertGreaterThan(other, same, "\(a) looks more like \(b)")
            }
        }
    }

    func testDisabledGesturesAreIgnored() {
        var gestures = DemoData.gestures()
        for i in gestures.indices { gestures[i].enabled = false }
        let r = Recognizer(gestures: gestures)
        XCTAssertTrue(r.isEmpty)
        XCTAssertNil(r.best(DemoData.sampleInk("T")))
    }

    func testDegenerateInputs() {
        let r = Recognizer(gestures: DemoData.gestures())
        XCTAssertNil(r.best([]))
        XCTAssertNil(r.best([InkPoint(x: 0.5, y: 0.5, stroke: 0)]))
        let same = (0..<20).map { _ in InkPoint(x: 0.5, y: 0.5, stroke: 0) }
        XCTAssertNil(r.best(same))
        XCTAssertNil(Recognizer.distance(same, same))
        XCTAssertNil(Recognizer.distance([], DemoData.sampleInk("T")))
        let tiny = (0..<20).map { InkPoint(x: 0.5 + Double($0) * 0.0001, y: 0.5, stroke: 0) }
        XCTAssertNil(r.best(tiny))
        var nan = DemoData.sampleInk("T")
        nan[3].x = Double.nan
        XCTAssertNil(r.best(nan))
        XCTAssertNil(Recognizer(gestures: []).best(DemoData.sampleInk("T")))
        XCTAssertFalse(Recognizer.isDrawable([]))
        XCTAssertTrue(Recognizer.isDrawable(DemoData.sampleInk("O")))
    }

    func testMultiStrokeOrderIndependenceForT() {
        let gestures = DemoData.gestures()
        let r = Recognizer(gestures: gestures)
        let t = DemoData.sampleInk("T", variant: 4)
        let bar = t.filter { $0.stroke == 0 }
        let stem = t.filter { $0.stroke == 1 }
        XCTAssertFalse(bar.isEmpty)
        XCTAssertFalse(stem.isEmpty)
        var swapped: Drawing = []
        for p in stem { var q = p; q.stroke = 0; swapped.append(q) }
        for p in bar { var q = p; q.stroke = 1; swapped.append(q) }
        let m1 = r.best(t)
        let m2 = r.best(swapped)
        XCTAssertEqual(m1?.id, gestures[0].id)
        XCTAssertEqual(m2?.id, gestures[0].id)
    }

    func testStrokeBreaksDoNotAddPathLength() {
        let d: Drawing = [
            InkPoint(x: 0.1, y: 0.1, stroke: 0), InkPoint(x: 0.2, y: 0.1, stroke: 0),
            InkPoint(x: 0.9, y: 0.9, stroke: 1), InkPoint(x: 0.9, y: 0.8, stroke: 1),
        ]
        XCTAssertEqual(Ink.pathLength(d), 0.2, accuracy: 1e-9)
    }

    func testConsistencyAndDistanceSanity() {
        let g = DemoData.gestures()[0]
        guard let c = Recognizer.consistency(g.samples) else {
            XCTFail("nil consistency")
            return
        }
        XCTAssertGreaterThanOrEqual(c, 0)
        XCTAssertLessThan(c, 1.0)
        XCTAssertNil(Recognizer.consistency([]))
        XCTAssertNil(Recognizer.consistency([g.samples[0]]))
        let s = g.samples[0]
        XCTAssertEqual(Recognizer.distance(s, s) ?? -1, 0, accuracy: 1e-9)
        let a = Recognizer.distance(g.samples[0], g.samples[1]) ?? -1
        let b = Recognizer.distance(g.samples[1], g.samples[0]) ?? -2
        XCTAssertEqual(a, b, accuracy: 1e-9)
    }

    func testConfidenceRange() {
        XCTAssertEqual(Recognizer.confidence(score: 0, maxScore: 3), 1, accuracy: 1e-12)
        XCTAssertEqual(Recognizer.confidence(score: 4.8, maxScore: 3), 0, accuracy: 1e-12)
        XCTAssertEqual(Recognizer.confidence(score: 100, maxScore: 3), 0)
        XCTAssertEqual(Recognizer.confidence(score: -5, maxScore: 3), 1)
        let mid = Recognizer.confidence(score: 1.5, maxScore: 3)
        XCTAssertGreaterThan(mid, 0)
        XCTAssertLessThan(mid, 1)
        XCTAssertEqual(Recognizer.confidence(score: 1, maxScore: 0), 0)
        XCTAssertEqual(Recognizer.confidence(score: Double.nan, maxScore: 3), 0)
    }

    func testFittedBoundsAndAspect() {
        let d: Drawing = [
            InkPoint(x: 0.2, y: 0.3, stroke: 0), InkPoint(x: 0.6, y: 0.4, stroke: 0),
            InkPoint(x: 0.4, y: 0.7, stroke: 1),
        ]
        let f = Ink.fitted(d)
        XCTAssertEqual(f.count, d.count)
        for p in f {
            XCTAssertGreaterThanOrEqual(p.x, 0)
            XCTAssertLessThanOrEqual(p.x, 1)
            XCTAssertGreaterThanOrEqual(p.y, 0)
            XCTAssertLessThanOrEqual(p.y, 1)
        }
        XCTAssertEqual(f.map { $0.stroke }, d.map { $0.stroke })
        let w0 = (d.map { $0.x }.max()! - d.map { $0.x }.min()!) * Ink.trackpadAspect
        let h0 = d.map { $0.y }.max()! - d.map { $0.y }.min()!
        let w1 = f.map { $0.x }.max()! - f.map { $0.x }.min()!
        let h1 = f.map { $0.y }.max()! - f.map { $0.y }.min()!
        XCTAssertEqual(w0 / h0, w1 / h1, accuracy: 1e-9)
        XCTAssertEqual(max(w1, h1), 1.0 - 2 * 0.08, accuracy: 1e-9)
        XCTAssertEqual((f.map { $0.x }.max()! + f.map { $0.x }.min()!) / 2, 0.5, accuracy: 1e-9)
    }

    func testFittedDegenerate() {
        XCTAssertTrue(Ink.fitted([]).isEmpty)
        let one = Ink.fitted([InkPoint(x: 0.9, y: 0.1, stroke: 0)])
        XCTAssertEqual(one.count, 1)
        XCTAssertEqual(one[0].x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(one[0].y, 0.5, accuracy: 1e-9)
        XCTAssertEqual(Ink.pathLength([]), 0)
    }

    func testDemoInkDeterministicAndInRange() {
        for letter in ["T", "B", "O", "Z"] {
            let a = DemoData.sampleInk(letter, variant: 2)
            let b = DemoData.sampleInk(letter, variant: 2)
            XCTAssertEqual(a, b)
            XCTAssertGreaterThan(a.count, 8)
            for p in a {
                XCTAssertTrue(p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1)
            }
        }
        XCTAssertTrue(DemoData.sampleInk("?").isEmpty)
        XCTAssertEqual(DemoData.gestures().count, 4)
        for g in DemoData.gestures() { XCTAssertEqual(g.samples.count, 3) }
    }
}
