import AppKit
import Combine
import CoreGraphics
import Foundation
import SigilCore

// MARK: - Models

struct Finger: Identifiable, Equatable {
    let id: Int32
    var x: Double
    var y: Double
    var size: Double
    var state: Int32
}

/// High-frequency data; only canvases observe it.
final class LiveInk: ObservableObject {
    @Published var ink: Drawing = []
    @Published var fingers: [Finger] = []
}

enum DrawResult: Equatable {
    case matched(id: UUID, name: String, confidence: Double, practice: Bool)
    case rejected
}

struct HistoryItem: Identifiable {
    let id: UUID
    let name: String
    let date: Date
    let practice: Bool
}

// MARK: - Trigger key

enum TriggerKey: String, CaseIterable, Identifiable {
    case option, controlOption, fn

    var id: String { rawValue }

    var label: String {
        switch self {
        case .option: return "⌥ Option"
        case .controlOption: return "⌃⌥ Control-Option"
        case .fn: return "🌐 Fn"
        }
    }

    var symbol: String {
        switch self {
        case .option: return "⌥"
        case .controlOption: return "⌃⌥"
        case .fn: return "fn"
        }
    }

    private var requiredFlags: CGEventFlags {
        switch self {
        case .option: return [.maskAlternate]
        case .controlOption: return [.maskControl, .maskAlternate]
        case .fn: return [.maskSecondaryFn]
        }
    }

    /// Exact modifier match: only the trigger's modifiers (of cmd/ctrl/alt/shift/fn) are down.
    func isHeld() -> Bool {
        let relevant: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn]
        let current = CGEventSource.flagsState(.combinedSessionState).intersection(relevant)
        return current == requiredFlags
    }

    enum State { case held, released, extraModifiers }

    /// released = a required trigger key is up; extraModifiers = trigger still down
    /// but another modifier was added (e.g. ⇧ for a ⌥⇧ shortcut) — not a gesture.
    func state() -> State {
        let relevant: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn]
        let current = CGEventSource.flagsState(.combinedSessionState).intersection(relevant)
        if !current.isSuperset(of: requiredFlags) { return .released }
        return current == requiredFlags ? .held : .extraModifiers
    }
}

// MARK: - Prefs

enum Prefs {
    private static var d: UserDefaults { UserDefaults.standard }

    private static func bool(_ key: String, _ def: Bool) -> Bool {
        d.object(forKey: key) == nil ? def : d.bool(forKey: key)
    }

    static var enabled: Bool {
        get { bool("enabled", true) }
        set { d.set(newValue, forKey: "enabled") }
    }
    static var practice: Bool {
        get { bool("practice", false) }
        set { d.set(newValue, forKey: "practice") }
    }
    static var trigger: TriggerKey {
        get { TriggerKey(rawValue: d.string(forKey: "trigger") ?? "") ?? .option }
        set { d.set(newValue.rawValue, forKey: "trigger") }
    }
    static var sensitivity: Double {
        get {
            guard d.object(forKey: "sensitivity") != nil else { return 0.5 }
            return min(1, max(0, d.double(forKey: "sensitivity")))
        }
        set { d.set(newValue, forKey: "sensitivity") }
    }
    static var maxScore: Double { 1.5 + sensitivity * 3 }
    static var showOverlay: Bool {
        get { bool("showOverlay", true) }
        set { d.set(newValue, forKey: "showOverlay") }
    }
    static var freezePointer: Bool {
        get { bool("freezePointer", true) }
        set { d.set(newValue, forKey: "freezePointer") }
    }
    static var showInDock: Bool {
        get { bool("showInDock", true) }
        set { d.set(newValue, forKey: "showInDock") }
    }
}

// MARK: - Engine

final class DrawingEngine: ObservableObject {
    static let shared = DrawingEngine()

    let live = LiveInk()
    @Published private(set) var drawing = false
    @Published private(set) var result: DrawResult?
    @Published private(set) var recording = false
    @Published private(set) var history: [HistoryItem] = []
    @Published private(set) var trackpadAvailable = false

    private let store = GestureStore.shared
    private var cancellables = Set<AnyCancellable>()

    private var timer: Timer?
    private var started = false

    // Current drawing state
    private var points: Drawing = []
    private var strokeIndex = 0
    private var needNewStroke = false
    private var lastFingerID: Int32?
    private var pointerFrozen = false
    private var generation = 0
    private var lastFrameTime: TimeInterval = 0
    private var onSample: ((Drawing) -> Void)?

    private let minPointDistance = 0.0015
    private let staleFrameInterval = 0.12

    private init() {
        // Recognizer is built per drawing (cheap) so it can respect per-app scope.
    }

    // MARK: Lifecycle

