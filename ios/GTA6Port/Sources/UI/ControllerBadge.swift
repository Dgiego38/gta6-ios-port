import SwiftUI

/// Carte affichant les manettes détectées et les glyphes du constructeur actif.
/// `compact` : version d'une ligne pour le lanceur paysage.
struct ControllerSummaryCard: View {
    @EnvironmentObject private var controllers: ControllerManager

    var compact: Bool = false

    var body: some View {
        if compact {
            compactCard
        } else {
            fullCard
        }
    }

    // MARK: Version compacte (lanceur)

    private var compactCard: some View {
        Card(padding: 9) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Palette.cyan.opacity(0.14))
                        .frame(width: 32, height: 32)
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.cyan)
                }

                if let pad = controllers.primaryPad {
                    let g = pad.family.glyphs
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pad.name)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        Text("\(pad.family.title)\(controllers.pads.count > 1 ? " • +\(controllers.pads.count - 1)" : "")")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textDim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        GlyphBadge(glyph: g.bottom, size: 21)
                        GlyphBadge(glyph: g.right, size: 21)
                        GlyphBadge(glyph: g.left, size: 21)
                        GlyphBadge(glyph: g.top, size: 21)
                    }
                    if let battery = pad.batteryPercent {
                        Text("\(battery)%")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(battery < 20 ? Palette.warn : Palette.ok)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("MANETTE")
                            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(Palette.textDim)
                        Text("Tactile prêt • connectez une manette Bluetooth/USB-C")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textFaint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 4)
                    Button {
                        if !controllers.discoveryActive { controllers.startDiscovery() }
                    } label: {
                        Image(systemName: controllers.discoveryActive ? "antenna.radiowaves.left.and.right" : "plus.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Palette.cyan)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Palette.cyan.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Rechercher une manette")
                }
            }
        }
    }

    // MARK: Version détaillée (réglages / à propos)

    private var fullCard: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.cyan)
                    Text("MANETTE")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(Palette.textDim)
                    Spacer(minLength: 0)
                    if controllers.primaryPad == nil {
                        StatusPill(text: "AUCUNE", color: Palette.textDim)
                    } else {
                        StatusPill(text: controllers.primaryPad?.family.title.uppercased() ?? "",
                                   color: Palette.ok)
                    }
                }

                if let pad = controllers.primaryPad {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pad.name)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Text(pad.vendorName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Palette.textDim)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let battery = pad.batteryPercent {
                            HStack(spacing: 4) {
                                Image(systemName: batteryIcon(pad))
                                    .font(.system(size: 12, weight: .semibold))
                                Text("\(battery)%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(battery < 20 ? Palette.warn : Palette.ok)
                        }
                    }

                    GlyphLegend(family: pad.family, compact: true)

                    if controllers.pads.count > 1 {
                        Text("+ \(controllers.pads.count - 1) autre(s) manette(s) connectée(s)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.textDim)
                    }
                } else {
                    Text("Jouez au tactile ou connectez une manette (DualSense, DualShock, Xbox, Switch Pro, MFi). "
                         + "Les boutons affichés s'adaptent au constructeur.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    SecondaryButton(title: controllers.discoveryActive
                                    ? "Recherche en cours…" : "Rechercher une manette",
                                    systemImage: "antenna.radiowaves.left.and.right",
                                    tint: Palette.cyan, compact: true) {
                        if !controllers.discoveryActive {
                            controllers.startDiscovery()
                        }
                    }
                }
            }
        }
    }

    private func batteryIcon(_ pad: PadInfo) -> String {
        if pad.charging { return "battery.100.bolt" }
        let level = pad.batteryPercent ?? 100
        if level >= 75 { return "battery.100" }
        if level >= 50 { return "battery.75" }
        if level >= 25 { return "battery.50" }
        return "battery.25"
    }
}

/// Légende des boutons, propre au constructeur (Croix/Rond/Carré/Triangle pour
/// PlayStation, A/B/X/Y pour Xbox, etc.).
struct GlyphLegend: View {
    let family: PadFamily
    var compact: Bool = false

    var body: some View {
        let g = family.glyphs
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            HStack(spacing: 10) {
                pair(g.bottom, "Valider")
                pair(g.right, "Retour")
                if compact {
                    pair(g.left, "Action G")
                    pair(g.top, "Action H")
                }
                Spacer(minLength: 0)
            }
            if !compact {
                HStack(spacing: 10) {
                    pair(g.left, "Action G")
                    pair(g.top, "Action H")
                    Spacer(minLength: 0)
                }
                HStack(spacing: 10) {
                    pair(g.l1, "Gauche")
                    pair(g.r1, "Droite")
                    pair(g.l2, "Frein")
                    pair(g.r2, "Accél.")
                }
            }
        }
    }

    private func pair(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            GlyphBadge(glyph: glyph, size: compact ? 20 : 24)
            Text(label)
                .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
        }
    }
}
