import SwiftUI
import AppKit
import RagdollCore

enum RagdollTheme {
    private static func dynamic(light: (CGFloat, CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat, CGFloat)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        })
    }

    static let canvas = dynamic(light: (0.965, 0.969, 0.976, 1), dark: (0.082, 0.090, 0.102, 1))
    static let surface = dynamic(light: (1, 1, 1, 1), dark: (0.114, 0.125, 0.145, 1))
    static let recessed = dynamic(light: (0.933, 0.941, 0.957, 1), dark: (0.149, 0.165, 0.192, 1))
    static let hoverFill = dynamic(light: (0.949, 0.957, 0.973, 1), dark: (0.165, 0.184, 0.216, 1))
    static let border = dynamic(light: (0.08, 0.10, 0.14, 0.085), dark: (1, 1, 1, 0.09))
    static let borderStrong = dynamic(light: (0.08, 0.10, 0.14, 0.15), dark: (1, 1, 1, 0.16))
    static let topHighlight = dynamic(light: (1, 1, 1, 0.9), dark: (1, 1, 1, 0.06))
    static let shadow = dynamic(light: (0.06, 0.09, 0.15, 0.055), dark: (0, 0, 0, 0.28))

    static let accent = dynamic(light: (0.169, 0.431, 0.651, 1), dark: (0.431, 0.706, 0.910, 1))
    static let accentSoft = dynamic(light: (0.169, 0.431, 0.651, 0.11), dark: (0.431, 0.706, 0.910, 0.16))
    static let sealSlate = dynamic(light: (0.329, 0.318, 0.357, 1), dark: (0.698, 0.678, 0.741, 1))

    static let positive = dynamic(light: (0.122, 0.525, 0.325, 1), dark: (0.298, 0.765, 0.541, 1))
    static let warning = dynamic(light: (0.769, 0.463, 0.086, 1), dark: (0.941, 0.663, 0.267, 1))
    static let danger = dynamic(light: (0.769, 0.271, 0.271, 1), dark: (0.937, 0.420, 0.420, 1))

    static let tokenInput = dynamic(light: (0.169, 0.431, 0.651, 1), dark: (0.431, 0.706, 0.910, 1))
    static let tokenOutput = dynamic(light: (0.478, 0.337, 0.722, 1), dark: (0.655, 0.545, 0.980, 1))
    static let tokenCacheRead = dynamic(light: (0.122, 0.525, 0.325, 1), dark: (0.298, 0.765, 0.541, 1))
    static let tokenCacheWrite = dynamic(light: (0.769, 0.463, 0.086, 1), dark: (0.918, 0.702, 0.329, 1))

    static func sourceColor(_ source: String) -> Color {
        switch source {
        case "codex":
            return dynamic(light: (0.110, 0.522, 0.420, 1), dark: (0.294, 0.769, 0.643, 1))
        case "claude":
            return dynamic(light: (0.761, 0.384, 0.227, 1), dark: (0.890, 0.541, 0.388, 1))
        case "dsh":
            return dynamic(light: (0.263, 0.380, 0.800, 1), dark: (0.486, 0.592, 0.961, 1))
        case "antigravity":
            return accent
        default:
            return sealSlate
        }
    }
}

struct RagdollMark: View {
    var size: CGFloat = 28

    var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height) / 256
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

            let bgRect = CGRect(x: 0, y: 0, width: 256 * s, height: 256 * s)
            context.fill(Path(roundedRect: bgRect, cornerRadius: 56 * s), with: .color(Color(red: 243 / 255, green: 239 / 255, blue: 231 / 255)))

            var head = Path()
            head.move(to: p(58, 116))
            head.addLine(to: p(58, 58))
            head.addLine(to: p(106, 86))
            head.addQuadCurve(to: p(150, 86), control: p(128, 80.6))
            head.addLine(to: p(198, 58))
            head.addLine(to: p(198, 116))
            head.addCurve(to: p(212, 170), control1: p(211, 133), control2: p(216, 151))
            head.addCurve(to: p(128, 226), control1: p(205, 205), control2: p(170, 226))
            head.addCurve(to: p(44, 170), control1: p(86, 226), control2: p(51, 205))
            head.addCurve(to: p(58, 116), control1: p(40, 151), control2: p(45, 133))
            head.closeSubpath()
            let seal = Color(red: 84 / 255, green: 81 / 255, blue: 91 / 255)
            context.fill(head, with: .color(seal))

            var ears = Path()
            ears.move(to: p(70, 78)); ears.addLine(to: p(95, 93)); ears.addLine(to: p(70, 107)); ears.closeSubpath()
            ears.move(to: p(186, 78)); ears.addLine(to: p(161, 93)); ears.addLine(to: p(186, 107)); ears.closeSubpath()
            context.fill(ears, with: .color(Color(red: 197 / 255, green: 183 / 255, blue: 172 / 255)))

            var blaze = Path()
            blaze.move(to: p(128, 101))
            blaze.addCurve(to: p(91, 172), control1: p(123, 131), control2: p(110, 153))
            blaze.addCurve(to: p(128, 213), control1: p(95, 197), control2: p(109, 213))
            blaze.addCurve(to: p(165, 172), control1: p(147, 213), control2: p(161, 197))
            blaze.addCurve(to: p(128, 101), control1: p(146, 153), control2: p(133, 131))
            blaze.closeSubpath()
            context.fill(blaze, with: .color(Color(red: 243 / 255, green: 239 / 255, blue: 231 / 255)))

            let eyeColor = Color(red: 145 / 255, green: 201 / 255, blue: 232 / 255)
            context.fill(Path(ellipseIn: CGRect(x: 78 * s, y: 138 * s, width: 26 * s, height: 20 * s)), with: .color(eyeColor))
            context.fill(Path(ellipseIn: CGRect(x: 152 * s, y: 138 * s, width: 26 * s, height: 20 * s)), with: .color(eyeColor))

            var nose = Path()
            nose.move(to: p(119, 175)); nose.addLine(to: p(128, 183)); nose.addLine(to: p(137, 175)); nose.closeSubpath()
            context.fill(nose, with: .color(Color(red: 164 / 255, green: 125 / 255, blue: 122 / 255)))

            var mouth = Path()
            mouth.move(to: p(128, 183)); mouth.addLine(to: p(128, 190))
            mouth.move(to: p(128, 190)); mouth.addCurve(to: p(112, 193), control1: p(124, 196), control2: p(117, 197))
            mouth.move(to: p(128, 190)); mouth.addCurve(to: p(144, 193), control1: p(132, 196), control2: p(139, 197))
            context.stroke(mouth, with: .color(seal), style: StrokeStyle(lineWidth: max(1, 4 * s), lineCap: .round))
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * (56 / 256), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * (56 / 256), style: .continuous)
                .stroke(RagdollTheme.border, lineWidth: 0.75)
        )
        .accessibilityHidden(true)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 20
    var cornerRadius: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RagdollTheme.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(RagdollTheme.border, lineWidth: 0.75)
            )
            .shadow(color: RagdollTheme.shadow, radius: 6, y: 2)
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Card(padding: 18, cornerRadius: 12) {
                content
            }
        }
    }
}

