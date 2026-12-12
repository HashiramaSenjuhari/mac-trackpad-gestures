# Sigil — module contract (all agents code against this)

Sigil is a macOS 14+ menu-bar + window app: hold a trigger key (⌥ by default), draw a
shape with one finger on the trackpad, release → the recognised gesture's action runs.
Swift tools 5.9 (Swift 5 language mode). **No `@MainActor` annotations anywhere**
(everything UI/engine runs on the main thread by convention) — avoids isolation errors.
Nothing may use a shell (`/bin/sh -c`), the network, or `osascript`.

Package layout (`Sigil/`):

```
Package.swift                      (exists)
Sources/SigilCore/Models.swift     (exists — READ IT: InkPoint, Drawing, Gesture, GestureAction,
                                    SystemAction, SystemActionImpl, KeySpec, ModifierBits,
                                    ActionCategory, CatalogEntry, ActionCatalog)
Sources/SigilCore/*.swift          agent CORE
Tests/SigilCoreTests/*.swift       agent CORE
Sources/Sigil/Engine/*.swift       agent ENGINE
Sources/Sigil/UI/*.swift           agent UI
Sources/Sigil/SigilApp.swift       agent UI
Resources/, scripts/, ../.github/  agent PACKAGING
```

SigilCore must be Foundation (+Combine) only — no AppKit/SwiftUI — and every API used by
the app target must be `public`.

## SigilCore (agent CORE)

```swift
public enum Ink {
    public static let trackpadAspect: Double            // 1.6 (width / height)
    public static func pathLength(_ d: Drawing) -> Double            // within-stroke length, raw coords
    /// Fit drawing into a 0...1 square (y up), true aspect (x * trackpadAspect), centred, padding each side.
    public static func fitted(_ d: Drawing, padding: Double = 0.08) -> Drawing
}

public struct Match: Equatable { public let id: UUID; public let score: Double }

public struct Recognizer {                                  // $P point-cloud recogniser, N = 32
    public init(gestures: [Gesture])                        // templates from ENABLED gestures' samples
    public var isEmpty: Bool { get }
    public func best(_ d: Drawing) -> Match?                // lowest $P distance; nil if no templates / drawing too small
    public static func distance(_ a: Drawing, _ b: Drawing) -> Double?   // nil if either can't normalise
    public static func consistency(_ samples: [Drawing]) -> Double?      // mean pairwise distance, nil if < 2
    public static func confidence(score: Double, maxScore: Double) -> Double   // 0...1, 1 = perfect
    public static func isDrawable(_ d: Drawing) -> Bool     // >= 8 points and pathLength > 0.04
}

public final class GestureStore: ObservableObject {
    public static let shared: GestureStore                  // see "data folder" below
    public init(folder: URL)                                // tests use a temp folder
    @Published public private(set) var gestures: [Gesture]
    @Published public var loadWarning: String?             // user-facing message, nil = fine
    @Published public private(set) var saveError: String?
    public let folder: URL
    public let file: URL                                    // folder/gestures.json
    public func gesture(_ id: UUID) -> Gesture?
    public func add(_ g: Gesture)
    public func update(_ g: Gesture)                        // replace by id; no-op if missing
    public func delete(_ id: UUID)
    public func move(from: IndexSet, to: Int)
    public func noteUsed(_ id: UUID)                        // useCount += 1, lastUsed = now
    public func flush()                                     // write pending changes synchronously
    public func similarGesture(to samples: [Drawing], excluding: UUID?, maxScore: Double) -> Gesture?
}
```
Store rules: folder created 0700, file written `.atomic` then chmod 0600, debounced ~0.4 s
on main queue; ISO-8601 dates both ways. Unreadable file → rename aside to
`gestures-unreadable-<unix>.json`, set `loadWarning`, start empty; if the rename fails,
go read-only (never overwrite). Sanitise on load: name ≤ 40 chars, drop samples < 2 points,
non-finite points, `ActionValidation.validated` actions.
Data folder: env `SIGIL_DATA_DIR` if set; else if env `SIGIL_DEMO == "1"` a fresh temp folder
seeded with `DemoData.gestures()`; else `~/Library/Application Support/Sigil`.

```swift
public enum ActionValidation {
    public static let allowedURLSchemes: Set<String>       // ["http", "https"]
    public static func url(_ s: String) -> URL?             // trims, adds "https://" if no scheme, requires host
    public static func validated(_ a: GestureAction) -> GestureAction   // invalid → .none (openApp path must end .app or be empty, etc.)
}

public enum DemoData {
    public static func gestures() -> [Gesture]              // 4 synthetic gestures (T, B, circle, zig-zag), 3 jittered samples each, varied actions/hues
    public static func sampleInk(_ letter: String) -> Drawing   // "T","B","O","Z" raw trackpad-coord drawing
}
```

