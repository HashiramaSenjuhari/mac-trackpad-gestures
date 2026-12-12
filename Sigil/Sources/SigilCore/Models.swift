import Foundation

// MARK: - Ink

/// One sampled finger position on the trackpad.
/// x, y are the trackpad's normalised coordinates: 0...1, origin bottom-left (y up).
public struct InkPoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    /// Stroke index within one drawing (finger lifted = next stroke).
    public var stroke: Int
    /// Finger contact size reported by the trackpad (used for ink width).
    public var size: Double

    public init(x: Double, y: Double, stroke: Int, size: Double = 1) {
        self.x = x; self.y = y; self.stroke = stroke; self.size = size
    }
}

/// One drawing = all points of all strokes, in order.
public typealias Drawing = [InkPoint]

// MARK: - Gesture

public struct Gesture: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var action: GestureAction
    /// Raw trackpad drawings recorded by the user (not normalised).
    public var samples: [Drawing]
    public var enabled: Bool
    /// 0...1 hue used for this gesture's ink and accents.
    public var hue: Double
    public var created: Date
    public var lastUsed: Date?
    public var useCount: Int
    /// Bundle IDs of the apps this gesture works in. Empty = everywhere (global).
    public var scope: [String]

    public init(id: UUID = UUID(), name: String, action: GestureAction = .none,
                samples: [Drawing] = [], enabled: Bool = true, hue: Double = 0.55,
                created: Date = Date(), lastUsed: Date? = nil, useCount: Int = 0,
                scope: [String] = []) {
        self.id = id; self.name = name; self.action = action; self.samples = samples
        self.enabled = enabled; self.hue = hue; self.created = created
        self.lastUsed = lastUsed; self.useCount = useCount; self.scope = scope
    }

    public var isGlobal: Bool { scope.isEmpty }

    /// Whether this gesture is active when `bundleID` is the frontmost app.
    public func applies(to bundleID: String?) -> Bool {
        guard enabled else { return false }
        if scope.isEmpty { return true }
        guard let b = bundleID else { return false }
        return scope.contains(b)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, action, samples, enabled, hue, created, lastUsed, useCount, scope
    }

    // Tolerant decoding: fields added later (scope) default instead of failing the whole file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        action = try c.decodeIfPresent(GestureAction.self, forKey: .action) ?? .none
        samples = try c.decodeIfPresent([Drawing].self, forKey: .samples) ?? []
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hue = try c.decodeIfPresent(Double.self, forKey: .hue) ?? 0.55
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        lastUsed = try c.decodeIfPresent(Date.self, forKey: .lastUsed)
        useCount = try c.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
        scope = try c.decodeIfPresent([String].self, forKey: .scope) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(action, forKey: .action)
        try c.encode(samples, forKey: .samples)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(hue, forKey: .hue)
        try c.encode(created, forKey: .created)
        try c.encodeIfPresent(lastUsed, forKey: .lastUsed)
        try c.encode(useCount, forKey: .useCount)
        try c.encode(scope, forKey: .scope)
    }
}

// MARK: - Modifier bits

/// Same bit values as AppKit's NSEvent.ModifierFlags raw values, so the app
/// target can convert with NSEvent.ModifierFlags(rawValue:).
public enum ModifierBits {
    public static let shift: UInt   = 1 << 17
    public static let control: UInt = 1 << 18
    public static let option: UInt  = 1 << 19
    public static let command: UInt = 1 << 20
    public static let all: UInt = shift | control | option | command

    /// "⌃⌥⇧⌘" order, as macOS menus show it.
    public static func symbols(_ m: UInt) -> String {
        var s = ""
        if m & control != 0 { s += "⌃" }
        if m & option != 0 { s += "⌥" }
        if m & shift != 0 { s += "⇧" }
        if m & command != 0 { s += "⌘" }
        return s
    }
}

/// A keyboard shortcut to synthesise.
public struct KeySpec: Hashable, Sendable {
    public let keyCode: UInt16
    public let modifiers: UInt   // ModifierBits
    public let display: String   // e.g. "⌘W"
    public init(_ keyCode: UInt16, _ modifiers: UInt, _ display: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.display = display
    }
}

// MARK: - Actions

