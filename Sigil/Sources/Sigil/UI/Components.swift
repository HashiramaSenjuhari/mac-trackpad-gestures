import SwiftUI
import AppKit
import SigilCore

// MARK: - App icon / name helpers (cached)

private let appIconCache = NSCache<NSString, NSImage>()
private var appIconMisses = Set<String>()
private var appNameCache: [String: String] = [:]

/// Icon of the app with this bundle ID, nil when it is not installed.
func appIcon(bundleID: String) -> NSImage? {
    let key = bundleID as NSString
    if let hit = appIconCache.object(forKey: key) { return hit }
    if appIconMisses.contains(bundleID) { return nil }
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
        appIconMisses.insert(bundleID)
        return nil
    }
    let img = NSWorkspace.shared.icon(forFile: url.path)
    img.size = NSSize(width: 32, height: 32)
    appIconCache.setObject(img, forKey: key)
    return img
}

/// Human name of the app with this bundle ID (falls back to the last bundle-ID component).
func appName(bundleID: String) -> String {
    if let cached = appNameCache[bundleID] { return cached }
    var name = ""
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
        let bundle = Bundle(url: url)
        let display = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        let short = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
        if let d = display, !d.isEmpty { name = d }
        else if let s = short, !s.isEmpty { name = s }
        else { name = url.deletingPathExtension().lastPathComponent }
    }
    if name.isEmpty {
        let last: String = bundleID.split(separator: ".").last.map { String($0) } ?? bundleID
        name = last.capitalized
    }
    appNameCache[bundleID] = name
    return name
}

/// The shortcut text ("⌘W") when the action presses keys, else nil.
func keyDisplay(for action: GestureAction) -> String? {
    switch action {
    case .system(let s):
        if case .keys(let k) = s.implementation { return k.display }
        return nil
    case .keystroke(_, _, let d):
        return d.isEmpty ? nil : d
    default:
        return nil
    }
}

/// True when the gesture has no usable action yet.
func gestureNeedsAction(_ g: Gesture) -> Bool {
    if case .none = g.action { return true }
    return g.action.isIncomplete
}

/// Distinct bundle IDs used in any gesture's scope, sorted by app name.
func scopedBundleIDs(_ gestures: [Gesture]) -> [String] {
    var seen = Set<String>()
    var out: [String] = []
    for g in gestures {
        for b in g.scope where !seen.contains(b) {
            seen.insert(b)
            out.append(b)
        }
    }
    return out.sorted { appName(bundleID: $0).localizedCaseInsensitiveCompare(appName(bundleID: $1)) == .orderedAscending }
}

// MARK: - KeycapRow

struct KeycapRow: View {
    let display: String
    var size: CGFloat = 11

    init(display: String, size: CGFloat = 11) {
        self.display = display
        self.size = size
    }

    /// "⇧⌘`" → ["⇧", "⌘", "`"], "⌘Space" → ["⌘", "Space"].
    static func split(_ s: String) -> [String] {
        let mods: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
        var caps: [String] = []
        var rest = ""
        var leading = true
        for ch in s {
            if leading && mods.contains(ch) {
                caps.append(String(ch))
            } else {
                leading = false
                rest.append(ch)
            }
        }
        let trimmed = rest.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { caps.append(trimmed) }
        return caps
    }

    var body: some View {
        let caps: [String] = KeycapRow.split(display)
        HStack(spacing: size * 0.28) {
            ForEach(Array(caps.enumerated()), id: \.offset) { _, cap in
                Keycap(text: cap, size: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(display)
    }
}

private struct Keycap: View {
    let text: String
    let size: CGFloat

    var body: some View {
        let radius: CGFloat = size * 0.34
        Text(text)
            .font(.system(size: size, weight: .medium, design: .rounded))
            .foregroundStyle(Color.white.opacity(0.88))
            .fixedSize()
            .padding(.horizontal, size * 0.32)
            .frame(minWidth: size * 1.75, minHeight: size * 1.6)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.15), Color.white.opacity(0.07)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.65), radius: 0, x: 0, y: max(1, size * 0.1))
    }
}

// MARK: - AnimatedGlyph

/// Glowing ink of a drawing that replays stroke by stroke (on hover, on `replaying(_:)`
/// token change, or in a loop with `autoplay`). Static full glyph otherwise.
struct AnimatedGlyph: View {
    var drawing: Drawing
    var hue: Double
    var lineWidth: CGFloat
    var autoplay: Bool
    var replayToken: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playStart: Date? = nil
    @State private var runToken: Int = 0