struct SourceBadge: View {
    let source: String
    var compact = false

    private var tint: Color { RagdollTheme.sourceColor(source) }

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: compact ? 6 : 7, height: compact ? 6 : 7)
            Text(sourceName(source))
                .font(.system(size: compact ? 11 : 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 7 : 8)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(tint.opacity(0.10), in: Capsule())
    }
}

struct StatusTag: View {
    let text: String
    var tint: Color = RagdollTheme.accent
    var prominent = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(prominent ? tint : tint.opacity(0.12), in: Capsule())
            .lineLimit(1)
    }
}

struct BannerNotice: View {
    let text: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(tint.opacity(0.22), lineWidth: 0.75)
        )
    }
}

struct MeterBar: View {
    let ratio: Double
    var tint: Color = RagdollTheme.accent
    var height: CGFloat = 6

    private var clamped: Double { min(max(ratio.isFinite ? ratio : 0, 0), 1) }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(RagdollTheme.recessed)
                if clamped > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(height, geometry.size.width * clamped))
                }
            }
        }
        .frame(height: height)
    }
}

struct TokenBreakdown: Equatable, Sendable {
    let input: Int
    let output: Int
    let cacheRead: Int
    let cacheWrite: Int

    init(usage: [Usage]) {
        self.input = usage.reduce(0) { $0 + max($1.input, 0) }
        self.output = usage.reduce(0) { $0 + max($1.output, 0) }
        self.cacheRead = usage.reduce(0) { $0 + max($1.cacheRead, 0) }
        self.cacheWrite = usage.reduce(0) { $0 + max($1.cacheWrite, 0) }
    }

    init(input: Int, output: Int, cacheRead: Int, cacheWrite: Int) {
        self.input = max(input, 0)
        self.output = max(output, 0)
        self.cacheRead = max(cacheRead, 0)
        self.cacheWrite = max(cacheWrite, 0)
    }

    var total: Int { input + output + cacheRead + cacheWrite }

    func share(of value: Int) -> Double {
        guard total > 0, value > 0 else { return 0 }
        return Double(value) / Double(total)
    }

    var cacheReadShare: Double { share(of: cacheRead) }
}

struct TokenBreakdownBar: View {
    let breakdown: TokenBreakdown
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            let segments: [(Int, Color)] = [
                (breakdown.input, RagdollTheme.tokenInput),
                (breakdown.output, RagdollTheme.tokenOutput),
                (breakdown.cacheRead, RagdollTheme.tokenCacheRead),
                (breakdown.cacheWrite, RagdollTheme.tokenCacheWrite)
            ].filter { $0.0 > 0 }
            if breakdown.total == 0 || segments.isEmpty {
                Capsule().fill(RagdollTheme.recessed)
            } else {
                HStack(spacing: 2) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        let width = max(4, (geometry.size.width - CGFloat(max(segments.count - 1, 0)) * 2) * breakdown.share(of: segment.0))
                        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                            .fill(segment.1)
                            .frame(width: width)
                    }
                }
            }
        }
        .frame(height: height)
    }
}

struct InteractivePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.985

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 1.0), value: configuration.isPressed)
    }
}

struct HoverRowModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    var cornerRadius: CGFloat = 9

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(hovering ? RagdollTheme.hoverFill : .clear)
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverRow(cornerRadius: CGFloat = 9) -> some View {
        modifier(HoverRowModifier(cornerRadius: cornerRadius))
    }
}

func formatPercent(_ ratio: Double) -> String {
    let clamped = min(max(ratio.isFinite ? ratio : 0, 0), 1)
    return clamped.formatted(.percent.precision(.fractionLength(0...1)))
}