public enum ActionCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case apps = "Apps"
    case windows = "Windows"
    case tabs = "Tabs"
    case desktop = "Desktop & Spaces"
    case system = "System"
    case web = "Web & Files"
    case automation = "Automation"

    public var id: String { rawValue }
    public var symbol: String {
        switch self {
        case .apps: return "square.grid.2x2"
        case .windows: return "macwindow"
        case .tabs: return "rectangle.stack"
        case .desktop: return "rectangle.3.group"
        case .system: return "gearshape"
        case .web: return "globe"
        case .automation: return "bolt.horizontal"
        }
    }
}

/// How a built-in action is carried out. The app target executes these.
public enum SystemActionImpl: Hashable, Sendable {
    /// Synthesise a keyboard shortcut (needs Accessibility permission).
    case keys(KeySpec)
    /// Act on the frontmost app via NSRunningApplication (no permission needed).
    case frontApp(FrontAppOp)
    /// Run a fixed system binary with fixed arguments (never a shell).
    case process(path: String, args: [String])
    /// Open a system app bundle.
    case openApp(path: String)
}

public enum FrontAppOp: String, Hashable, Sendable { case hide, quit }

/// Built-in actions the user can pick without configuring anything.
public enum SystemAction: String, Codable, CaseIterable, Identifiable, Sendable {
    // Windows
    case closeWindow, minimizeWindow, toggleFullScreen, nextWindow, previousWindow, newWindow
    // Apps
    case switchApp, hideApp, hideOthers, quitFrontApp, forceQuit
    // Tabs
    case newTab, reopenClosedTab, nextTab, previousTab
    // Desktop & Spaces
    case missionControl, appWindows, showDesktop, nextSpace, previousSpace
    // System
    case spotlight, screenshotArea, screenshotTool, lockScreen, sleepDisplay

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .closeWindow: return "Close Window"
        case .minimizeWindow: return "Minimize Window"
        case .toggleFullScreen: return "Toggle Full Screen"
        case .nextWindow: return "Next Window"
        case .previousWindow: return "Previous Window"
        case .newWindow: return "New Window"
        case .switchApp: return "Switch to Last App"
        case .hideApp: return "Hide Current App"
        case .hideOthers: return "Hide Other Apps"
        case .quitFrontApp: return "Quit Current App"
        case .forceQuit: return "Force Quit…"
        case .newTab: return "New Tab"
        case .reopenClosedTab: return "Reopen Closed Tab"
        case .nextTab: return "Next Tab"
        case .previousTab: return "Previous Tab"
        case .missionControl: return "Mission Control"
        case .appWindows: return "App Windows"
        case .showDesktop: return "Show Desktop"
        case .nextSpace: return "Next Desktop"
        case .previousSpace: return "Previous Desktop"
        case .spotlight: return "Spotlight"
        case .screenshotArea: return "Screenshot Area"
        case .screenshotTool: return "Screenshot Tool"
        case .lockScreen: return "Lock Screen"
        case .sleepDisplay: return "Sleep Display"
        }
    }

    public var symbol: String {
        switch self {
        case .closeWindow: return "xmark.square"
        case .minimizeWindow: return "minus.square"
        case .toggleFullScreen: return "arrow.up.left.and.arrow.down.right"
        case .nextWindow: return "rectangle.righthalf.inset.filled.arrow.right"
        case .previousWindow: return "rectangle.lefthalf.inset.filled.arrow.left"
        case .newWindow: return "macwindow.badge.plus"
        case .switchApp: return "arrow.left.arrow.right.square"
        case .hideApp: return "eye.slash"
        case .hideOthers: return "eye.trianglebadge.exclamationmark"
        case .quitFrontApp: return "power"
        case .forceQuit: return "exclamationmark.octagon"
        case .newTab: return "plus.rectangle.on.rectangle"
        case .reopenClosedTab: return "arrow.uturn.backward.square"
        case .nextTab: return "chevron.right.square"
        case .previousTab: return "chevron.left.square"
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "rectangle.stack"
        case .showDesktop: return "menubar.dock.rectangle"
        case .nextSpace: return "arrow.right.to.line"
        case .previousSpace: return "arrow.left.to.line"
        case .spotlight: return "magnifyingglass"
        case .screenshotArea: return "camera.viewfinder"
        case .screenshotTool: return "camera.on.rectangle"
        case .lockScreen: return "lock"
        case .sleepDisplay: return "moon.zzz"
        }
    }

    public var category: ActionCategory {
        switch self {
        case .closeWindow, .minimizeWindow, .toggleFullScreen, .nextWindow, .previousWindow, .newWindow:
            return .windows
        case .switchApp, .hideApp, .hideOthers, .quitFrontApp, .forceQuit:
            return .apps
        case .newTab, .reopenClosedTab, .nextTab, .previousTab:
            return .tabs
        case .missionControl, .appWindows, .showDesktop, .nextSpace, .previousSpace:
            return .desktop
        case .spotlight, .screenshotArea, .screenshotTool, .lockScreen, .sleepDisplay:
            return .system
        }
    }

    public var implementation: SystemActionImpl {
        let c = ModifierBits.command, s = ModifierBits.shift, o = ModifierBits.option, k = ModifierBits.control
        switch self {
        case .closeWindow:      return .keys(KeySpec(13, c, "⌘W"))
        case .minimizeWindow:   return .keys(KeySpec(46, c, "⌘M"))
        case .toggleFullScreen: return .keys(KeySpec(3, c | k, "⌃⌘F"))
        case .nextWindow:       return .keys(KeySpec(50, c, "⌘`"))
        case .previousWindow:   return .keys(KeySpec(50, c | s, "⇧⌘`"))
        case .newWindow:        return .keys(KeySpec(45, c, "⌘N"))
        case .switchApp:        return .keys(KeySpec(48, c, "⌘⇥"))
        case .hideApp:          return .frontApp(.hide)
        case .hideOthers:       return .keys(KeySpec(4, c | o, "⌥⌘H"))
        case .quitFrontApp:     return .frontApp(.quit)
        case .forceQuit:        return .keys(KeySpec(53, c | o, "⌥⌘⎋"))
        case .newTab:           return .keys(KeySpec(17, c, "⌘T"))
        case .reopenClosedTab:  return .keys(KeySpec(17, c | s, "⇧⌘T"))
        case .nextTab:          return .keys(KeySpec(48, k, "⌃⇥"))
        case .previousTab:      return .keys(KeySpec(48, k | s, "⌃⇧⇥"))
        case .missionControl:   return .openApp(path: "/System/Applications/Mission Control.app")
        case .appWindows:       return .keys(KeySpec(125, k, "⌃↓"))
        case .showDesktop:      return .process(path: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control", args: ["1"])
        case .nextSpace:        return .keys(KeySpec(124, k, "⌃→"))
        case .previousSpace:    return .keys(KeySpec(123, k, "⌃←"))
        case .spotlight:        return .keys(KeySpec(49, c, "⌘Space"))
        case .screenshotArea:   return .keys(KeySpec(21, c | s, "⇧⌘4"))
        case .screenshotTool:   return .keys(KeySpec(23, c | s, "⇧⌘5"))
        case .lockScreen:       return .keys(KeySpec(12, c | k, "⌃⌘Q"))
        case .sleepDisplay:     return .process(path: "/usr/bin/pmset", args: ["displaysleepnow"])
        }
    }

    /// Shown under the title in the picker.
    public var detail: String {
        switch implementation {
        case .keys(let k): return k.display
        case .frontApp: return "Front app"
        case .process, .openApp: return "System"
        }
    }

    public var needsAccessibility: Bool {
        if case .keys = implementation { return true }
        return false
    }
}

