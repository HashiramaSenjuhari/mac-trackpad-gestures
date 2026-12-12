import SwiftUI
import AppKit
import SigilCore

// SwiftUI also exports a `Gesture` protocol; declaring the alias in this module
// makes `Gesture` unambiguously mean Sigil's model everywhere in the app target.
typealias Gesture = SigilCore.Gesture

// MARK: - Palette

enum Theme {
    // Apple-style restraint: system semantic colours only, so the app follows the
    // user's appearance (light/dark), contrast settings and accent colour like a
    // first-party Mac app. No custom near-blacks, no glows, no gradients.
    static let bg = Color(nsColor: .windowBackgroundColor)
    static let sidebar = Color.clear                                   // native sidebar material shows through
    static let panel = Color.primary.opacity(0.045)                    // grouped box fill
    static let panelRaised = Color.primary.opacity(0.075)
    static let hairline = Color(nsColor: .separatorColor)
    static let secondary = Color.secondary
    static let tertiary = Color(nsColor: .tertiaryLabelColor)
    static let defaultHue: Double = 0.58

    // Apple's own system palette (adapts to Light/Dark like Shortcuts and Reminders).
    // A gesture's stored `hue` picks its colour from here; text never uses it.
    static let palette: [(name: String, hue: Double, color: Color)] = [
        ("Red", 0.00, Color(nsColor: .systemRed)),
        ("Orange", 0.08, Color(nsColor: .systemOrange)),
        ("Yellow", 0.13, Color(nsColor: .systemYellow)),
        ("Green", 0.36, Color(nsColor: .systemGreen)),
        ("Mint", 0.45, Color(nsColor: .systemMint)),
        ("Teal", 0.50, Color(nsColor: .systemTeal)),
        ("Cyan", 0.54, Color(nsColor: .systemCyan)),
        ("Blue", 0.58, Color(nsColor: .systemBlue)),
        ("Indigo", 0.66, Color(nsColor: .systemIndigo)),
        ("Purple", 0.76, Color(nsColor: .systemPurple)),
        ("Pink", 0.92, Color(nsColor: .systemPink)),
    ]
    static var hues: [Double] { palette.map { $0.hue } }

    private static func nearest(_ hue: Double) -> (name: String, hue: Double, color: Color) {
        let h = wrap(hue)
        var best = palette[7]
        var bestD = 2.0
        for p in palette {
            let d = abs(p.hue - h)
            let circ = min(d, 1 - d)
            if circ < bestD { bestD = circ; best = p }
        }
        return best
    }

    /// The gesture's colour (ink, glyph tile, result checkmark). Never used for text.
    static func tint(_ hue: Double) -> Color { nearest(hue).color }
    static func tintName(_ hue: Double) -> String { nearest(hue).name }
    static func snap(_ hue: Double) -> Double { nearest(hue).hue }

    /// System Settings-style colour per action category (used for icon tiles).
    static func categoryColor(_ c: ActionCategory?) -> Color {
        guard let c = c else { return Color(nsColor: .systemGray) }
        switch c {
        case .apps: return Color(nsColor: .systemBlue)
        case .windows: return Color(nsColor: .systemIndigo)
        case .tabs: return Color(nsColor: .systemTeal)
        case .desktop: return Color(nsColor: .systemPurple)
        case .system: return Color(nsColor: .systemGray)
        case .web: return Color(nsColor: .systemGreen)
        case .automation: return Color(nsColor: .systemOrange)
        }
    }
    static func actionColor(_ a: GestureAction) -> Color { categoryColor(a.category) }

    static func wrap(_ h: Double) -> Double {
        let r = h.truncatingRemainder(dividingBy: 1)
        return r < 0 ? r + 1 : r
    }

    static func color(_ hue: Double, _ saturation: Double, _ brightness: Double) -> Color {
        Color(hue: wrap(hue), saturation: saturation, brightness: brightness)
    }

    // One accent: the user's own macOS accent colour (blue by default) — calm,
    // trustworthy, and exactly what every first-party app uses. `hue` arguments
    // are kept so callers compile but are ignored: no per-gesture rainbow.
    static let brand = Color.accentColor
    static let brandLight = Color.accentColor
    static let text = Color.primary

    static func accent(_ hue: Double) -> Color { Color.accentColor }
    static func accentDeep(_ hue: Double) -> Color { Color.accentColor }
    static func accentSoft(_ hue: Double) -> Color { Color.accentColor.opacity(0.12) }

    static func gradient(_ hue: Double) -> LinearGradient {
        LinearGradient(colors: [accent(hue), accentDeep(hue)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// SF Pro (the system face). Kept under the old name so callers compile;
    /// SF Rounded is no longer used — it read as playful/"generated".
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight == .bold ? .semibold : weight)
    }

    // Quiet, critically-damped motion — things settle, they don't bounce.
    static let spring: Animation = .smooth(duration: 0.25)
    static let softSpring: Animation = .smooth(duration: 0.35)

    /// Resolves the user's trigger key from the raw @AppStorage string.
    static func trigger(_ raw: String) -> TriggerKey {
        TriggerKey(rawValue: raw) ?? .option
    }
}

// MARK: - Card & button styles

struct CardBackground: ViewModifier {
    var radius: CGFloat
    var fill: Color

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: min(radius, 10), style: .continuous).fill(fill)
            )
    }
}

extension View {
    func sigilCard(radius: CGFloat = 16, fill: Color = Theme.panel) -> some View {
        modifier(CardBackground(radius: radius, fill: fill))
    }
}

