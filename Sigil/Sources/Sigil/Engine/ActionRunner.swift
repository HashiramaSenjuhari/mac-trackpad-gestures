import AppKit
import ApplicationServices
import Foundation
import SigilCore

enum Permissions {
    static var accessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// After an update, System Settings can show Sigil as ON while this build is not
    /// actually trusted (the switch belongs to the previous build's signature).
    /// Clears Sigil's own stale entry (`tccutil reset Accessibility <our bundle id>` —
    /// a fixed system binary with argv, no shell, affects only Sigil), then asks again
    /// and opens the Accessibility pane so the user can switch the new entry on.
    static func repairAccessibility(_ done: @escaping (Bool) -> Void) {
        guard let bundleID = Bundle.main.bundleIdentifier else { done(false); return }
        DispatchQueue.global(qos: .userInitiated).async {
            var ok = false
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "Accessibility", bundleID]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do {
                try p.run()
                p.waitUntilExit()
                ok = p.terminationStatus == 0
            } catch {
                ok = false
            }
            DispatchQueue.main.async {
                requestAccessibility()
                openAccessibilitySettings()
                done(ok)
            }
        }
    }
}

enum ActionRunner {
    static func perform(_ action: GestureAction) {
        switch ActionValidation.validated(action) {
        case .none:
            break
        case .system(let s):
            run(s.implementation)
        case .openApp(let path, _):
            openApp(path: path)
        case .quitApp(let bundleID, _):
            guard !bundleID.isEmpty, bundleID != Bundle.main.bundleIdentifier else { return }
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
                app.terminate()
            }
        case .openURL(let s):
            if let url = ActionValidation.url(s) { NSWorkspace.shared.open(url) }
        case .openFile(let path):
            guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        case .shortcut(let name):
            guard !name.isEmpty, !name.hasPrefix("-") else { return }
            runProcess(path: "/usr/bin/shortcuts", args: ["run", name])
        case .keystroke(let keyCode, let modifiers, _):
            pressKeys(keyCode: keyCode, modifiers: modifiers)
        }
    }

    private static func run(_ impl: SystemActionImpl) {
        switch impl {
        case .keys(let spec):
            pressKeys(keyCode: spec.keyCode, modifiers: spec.modifiers)
        case .frontApp(let op):
            guard let app = NSWorkspace.shared.frontmostApplication,
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
            switch op {
            case .hide: _ = app.hide()
            case .quit: _ = app.terminate()
            }
        case .process(let path, let args):
            runProcess(path: path, args: args)
        case .openApp(let path):
            openApp(path: path)
        }
    }

    private static func openApp(path: String) {
        guard !path.isEmpty, path.hasSuffix(".app"), FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                           configuration: NSWorkspace.OpenConfiguration(),
                                           completionHandler: nil)
    }

    private static func runProcess(path: String, args: [String]) {
        guard FileManager.default.isExecutableFile(atPath: path) else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { NSSound.beep() }
    }

    // MARK: Key synthesis

    private static func pressKeys(keyCode: UInt16, modifiers: UInt) {
        guard AXIsProcessTrusted() else {
            Permissions.requestAccessibility()
            NSSound.beep()
            return
        }
        guard let src = CGEventSource(stateID: .hidSystemState) else { return }

        let table: [(bit: UInt, code: CGKeyCode, flag: CGEventFlags)] = [
            (ModifierBits.control, 59, .maskControl),
            (ModifierBits.option, 58, .maskAlternate),
            (ModifierBits.shift, 56, .maskShift),
            (ModifierBits.command, 55, .maskCommand),
        ]
        let active = table.filter { modifiers & $0.bit != 0 }

        func post(_ code: CGKeyCode, down: Bool, flags: CGEventFlags, isModifier: Bool) {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { return }
            if isModifier { e.type = .flagsChanged }
            e.flags = flags
            e.post(tap: .cghidEventTap)
            usleep(2000)
        }

        var flags: CGEventFlags = []
        for m in active {
            flags.insert(m.flag)
            post(m.code, down: true, flags: flags, isModifier: true)
        }
        post(CGKeyCode(keyCode), down: true, flags: flags, isModifier: false)
        post(CGKeyCode(keyCode), down: false, flags: flags, isModifier: false)
        for m in active.reversed() {
            flags.remove(m.flag)
            post(m.code, down: false, flags: flags, isModifier: true)
        }
    }
}