/// What a gesture does when recognised.
public enum GestureAction: Codable, Hashable, Sendable {
    case none
    case system(SystemAction)
    case openApp(path: String, name: String)
    /// bundleID of the app to quit; name for display.
    case quitApp(bundleID: String, name: String)
    case openURL(String)
    case openFile(path: String)
    /// Name of a Shortcuts.app shortcut (run via /usr/bin/shortcuts, no shell).
    case shortcut(name: String)
    /// Custom keyboard shortcut. modifiers = ModifierBits.
    case keystroke(keyCode: UInt16, modifiers: UInt, display: String)

    public var title: String {
        switch self {
        case .none: return "No action"
        case .system(let s): return s.title
        case .openApp(_, let name): return name.isEmpty ? "Open App…" : "Open \(name)"
        case .quitApp(_, let name): return name.isEmpty ? "Quit App…" : "Quit \(name)"
        case .openURL(let s):
            if let host = URL(string: s)?.host { return "Open \(host)" }
            return s.isEmpty ? "Open Website…" : "Open \(s)"
        case .openFile(let p): return p.isEmpty ? "Open File…" : "Open \((p as NSString).lastPathComponent)"
        case .shortcut(let n): return n.isEmpty ? "Run Shortcut…" : "Run “\(n)”"
        case .keystroke(_, _, let d): return d.isEmpty ? "Press Keys…" : "Press \(d)"
        }
    }