    private static let duration: Double = 0.9
    private static let loopPause: Double = 0.9

    init(drawing: Drawing, hue: Double, lineWidth: CGFloat = 3, autoplay: Bool = false) {
        self.drawing = drawing
        self.hue = hue
        self.lineWidth = lineWidth
        self.autoplay = autoplay
    }

    /// Replays the animation whenever `token` changes (e.g. when the parent card is hovered).
    func replaying(_ token: Int) -> AnimatedGlyph {
        var copy = self
        copy.replayToken = token
        return copy
    }

    var body: some View {
        let fitted: Drawing = Ink.fitted(drawing)
        Group {
            if reduceMotion || (playStart == nil && !autoplay) {
                glyph(fitted, fraction: 1, animating: false)
            } else {
                TimelineView(.animation) { context in
                    glyph(fitted, fraction: fraction(at: context.date), animating: true)
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { start() }
        }
        .onChange(of: replayToken) { _, _ in start() }
        .accessibilityHidden(true)
    }

    private func start() {
        if reduceMotion { return }
        runToken += 1
        let token = runToken
        playStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + AnimatedGlyph.duration + 0.15) {
            if runToken == token { playStart = nil }
        }
    }

    private func fraction(at date: Date) -> Double {
        let elapsed: Double
        if autoplay {
            let cycle = AnimatedGlyph.duration + AnimatedGlyph.loopPause
            elapsed = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
        } else if let s = playStart {
            elapsed = date.timeIntervalSince(s)
        } else {
            return 1
        }
        let f = max(0, min(1, elapsed / AnimatedGlyph.duration))
        return f * f * (3 - 2 * f)
    }

    private func glyph(_ fitted: Drawing, fraction: Double, animating: Bool) -> some View {
        let shown: Drawing = fraction >= 1 ? fitted : AnimatedGlyph.partial(fitted, fraction)
        let starts: [InkPoint] = InkGeometry.strokes(fitted).compactMap { $0.first }
        let visibleStarts: Int = min(starts.count, max(1, InkGeometry.strokes(shown).count))
        let tip: Bool = animating && fraction < 1 && !shown.isEmpty
        return ZStack {
            InkCanvas(ink: shown, hue: hue, showPenTip: tip, lineWidth: lineWidth, glow: 0.6)
            StartDots(starts: Array(starts.prefix(visibleStarts)), hue: hue, lineWidth: lineWidth)
        }
    }

    /// Drawing truncated at `fraction` of its total within-stroke length, true stroke order.
    static func partial(_ d: Drawing, _ fraction: Double) -> Drawing {
        guard d.count > 1 else { return d }
        func seg(_ a: InkPoint, _ b: InkPoint) -> Double {
            let dx = b.x - a.x
            let dy = b.y - a.y
            return (dx * dx + dy * dy).squareRoot()
        }
        var total = 0.0
        for i in 1..<d.count where d[i].stroke == d[i - 1].stroke {
            total += seg(d[i - 1], d[i])
        }
        let target = total * max(0, min(1, fraction))
        var out: Drawing = [d[0]]
        var acc = 0.0
        for i in 1..<d.count {
            let a = d[i - 1]
            let b = d[i]
            if a.stroke != b.stroke {
                out.append(b)
                continue
            }
            let s = seg(a, b)
            if acc + s >= target {
                let t = s > 0 ? (target - acc) / s : 0
                var p = b
                p.x = a.x + (b.x - a.x) * t
                p.y = a.y + (b.y - a.y) * t
                out.append(p)
                return out
            }
            acc += s
            out.append(b)
        }
        return out
    }
}

/// Hollow ring at the start of each stroke.
private struct StartDots: View {
    let starts: [InkPoint]
    let hue: Double
    let lineWidth: CGFloat

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let r = lineWidth * 1.15
            for s in starts {
                let c = InkGeometry.point(s, in: rect)
                let area = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                context.stroke(Path(ellipseIn: area), with: .color(Color.white.opacity(0.85)), lineWidth: 1.2)
                context.stroke(Path(ellipseIn: area.insetBy(dx: -1.2, dy: -1.2)),
                               with: .color(Theme.accent(hue).opacity(0.5)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - ScopeBadge

struct ScopeBadge: View {
    let scope: [String]

    init(scope: [String]) {
        self.scope = scope
    }

    private var label: String {
        if scope.isEmpty { return "Works everywhere" }
        let names: [String] = scope.map { appName(bundleID: $0) }
        return "Works in " + names.joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: 5) {
            if scope.isEmpty {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                Text("Everywhere")
            } else {
                HStack(spacing: -3) {
                    ForEach(Array(scope.prefix(3).enumerated()), id: \.offset) { _, b in
                        ScopeIcon(bundleID: b)
                    }
                }
                if scope.count == 1 {
                    Text(appName(bundleID: scope[0]))
                } else if scope.count > 3 {
                    Text("+\(scope.count - 3)")
                }
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Color.white.opacity(0.78))
        .lineLimit(1)
        .padding(.leading, scope.isEmpty ? 7 : 4)
        .padding(.trailing, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

private struct ScopeIcon: View {
    let bundleID: String

    var body: some View {
        Group {
            if let img = appIcon(bundleID: bundleID) {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app.dashed")
                    .resizable()
                    .scaledToFit()
                    .padding(2)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .frame(width: 16, height: 16)
    }
}

// MARK: - ActionLine (action symbol + title + keycaps)

struct ActionLine: View {
    let action: GestureAction
    var hue: Double = Theme.defaultHue
    var size: CGFloat = 13

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: action.symbol)
                .font(.system(size: size - 2, weight: .semibold))
                .foregroundStyle(Theme.accent(hue))
                .frame(width: size + 9, height: size + 9)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.accentSoft(hue))
                )
            Text(action.title)
                .font(.system(size: size))
                .foregroundStyle(Theme.text.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, alignment: .leading)
            Spacer(minLength: 4)
            if let keys = keyDisplay(for: action) {
                KeycapRow(display: keys, size: size - 3)
                    .fixedSize()
                    .layoutPriority(1)
            }
        }
    }
}

// MARK: - ActionSentence

/// "Hold ⌥ · draw [glyph] T · in Everywhere → ⌘ Open Terminal"
struct ActionSentence: View {
    let gesture: Gesture
    let trigger: TriggerKey

    init(gesture: Gesture, trigger: TriggerKey) {
        self.gesture = gesture
        self.trigger = trigger
    }

    private var spoken: String {
        let scopeText: String = gesture.isGlobal
            ? "everywhere"
            : "in " + gesture.scope.map { appName(bundleID: $0) }.joined(separator: ", ")
        return "Hold \(trigger.label), draw \(gesture.name), \(scopeText): \(gesture.action.title)"
    }

    var body: some View {
        // Full sentence when there is room; otherwise a two-line layout whose
        // name and action truncate instead of spilling outside the card.
        ViewThatFits(in: .horizontal) {
            fullRow
            stackedRows
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var nameText: some View {
        Text(gesture.name.isEmpty ? "Untitled" : gesture.name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .truncationMode(.tail)
    }

    private var fullRow: some View {
        HStack(spacing: 7) {
            word("Hold")
            KeycapRow(display: trigger.symbol, size: 11)
            separator
            word("draw")
            miniGlyph
            nameText
            separator
            word("in")
            ScopeBadge(scope: gesture.scope)
            arrow
            actionChip
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var stackedRows: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                word("Hold")
                KeycapRow(display: trigger.symbol, size: 11).fixedSize()
                word("and draw")
                miniGlyph
                nameText
            }
            HStack(spacing: 7) {
                ScopeBadge(scope: gesture.scope).fixedSize()
                arrow
                actionChip
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.tertiary)
    }

    private func word(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondary)
    }

    private var separator: some View {
        Text("·")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.tertiary)
    }

    private var miniGlyph: some View {
        GlyphView(drawing: gesture.samples.first ?? [], hue: gesture.hue, lineWidth: 1.8, glow: 0.3)
            .frame(width: 24, height: 24)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.accentSoft(gesture.hue)))
    }

    private var actionChip: some View {
        HStack(spacing: 6) {
            Image(systemName: gesture.action.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent(gesture.hue))
            Text(gesture.action.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.tail)
            if let keys = keyDisplay(for: gesture.action) {
                KeycapRow(display: keys, size: 10)
                    .fixedSize()
                    .layoutPriority(1)
            }
        }
    }
}
