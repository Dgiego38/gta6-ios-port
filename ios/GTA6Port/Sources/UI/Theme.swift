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
    var padding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.surface.opacity(0.92))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 9.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .tracking(0.4)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule().fill(color.opacity(0.14))
                .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 1))
        )
    }
}

/// Bouton de menu compact (icône + titre + sous-titre), pensé pour tenir en
/// paysage sans défilement.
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
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(accent.opacity(highlighted ? 0.28 : 0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subtitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.textFaint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(highlighted ? Palette.surfaceHi : Palette.surface.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(highlighted ? accent.opacity(0.65) : Palette.stroke,
                            lineWidth: highlighted ? 1.6 : 1)
            )
            .shadow(color: highlighted ? accent.opacity(0.25) : .clear, radius: 12)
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

/// En-tête commun des écrans pleine page : titre + sous-titre + bouton Fermer.
struct MenuScaffold<Content: View>: View {
    let title: String
    var subtitle: String = ""
    var accent: Color = Palette.neon
    let onClose: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AppBackground()
            GeometryReader { geo in
                let width = geo.size.width
                let height = geo.size.height
                // Hauteur du contenu fixée par le parent : un écran trop haut
                // ne peut plus repousser l'en-tête hors de l'écran.
                let contentHeight = max(0, height - 56)
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(accent.opacity(0.16))
                                .frame(width: 32, height: 32)
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title.uppercased())
                                .font(.system(size: 14.5, weight: .black, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Palette.textDim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 6)
                        Button(action: onClose) {
                            HStack(spacing: 5) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .black))
                                Text("FERMER")
                                    .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                                    .tracking(0.5)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Palette.neon)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Palette.neon.opacity(0.12)))
                            .overlay(Capsule().stroke(Palette.neon.opacity(0.38), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                    }
                    .frame(height: 34)

                    content
                        .frame(width: max(0, width - 36),
                               height: contentHeight,
                               alignment: .topLeading)
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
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
                        .font(.system(size: 17, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .tracking(0.4)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.black.opacity(0.88))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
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
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: compact ? 12 : 14, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: compact ? 12 : 14, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 8 : 11)
            .padding(.horizontal, 6)
            .background(
                RoundedRectangle(cornerRadius: compact ? 11 : 14, style: .continuous)
                    .fill(tint.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 11 : 14, style: .continuous)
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
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(1.4)
            .foregroundStyle(Palette.textFaint)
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
                .fill(Palette.surfaceHi)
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
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(accent.opacity(selected ? 0.26 : 0.12))
                        .frame(width: 30, height: 30)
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
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(selected ? Palette.surfaceHi : Palette.surface.opacity(0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(selected ? accent.opacity(0.6) : Palette.stroke,
                            lineWidth: selected ? 1.4 : 1)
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
