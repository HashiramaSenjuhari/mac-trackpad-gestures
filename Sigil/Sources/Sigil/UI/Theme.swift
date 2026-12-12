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

    static let hues: [Double] = [0.0, 0.06, 0.12, 0.25, 0.38, 0.47, 0.54, 0.62, 0.72, 0.82, 0.92]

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
            ForEach(Theme.hues, id: \.self) { h in
                Swatch(hue: h, selected: abs(Theme.wrap(hue) - h) < 0.005) {
                    withAnimation(Theme.spring) { hue = h }
                }
            }
        }
    }
}

private struct Swatch: View {
    let hue: Double
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.gradient(hue)).frame(width: 22, height: 22)
                if selected {
                    Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 30, height: 30)
                }
            }
            .frame(width: 32, height: 32)
            .scaleEffect(hovering ? 1.12 : 1)
            .shadow(color: Theme.accent(hue).opacity(selected ? 0.6 : 0), radius: 6)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityLabel("Color")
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
                    Button("Grant Access…") { Permissions.requestAccessibility() }
                        .buttonStyle(SigilButtonStyle(prominent: true))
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
