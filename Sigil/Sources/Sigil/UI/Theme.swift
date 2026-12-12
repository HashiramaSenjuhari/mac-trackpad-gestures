import SwiftUI
import AppKit
import SigilCore

// SwiftUI also exports a `Gesture` protocol; declaring the alias in this module
// makes `Gesture` unambiguously mean Sigil's model everywhere in the app target.
typealias Gesture = SigilCore.Gesture

// MARK: - Palette

enum Theme {
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.047)           // ~#0A0A0C
    static let sidebar = Color(red: 0.055, green: 0.055, blue: 0.065)
    static let panel = Color(red: 0.071, green: 0.071, blue: 0.082)        // ~#121215
    static let panelRaised = Color(red: 0.098, green: 0.098, blue: 0.113)
    static let hairline = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.55)
    static let tertiary = Color.white.opacity(0.32)
    static let defaultHue: Double = 0.58

    static let hues: [Double] = [0.0, 0.06, 0.12, 0.25, 0.38, 0.47, 0.54, 0.62, 0.72, 0.82, 0.92]

    static func wrap(_ h: Double) -> Double {
        let r = h.truncatingRemainder(dividingBy: 1)
        return r < 0 ? r + 1 : r
    }

    static func color(_ hue: Double, _ saturation: Double, _ brightness: Double) -> Color {
        Color(hue: wrap(hue), saturation: saturation, brightness: brightness)
    }

    // One accent for the whole app. Blue reads as calm, trustworthy and focused, and it is
    // macOS's own accent (switches, focus rings), so Sigil feels native rather than loud.
    // Light tint = text/icons/ink core (≈7:1 contrast on the black background);
    // deep tint = glow and gradient tail. The `hue` arguments are kept so callers compile,
    // but are intentionally ignored: no per-gesture rainbow.
    static let brand = Color(red: 0.039, green: 0.518, blue: 1.0)        // #0A84FF, macOS system blue (dark)
    static let brandLight = Color(red: 0.420, green: 0.710, blue: 1.0)   // #6BB5FF
    static let text = Color(red: 0.961, green: 0.961, blue: 0.969)       // #F5F5F7, Apple's label white

    static func accent(_ hue: Double) -> Color { brandLight }
    static func accentDeep(_ hue: Double) -> Color { brand }
    static func accentSoft(_ hue: Double) -> Color { brand.opacity(0.16) }

    static func gradient(_ hue: Double) -> LinearGradient {
        LinearGradient(colors: [accent(hue), accentDeep(hue)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight, design: .rounded)
    }

    static let spring: Animation = .spring(response: 0.38, dampingFraction: 0.78)
    static let softSpring: Animation = .spring(response: 0.5, dampingFraction: 0.85)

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
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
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
        if prominent { return AnyShapeStyle(tint) }
        return AnyShapeStyle(Color.white.opacity(hovering ? 0.14 : 0.08))
    }

    private var textColor: Color {
        if prominent { return Color.black.opacity(0.85) }
        if destructive { return Color(red: 1.0, green: 0.42, blue: 0.40) }
        return Color.white.opacity(0.92)
    }

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(fillStyle))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .brightness(hovering && prominent ? 0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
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
            if let symbol = symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.secondary)
            Spacer()
            if let trailing = trailing {
                Text(trailing)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

struct PulsingDot: View {
    var color: Color
    var pulsing: Bool = true
    @State private var phase = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.35))
                .frame(width: 16, height: 16)
                .scaleEffect(phase && pulsing ? 1.0 : 0.5)
                .opacity(phase && pulsing ? 0.0 : 0.9)
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .shadow(color: color.opacity(0.8), radius: 4)
        }
        .frame(width: 16, height: 16)
        .onAppear {
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                phase = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct DottedGrid: View {
    var spacing: CGFloat = 22
    var dot: CGFloat = 1.4
    var opacity: Double = 0.10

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
            ctx.fill(path, with: .color(Color.white.opacity(opacity)))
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
        if d < 2.0 { return ConsistencyInfo(label: "Consistent", fraction: frac, color: Color(red: 0.55, green: 0.85, blue: 0.40)) }
        if d < 3.0 { return ConsistencyInfo(label: "A bit varied", fraction: frac, color: Color(red: 1.0, green: 0.74, blue: 0.30)) }
        return ConsistencyInfo(label: "Varied", fraction: frac, color: Color(red: 1.0, green: 0.45, blue: 0.40))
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
                Capsule().fill(Color.white.opacity(0.08)).frame(width: 110, height: 6)
                if let info = info {
                    Capsule().fill(info.color).frame(width: 110 * CGFloat(info.fraction), height: 6)
                        .shadow(color: info.color.opacity(0.6), radius: 4)
                }
            }
            Text(info?.label ?? "Add at least 2 samples")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(info?.color ?? Theme.tertiary)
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
                        .foregroundStyle(Color(red: 1.0, green: 0.74, blue: 0.30))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility access needed")
                            .font(.system(size: 12, weight: .semibold))
                        Text("This action presses keys for you, which macOS only allows with Accessibility access.")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 8)
                    Button("Grant Access…") { Permissions.requestAccessibility() }
                        .buttonStyle(SigilButtonStyle(prominent: true, tint: Color(red: 1.0, green: 0.74, blue: 0.30)))
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 1.0, green: 0.74, blue: 0.30).opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(red: 1.0, green: 0.74, blue: 0.30).opacity(0.25), lineWidth: 1)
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
