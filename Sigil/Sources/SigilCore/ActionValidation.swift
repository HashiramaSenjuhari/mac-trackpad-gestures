import Foundation

public enum ActionValidation {
    public static let allowedURLSchemes: Set<String> = ["http", "https"]

    /// Trims, adds "https://" if there is no scheme, requires an http(s) scheme and a host.
    public static func url(_ s: String) -> URL? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard let u = URL(string: t) else { return nil }
        guard let scheme = u.scheme?.lowercased(), allowedURLSchemes.contains(scheme) else { return nil }
        guard let host = u.host, !host.isEmpty else { return nil }
        return u
    }

    /// Returns the action unchanged when valid (keystroke modifiers are masked), otherwise `.none`.
    /// Empty paths / names / URLs are "incomplete" drafts and are kept.
    public static func validated(_ a: GestureAction) -> GestureAction {
        switch a {
        case .none, .system:
            return a
        case .openURL(let s):
            if s.isEmpty { return a }
            return url(s) != nil ? a : .none
        case .openApp(let path, _):
            if path.isEmpty { return a }
            var p = path
            while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
            return p.lowercased().hasSuffix(".app") ? a : .none
        case .openFile(let path):
            if path.isEmpty { return a }
            return path.hasPrefix("/") ? a : .none
        case .shortcut(let name):
            if name.count > 200 { return .none }
            if name.rangeOfCharacter(from: .newlines) != nil { return .none }
            return a
        case .keystroke(let code, let mods, let display):
            return .keystroke(keyCode: code, modifiers: mods & ModifierBits.all, display: display)
        case .quitApp(let bundleID, _):
            return bundleID.count <= 255 ? a : .none
        }
    }
}