struct SigilButtonStyle: ButtonStyle {
    var prominent: Bool = false
    var tint: Color = Theme.accent(Theme.defaultHue)
    var destructive: Bool = false

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        SigilButtonBody(configuration: configuration, prominent: prominent, tint: tint, destructive: destructive)
    }
}

private struct SigilButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    let tint: Color
    let destructive: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    private var fillStyle: AnyShapeStyle {
        if prominent { return AnyShapeStyle(Color.accentColor) }
        return AnyShapeStyle(Color.primary.opacity(hovering ? 0.11 : 0.07))
    }

    private var textColor: Color {
        if prominent { return Color.white }
        if destructive { return Color.red }
        return Color.primary
    }

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: prominent ? .medium : .regular))
            .foregroundStyle(textColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fillStyle))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Small shared views

struct SectionHeader: View {
    let title: String
    var symbol: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.primary)
            Spacer()
            if let trailing = trailing {
                Text(trailing)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
            }
        }
    }
}

struct PulsingDot: View {
    var color: Color
    var pulsing: Bool = true
    @State private var phase = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}

struct DottedGrid: View {
    var spacing: CGFloat = 22
    var dot: CGFloat = 1.4
    var opacity: Double = 0.0   // grid removed (decoration); kept for API compatibility

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    path.addEllipse(in: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot))
                    x += spacing
                }
                y += spacing
            }
            if opacity > 0 { ctx.fill(path, with: .color(Color.primary.opacity(opacity))) }
        }
        .allowsHitTesting(false)
    }
}

struct HueSwatches: View {
    @Binding var hue: Double

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Theme.palette, id: \.hue) { p in
                Swatch(hue: p.hue, name: p.name, selected: Theme.snap(hue) == p.hue) {
                    withAnimation(Theme.spring) { hue = p.hue }
                }
            }
        }
    }
}

private struct Swatch: View {
    let hue: Double
    let name: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.tint(hue).gradient).frame(width: 20, height: 20)
                if selected {
                    Circle().strokeBorder(Color.primary.opacity(0.85), lineWidth: 2).frame(width: 28, height: 28)
                } else if hovering {
                    Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1).frame(width: 28, height: 28)
                }
            }
            .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Consistency

struct ConsistencyInfo {
    let label: String
    let fraction: Double
    let color: Color

    static func make(_ samples: [Drawing]) -> ConsistencyInfo? {
        guard let d = Recognizer.consistency(samples) else { return nil }
        let frac = max(0.06, 1.0 - min(d, 4.0) / 4.0)
        if d < 1.2 { return ConsistencyInfo(label: "Very consistent", fraction: frac, color: Theme.brandLight) }
        if d < 2.0 { return ConsistencyInfo(label: "Consistent", fraction: frac, color: Theme.brandLight) }
        if d < 3.0 { return ConsistencyInfo(label: "A bit varied", fraction: frac, color: Color.orange) }
        return ConsistencyInfo(label: "Varied", fraction: frac, color: Color.red)
    }
}

struct ConsistencyMeter: View {
    let samples: [Drawing]

    var body: some View {
        let info = ConsistencyInfo.make(samples)
        HStack(spacing: 10) {
            Text("Consistency")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondary)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08)).frame(width: 110, height: 4)
                if let info = info {
                    Capsule().fill(info.color).frame(width: 110 * CGFloat(info.fraction), height: 4)
                }
            }
            Text(info?.label ?? "Add at least 2 samples")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
        }
        .animation(Theme.spring, value: info?.label)
    }
}

// MARK: - Accessibility banner

struct AccessibilityBanner: View {
    @State private var trusted: Bool = Permissions.accessibility
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if !trusted {
                HStack(spacing: 10) {
                    Image(systemName: "hand.raised.fill")
                        .foregroundStyle(Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility access needed")
                            .font(.system(size: 12, weight: .semibold))
                        Text("This action presses keys for you, which macOS only allows with Accessibility access.")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 8)
                    AccessibilityActions()
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel)
                )
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .onReceive(timer) { _ in
            let now = Permissions.accessibility
            if now != trusted { withAnimation(Theme.spring) { trusted = now } }
        }
    }
}


// MARK: - Icon tile

/// System Settings–style icon: white SF Symbol on a coloured rounded square
/// (with the system's own subtle `Color.gradient`). This is where Sigil's colour lives.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(color.gradient)
            )
            .accessibilityHidden(true)
    }
}


// MARK: - Accessibility fix

/// "Grant Access…" plus a fix for the common post-update case where System Settings
/// shows Sigil as on but macOS no longer trusts this build.
struct AccessibilityActions: View {
    @State private var repairing = false
    @State private var note: String? = nil

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                Button("Already on? Fix it") {
                    repairing = true
                    Permissions.repairAccessibility { ok in
                        repairing = false
                        note = ok
                            ? "Reset. Switch Sigil on in the list that just opened."
                            : "Couldn't reset automatically. In the list, select Sigil, click −, then click Grant Access."
                    }
                }
                .buttonStyle(SigilButtonStyle())
                .disabled(repairing)
                .help("If Sigil already shows as on in System Settings after an update, that switch belongs to the older version. This removes it and asks again.")
                Button("Grant Access…") { Permissions.requestAccessibility() }
                    .buttonStyle(SigilButtonStyle(prominent: true))
            }
            if let note = note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
