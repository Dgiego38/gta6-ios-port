import SwiftUI

// MARK: - Palette

enum Palette {
    static let bg        = Color(red: 0.043, green: 0.047, blue: 0.063)
    static let bgDeep    = Color(red: 0.020, green: 0.024, blue: 0.035)
    static let surface   = Color(red: 0.086, green: 0.094, blue: 0.118)
    static let surfaceHi = Color(red: 0.125, green: 0.137, blue: 0.169)
    static let stroke    = Color.white.opacity(0.08)
    static let neon      = Color(red: 1.000, green: 0.420, blue: 0.620) // rose néon
    static let cyan      = Color(red: 0.360, green: 0.850, blue: 0.980)
    static let gold      = Color(red: 1.000, green: 0.780, blue: 0.360)
    static let ok        = Color(red: 0.290, green: 0.850, blue: 0.560)
    static let warn      = Color(red: 1.000, green: 0.700, blue: 0.250)
    static let bad       = Color(red: 1.000, green: 0.380, blue: 0.380)
    static let text      = Color.white
    static let textDim   = Color.white.opacity(0.62)
    static let textFaint = Color.white.opacity(0.38)
}

// MARK: - Fond

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgDeep, Palette.bg],
                           startPoint: .top, endPoint: .bottom)

            Circle()
                .fill(Palette.neon.opacity(0.16))
                .frame(width: 520, height: 520)
                .blur(radius: 130)
                .offset(x: -160, y: -280)

            Circle()
                .fill(Palette.cyan.opacity(0.12))
                .frame(width: 460, height: 460)
                .blur(radius: 140)
                .offset(x: 180, y: 320)

            // Grille discrète façon sunstrip
            GeometryReader { geo in
                Path { p in
                    let step: CGFloat = 44
                    var x: CGFloat = 0
                    while x <= geo.size.width {
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: geo.size.height))
                        x += step
                    }
                    var y: CGFloat = 0
                    while y <= geo.size.height {
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: geo.size.width, y: y))
                        y += step
                    }
                }
                .stroke(Color.white.opacity(0.022), lineWidth: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Composants

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.surface.opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(0.6)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule().fill(color.opacity(0.14))
                .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 1))
        )
    }
}

struct MenuButton: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var accent: Color = Palette.neon
    var highlighted: Bool = false
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(highlighted ? 0.28 : 0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.textFaint)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(highlighted ? Palette.surfaceHi : Palette.surface.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(highlighted ? accent.opacity(0.65) : Palette.stroke,
                            lineWidth: highlighted ? 1.6 : 1)
            )
            .shadow(color: highlighted ? accent.opacity(0.25) : .clear, radius: 14)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Palette.neon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .tracking(0.4)
            }
            .foregroundStyle(Color.black.opacity(0.88))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.78)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
            )
            .shadow(color: tint.opacity(0.35), radius: 18, y: 6)
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Palette.cyan
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tint.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(tint.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .tracking(1.6)
            .foregroundStyle(Palette.textFaint)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textDim)
                }
            }
        }
        .tint(Palette.neon)
    }
}

// MARK: - Glyphes de manette

/// Représentation visuelle d'un bouton de manette, adaptée au constructeur.
struct GlyphBadge: View {
    let glyph: String
    var size: CGFloat = 34
    var tint: Color = Palette.text

    var body: some View {
        ZStack {
            Circle()
                .fill(Palette.surfaceHi)
                .overlay(Circle().stroke(Palette.stroke, lineWidth: 1))
            Text(glyph)
                .font(.system(size: size * 0.46, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .minimumScaleFactor(0.5)
        }
        .frame(width: size, height: size)
    }
}