    public var symbol: String {
        switch self {
        case .none: return "circle.dashed"
        case .system(let s): return s.symbol
        case .openApp: return "arrow.up.forward.app"
        case .quitApp: return "xmark.app"
        case .openURL: return "globe"
        case .openFile: return "doc"
        case .shortcut: return "square.2.layers.3d"
        case .keystroke: return "command"
        }
    }

    public var category: ActionCategory? {
        switch self {
        case .none: return nil
        case .system(let s): return s.category
        case .openApp, .quitApp: return .apps
        case .openURL, .openFile: return .web
        case .shortcut, .keystroke: return .automation
        }
    }

    public var needsAccessibility: Bool {
        switch self {
        case .system(let s): return s.needsAccessibility
        case .keystroke: return true
        default: return false
        }
    }

    /// True when the action still needs the user to fill something in.
    public var isIncomplete: Bool {
        switch self {
        case .openApp(let p, _): return p.isEmpty
        case .quitApp(let b, _): return b.isEmpty
        case .openURL(let s): return s.isEmpty
        case .openFile(let p): return p.isEmpty
        case .shortcut(let n): return n.isEmpty
        case .keystroke(_, _, let d): return d.isEmpty
        default: return false
        }
    }
}

// MARK: - Picker catalog

/// One tile in the action picker.
public struct CatalogEntry: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Ready to use as-is.
        case fixed(GestureAction)
        /// Needs an app chosen from installed apps.
        case chooseAppToOpen
        /// Needs an app chosen (running or installed) to quit.
        case chooseAppToQuit
        case enterURL
        case chooseFile
        case chooseShortcut
        case recordKeys
    }
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let category: ActionCategory
    public let kind: Kind
    public let needsAccessibility: Bool
}

public enum ActionCatalog {
    public static let entries: [CatalogEntry] = {
        var e: [CatalogEntry] = [
            CatalogEntry(id: "openApp", title: "Open App", subtitle: "Launch or switch to an app",
                         symbol: "arrow.up.forward.app", category: .apps, kind: .chooseAppToOpen, needsAccessibility: false),
            CatalogEntry(id: "quitApp", title: "Quit App", subtitle: "Quit a specific app",
                         symbol: "xmark.app", category: .apps, kind: .chooseAppToQuit, needsAccessibility: false),
            CatalogEntry(id: "openURL", title: "Open Website", subtitle: "Any https:// link",
                         symbol: "globe", category: .web, kind: .enterURL, needsAccessibility: false),
            CatalogEntry(id: "openFile", title: "Open File or Folder", subtitle: "With its default app",
                         symbol: "doc", category: .web, kind: .chooseFile, needsAccessibility: false),
            CatalogEntry(id: "shortcut", title: "Run Shortcut", subtitle: "From the Shortcuts app",
                         symbol: "square.2.layers.3d", category: .automation, kind: .chooseShortcut, needsAccessibility: false),
            CatalogEntry(id: "keystroke", title: "Press Keys", subtitle: "Any keyboard shortcut",
                         symbol: "command", category: .automation, kind: .recordKeys, needsAccessibility: true),
        ]
        for s in SystemAction.allCases {
            e.append(CatalogEntry(id: "system.\(s.rawValue)", title: s.title, subtitle: s.detail,
                                  symbol: s.symbol, category: s.category, kind: .fixed(.system(s)),
                                  needsAccessibility: s.needsAccessibility))
        }
        return e
    }()

    public static func entries(in category: ActionCategory) -> [CatalogEntry] {
        entries.filter { $0.category == category }
    }

    /// Case-insensitive search over title, subtitle and category.
    public static func search(_ query: String) -> [CatalogEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return entries }
        return entries.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
                || $0.category.rawValue.lowercased().contains(q)
        }
    }
}