## App target — ENGINE (agent ENGINE), files in Sources/Sigil/Engine/

```swift
struct Finger: Identifiable, Equatable { let id: Int32; var x: Double; var y: Double; var size: Double; var state: Int32 }

final class LiveInk: ObservableObject {                     // high-frequency data, only canvases observe it
    @Published var ink: Drawing = []
    @Published var fingers: [Finger] = []                   // currently touching fingers
}

enum DrawResult: Equatable {
    case matched(id: UUID, name: String, confidence: Double, practice: Bool)
    case rejected
}
struct HistoryItem: Identifiable { let id: UUID; let name: String; let date: Date; let practice: Bool }

enum TriggerKey: String, CaseIterable, Identifiable {      // stored in UserDefaults "trigger"
    case option, controlOption, fn
    var id: String { rawValue }
    var label: String      // "⌥ Option", "⌃⌥ Control-Option", "🌐 Fn"
    var symbol: String     // "⌥", "⌃⌥", "fn"
    func isHeld() -> Bool  // exact modifier match via CGEventSource.flagsState
}

enum Prefs {                                                // UserDefaults.standard, keys + defaults:
    static var enabled: Bool        // "enabled"        true
    static var practice: Bool       // "practice"       false   (recognise + show, don't run)
    static var trigger: TriggerKey  // "trigger"        .option
    static var sensitivity: Double  // "sensitivity"    0.5     (0 strict … 1 relaxed)
    static var maxScore: Double     // 1.5 + sensitivity * 3
    static var showOverlay: Bool    // "showOverlay"    true
    static var freezePointer: Bool  // "freezePointer"  true
    static var showInDock: Bool     // "showInDock"     true
}

final class DrawingEngine: ObservableObject {
    static let shared: DrawingEngine
    let live: LiveInk
    @Published private(set) var drawing: Bool               // trigger held (ink may be empty)
    @Published private(set) var result: DrawResult?         // last outcome, cleared after overlay fades
    @Published private(set) var recording: Bool             // recorder sheet active
    @Published private(set) var history: [HistoryItem]      // newest first, max 8
    @Published private(set) var trackpadAvailable: Bool
    func start()                                            // start Multitouch + 30 ms tick timer
    func beginRecording(_ onSample: @escaping (Drawing) -> Void)   // trigger+draw+release → onSample, no recognition
    func endRecording()
    func debugShow(ink: Drawing, result: DrawResult?, overlay: Bool)  // for SIGIL_DEMO_SCREEN screenshots
}

final class OverlayController {                             // full-screen click-through ink overlay
    static let shared: OverlayController
    func show()
    func finish(after delay: Double, _ done: @escaping () -> Void)
    func hide()
}

enum ActionRunner {
    static func perform(_ a: GestureAction)                 // executes every GestureAction / SystemActionImpl
}

enum Permissions {
    static var accessibility: Bool { get }                  // AXIsProcessTrusted()
    static func requestAccessibility()                      // prompt
}
```
The overlay's SwiftUI content is `InkOverlayView(engine: DrawingEngine, live: LiveInk, store: GestureStore)`
— written by agent UI; OverlayController hosts it in an NSHostingView.

## App target — UI (agent UI), files in Sources/Sigil/UI/ + Sources/Sigil/SigilApp.swift

Must provide (used by ENGINE): `struct InkOverlayView: View { init(engine: DrawingEngine, live: LiveInk, store: GestureStore) }`.
Owns: `@main struct SigilApp`, `AppDelegate`, Theme, all views, `InstalledApps`.
`SIGIL_DEMO_SCREEN` env (with `SIGIL_DEMO=1`) = `main` | `recorder` | `picker` | `settings` | `overlay`
opens that screen at launch with demo content, for CI screenshots.

## PACKAGING (agent PACKAGING)

`Resources/Info.plist` (placeholders `__VERSION__`, `__BUILD__`), `Resources/Sigil.entitlements`,
`scripts/make-icon.swift`, `scripts/build.sh`, `VERSION` (exists), repo-root
`.github/workflows/sigil.yml`, `Sigil/README.md`, `Sigil/SECURITY.md`.
Bundle id: `io.github.hashiramasenjuhari.sigil`.
