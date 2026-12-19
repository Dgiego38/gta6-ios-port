import SwiftUI

// MARK: - Palette

enum Palette {
    static let bg        = Color(red: 0.047, green: 0.051, blue: 0.074)
    static let bgDeep    = Color(red: 0.016, green: 0.020, blue: 0.035)
    static let surface   = Color(red: 0.082, green: 0.090, blue: 0.125)
    static let surfaceHi = Color(red: 0.120, green: 0.132, blue: 0.180)
    static let stroke    = Color.white.opacity(0.10)
    static let neon      = Color(red: 1.000, green: 0.360, blue: 0.580) // rose néon
    static let cyan      = Color(red: 0.320, green: 0.840, blue: 1.000)
    static let gold      = Color(red: 1.000, green: 0.760, blue: 0.340)
    static let ok        = Color(red: 0.300, green: 0.860, blue: 0.580)
    static let warn      = Color(red: 1.000, green: 0.700, blue: 0.250)
    static let bad       = Color(red: 1.000, green: 0.400, blue: 0.400)
    static let text      = Color.white
    static let textDim   = Color.white.opacity(0.64)
    static let textFaint = Color.white.opacity(0.38)
}

// MARK: - Fond

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgDeep, Palette.bg, Palette.bgDeep],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            RadialGradient(colors: [Palette.neon.opacity(0.20), .clear],
                           center: .init(x: 0.08, y: 0.05),
                           startRadius: 10, endRadius: 420)

            RadialGradient(colors: [Palette.cyan.opacity(0.16), .clear],
                           center: .init(x: 0.95, y: 0.95),
                           startRadius: 10, endRadius: 400)

            GeometryReader { geo in
                Path { p in
                    let step: CGFloat = 48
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
                .stroke(Color.white.opacity(0.018), lineWidth: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Surfaces

struct Card<Content: View>: View {
    var padding: CGFloat = 12
    var accent: Color = Palette.neon
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Palette.surfaceHi.opacity(0.72), Palette.surface.opacity(0.92)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Color.white.opacity(0.16), accent.opacity(0.18), Color.white.opacity(0.04)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(0.4)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule().fill(color.opacity(0.14))
                .overlay(Capsule().stroke(color.opacity(0.38), lineWidth: 1))
        )
    }
}

/// Bouton de menu principal (icône + titre + sous-titre + chevron), compact
/// pour tenir en paysage sans défilement.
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
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(colors: [accent.opacity(0.34), accent.opacity(0.14)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .frame(width: 40, height: 40)
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.66)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(highlighted ? accent : Palette.textFaint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(colors: highlighted
                                       ? [accent.opacity(0.20), Palette.surfaceHi]
                                       : [Palette.surfaceHi.opacity(0.80), Palette.surface.opacity(0.88)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(highlighted ? accent.opacity(0.75) : Palette.stroke,
                            lineWidth: highlighted ? 1.6 : 1)
            )
            .shadow(color: highlighted ? accent.opacity(0.22) : Color.black.opacity(0.2),
                    radius: highlighted ? 12 : 5, y: 3)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

/// Bouton engrenage (réglages), façon « gear icon » du portage GTA V iOS.
struct GearButton: View {
    var accent: Color = Palette.neon
    var size: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(accent)
                .frame(width: size, height: size)
                .background(Circle().fill(Palette.surfaceHi))
                .overlay(Circle().stroke(accent.opacity(0.45), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Réglages")
    }
}

/// En-tête commun des écrans : bouton Retour bien visible + titre + sous-titre.
/// Le contenu est borné à la hauteur utile : aucun défilement, rien ne peut
/// repousser l'en-tête hors de l'écran.
struct MenuScaffold<Content: View>: View {
    let title: String
    var subtitle: String = ""
    var accent: Color = Palette.neon
    var backTitle: String = "MENU PRINCIPAL"
    let onBack: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AppBackground()
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                let contentHeight = max(0, height - 62)
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Button(action: onBack) {
                            HStack(spacing: 5) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .black))
                                Text(backTitle)
                                    .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                    .tracking(0.5)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Palette.text)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(
                                    LinearGradient(colors: [accent.opacity(0.26), Palette.surfaceHi],
                                                   startPoint: .leading, endPoint: .trailing)
                                )
                            )
                            .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 1.2))
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .accessibilityLabel("Retour")

                        VStack(alignment: .leading, spacing: 1) {
                            Text(title.uppercased())
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .tracking(1.2)
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Palette.textDim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.66)
                            }
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 40)

                    content
                        .frame(width: max(0, width - 32),
                               height: contentHeight,
                               alignment: .topLeading)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .frame(width: width, height: height, alignment: .top)
            }
        }
        .preferredColorScheme(.dark)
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
                        .font(.system(size: 16, weight: .black))
                }
                Text(title)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .tracking(0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .foregroundStyle(Color.black.opacity(0.90))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.74)],
                                         startPoint: .topLeading,
                                         endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
            )
            .shadow(color: tint.opacity(0.32), radius: 14, y: 5)
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Palette.cyan
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: compact ? 11 : 14, weight: .bold))
                }
                Text(title)
                    .font(.system(size: compact ? 11.5 : 14, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 7 : 10)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                    .fill(tint.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 10 : 14, style: .continuous)
                            .stroke(tint.opacity(0.40), lineWidth: 1)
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
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(1.3)
            .foregroundStyle(Palette.textDim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var tint: Color = Palette.neon

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .tint(tint)
    }
}

/// Petite tuile clé/valeur (HUD, états, caractéristiques d'un preset).
struct InfoTile: View {
    let title: String
    let value: String
    var tint: Color = Palette.text

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(Palette.textFaint)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
            Text(value)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Palette.surfaceHi.opacity(0.85))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.white.opacity(0.06), lineWidth: 1)
                )
        )
    }
}

/// Ligne de barre latérale (catégories des réglages).
struct SidebarRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let accent: Color
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accent.opacity(selected ? 0.30 : 0.12))
                        .frame(width: 31, height: 31)
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(accent)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    Text(subtitle)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .black))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(colors: selected
                                       ? [accent.opacity(0.22), Palette.surfaceHi]
                                       : [Palette.surfaceHi.opacity(0.65), Palette.surface.opacity(0.75)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? accent.opacity(0.65) : Palette.stroke,
                            lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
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