    func start() {
        if started { return }
        started = true
        let mt = Multitouch.shared
        mt.onFrame = { [weak self] fingers in self?.handleFrame(fingers) }
        mt.start()
        trackpadAvailable = mt.available
        let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Always safe to call (app termination): gives the pointer back.
    func restorePointer() {
        _ = CGAssociateMouseAndMouseCursorPosition(1)
        pointerFrozen = false
    }

    func beginRecording(_ onSample: @escaping (Drawing) -> Void) {
        if drawing { abortDrawing() }
        self.onSample = onSample
        recording = true
    }

    func endRecording() {
        recording = false
        onSample = nil
        if drawing { abortDrawing() }
        restorePointer()
        live.fingers = []
    }

    func debugShow(ink: Drawing, result: DrawResult?, overlay: Bool) {
        live.ink = ink
        self.result = result
        if overlay { OverlayController.shared.show() }
    }

    // MARK: Tick

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if !live.fingers.isEmpty, now - lastFrameTime > staleFrameInterval {
            live.fingers = []
            if drawing { penUp() }
        }

        let trigger = Prefs.trigger.state()
        let active = recording || Prefs.enabled
        if drawing {
            if !active {
                abortDrawing()      // gestures switched off mid-draw: never run the action
            } else if trigger == .extraModifiers {
                abortDrawing()      // user is pressing a keyboard shortcut, not drawing
            } else if trigger == .released {
                release()
            }
        } else if trigger == .held && active {
            begin()
        }
    }

    private func begin() {
        generation += 1
        drawing = true
        points = []
        strokeIndex = 0
        needNewStroke = false
        lastFingerID = nil
        live.ink = []
        result = nil
    }

    /// Stop drawing without recognising anything.
    private func abortDrawing() {
        drawing = false
        points = []
        live.ink = []
        lastFingerID = nil
        needNewStroke = false
        restorePointer()
        OverlayController.shared.hide()
    }

    // MARK: Frames

    private func handleFrame(_ fingers: [Finger]) {
        lastFrameTime = ProcessInfo.processInfo.systemUptime
        if drawing || recording {
            live.fingers = fingers
        } else if !live.fingers.isEmpty {
            live.fingers = []
        }
        guard drawing else { return }
        if fingers.count == 1, let f = fingers.first {
            addPoint(f)
        } else {
            penUp()
        }
    }

    private func penUp() {
        if lastFingerID != nil {
            lastFingerID = nil
            if !points.isEmpty { needNewStroke = true }
        }
    }

    private func addPoint(_ f: Finger) {
        if lastFingerID != f.id {
            if !points.isEmpty { needNewStroke = true }
            lastFingerID = f.id
        }
        if !needNewStroke, let last = points.last,
           hypot(f.x - last.x, f.y - last.y) < minPointDistance {
            return
        }
        let first = points.isEmpty
        if needNewStroke {
            strokeIndex += 1
            needNewStroke = false
        }
        points.append(InkPoint(x: f.x, y: f.y, stroke: strokeIndex, size: f.size))
        live.ink = points

        if first {
            if Prefs.showOverlay && !recording { OverlayController.shared.show() }
            if Prefs.freezePointer {
                _ = CGAssociateMouseAndMouseCursorPosition(0)
                pointerFrozen = true
            }
        }
    }

    // MARK: Release

    private func release() {
        drawing = false
        restorePointer()
        let drawn = points
        points = []
        lastFingerID = nil
        needNewStroke = false
        if !recording { live.fingers = [] }

        guard Recognizer.isDrawable(drawn) else {
            live.ink = []
            OverlayController.shared.hide()
            return
        }

        if recording {
            live.ink = []
            onSample?(drawn)
            return
        }

        let practice = Prefs.practice
        var action: GestureAction = .none
        var matchedID: UUID?
        // Only gestures that apply in the app the user is drawing over (global + that app's own).
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let scoped = Recognizer(gestures: store.gestures.filter { $0.applies(to: front) })
        if let m = scoped.best(drawn), m.score <= Prefs.maxScore, let g = store.gesture(m.id) {
            result = .matched(id: g.id, name: g.name,
                              confidence: Recognizer.confidence(score: m.score, maxScore: Prefs.maxScore),
                              practice: practice)
            history.insert(HistoryItem(id: UUID(), name: g.name, date: Date(), practice: practice), at: 0)
            if history.count > 8 { history.removeLast(history.count - 8) }
            action = g.action
            matchedID = g.id
        } else {
            result = .rejected
        }

        if let id = matchedID, !practice {
            ActionRunner.perform(action)
            store.noteUsed(id)
        }

        let gen = generation
        OverlayController.shared.finish(after: 0.9) { [weak self] in
            guard let self = self, self.generation == gen, !self.drawing else { return }
            self.live.ink = []
            self.result = nil
        }
    }
}
