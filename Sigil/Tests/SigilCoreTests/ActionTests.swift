import XCTest
@testable import SigilCore

final class ActionTests: XCTestCase {

    func testURLValidation() {
        XCTAssertEqual(ActionValidation.url("github.com")?.absoluteString, "https://github.com")
        XCTAssertEqual(ActionValidation.url("  http://example.com/a  ")?.host, "example.com")
        XCTAssertNil(ActionValidation.url(""))
        XCTAssertNil(ActionValidation.url("ftp://example.com"))
        XCTAssertNil(ActionValidation.url("file:///etc/passwd"))
        XCTAssertNil(ActionValidation.url("https://"))
    }

    func testValidatedActions() {
        XCTAssertEqual(ActionValidation.validated(.openURL("https://github.com")), .openURL("https://github.com"))
        XCTAssertEqual(ActionValidation.validated(.openURL("ftp://x.com")), .none)
        XCTAssertEqual(ActionValidation.validated(.openApp(path: "/Applications/Safari.app", name: "Safari")),
                       .openApp(path: "/Applications/Safari.app", name: "Safari"))
        XCTAssertEqual(ActionValidation.validated(.openApp(path: "", name: "")), .openApp(path: "", name: ""))
        XCTAssertEqual(ActionValidation.validated(.openApp(path: "/bin/sh", name: "sh")), .none)
        XCTAssertEqual(ActionValidation.validated(.openFile(path: "/tmp/x")), .openFile(path: "/tmp/x"))
        XCTAssertEqual(ActionValidation.validated(.openFile(path: "")), .openFile(path: ""))
        XCTAssertEqual(ActionValidation.validated(.openFile(path: "relative/x")), .none)
        XCTAssertEqual(ActionValidation.validated(.shortcut(name: "My Shortcut")), .shortcut(name: "My Shortcut"))
        XCTAssertEqual(ActionValidation.validated(.shortcut(name: "a\nb")), .none)
        XCTAssertEqual(ActionValidation.validated(.shortcut(name: String(repeating: "a", count: 201))), .none)
        XCTAssertEqual(ActionValidation.validated(.shortcut(name: String(repeating: "a", count: 200))),
                       .shortcut(name: String(repeating: "a", count: 200)))
        XCTAssertEqual(ActionValidation.validated(.quitApp(bundleID: String(repeating: "a", count: 256), name: "x")), .none)
        XCTAssertEqual(ActionValidation.validated(.quitApp(bundleID: "com.apple.Safari", name: "Safari")),
                       .quitApp(bundleID: "com.apple.Safari", name: "Safari"))
        XCTAssertEqual(ActionValidation.validated(.system(.lockScreen)), .system(.lockScreen))
        XCTAssertEqual(ActionValidation.validated(.none), .none)
        let masked = ActionValidation.validated(.keystroke(keyCode: 13, modifiers: ModifierBits.command | 0x1, display: "⌘W"))
        XCTAssertEqual(masked, .keystroke(keyCode: 13, modifiers: ModifierBits.command, display: "⌘W"))
    }

    func testCatalog() {
        let ids = ActionCatalog.entries.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count)
        for s in SystemAction.allCases {
            XCTAssertTrue(ids.contains("system.\(s.rawValue)"), "missing \(s.rawValue)")
        }
        XCTAssertEqual(ActionCatalog.search("").count, ActionCatalog.entries.count)
        XCTAssertEqual(ActionCatalog.search("   ").count, ActionCatalog.entries.count)
        let hits = ActionCatalog.search("MISSION")
        XCTAssertTrue(hits.contains(where: { $0.id == "system.missionControl" }))
        XCTAssertTrue(ActionCatalog.search("zzzzqqqq").isEmpty)
        XCTAssertFalse(ActionCatalog.entries(in: .windows).isEmpty)
    }

    func testCodableRoundTripOfEveryActionCase() throws {
        var actions: [GestureAction] = [
            .none,
            .openApp(path: "/Applications/Safari.app", name: "Safari"),
            .quitApp(bundleID: "com.apple.Safari", name: "Safari"),
            .openURL("https://example.com"),
            .openFile(path: "/tmp/file.txt"),
            .shortcut(name: "Do Thing"),
            .keystroke(keyCode: 13, modifiers: ModifierBits.command | ModifierBits.shift, display: "⇧⌘W"),
        ]
        for s in SystemAction.allCases { actions.append(.system(s)) }
        for a in actions {
            let data = try JSONEncoder().encode(a)
            let back = try JSONDecoder().decode(GestureAction.self, from: data)
            XCTAssertEqual(a, back)
        }
    }
}
