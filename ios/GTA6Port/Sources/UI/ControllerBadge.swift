import SwiftUI

/// Carte affichant les manettes détectées et les glyphes du constructeur actif.
struct ControllerSummaryCard: View {
    @EnvironmentObject private var controllers: ControllerManager

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "gamecontroller.fill")
                        .foregroundStyle(Palette.cyan)
                    Text("MANETTE")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(Palette.textDim)
                    Spacer()
                    if controllers.primaryPad == nil {
                        StatusPill(text: "AUCUNE", color: Palette.textDim)
                    } else {
                        StatusPill(text: controllers.primaryPad?.family.title.uppercased() ?? "",
                                   color: Palette.ok)
                    }
                }

                if let pad = controllers.primaryPad {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pad.name)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                            Text(pad.vendorName)
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.textDim)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let battery = pad.batteryPercent {
                            HStack(spacing: 4) {
                                Image(systemName: batteryIcon(pad))
                                    .font(.system(size: 13, weight: .semibold))
                                Text("\(battery)%")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(battery < 20 ? Palette.warn : Palette.ok)
                        }
                    }

                    GlyphLegend(family: pad.family)

                    if controllers.pads.count > 1 {
                        Text("+ \(controllers.pads.count - 1) autre(s) manette(s) connectée(s)")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textDim)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Jouez au tactile ou connectez une manette")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                        Text("Bluetooth ou USB-C : DualSense, DualShock 4, Xbox, Switch Pro, manettes MFi. "
                             + "Les boutons affichés s'adaptent automatiquement au constructeur.")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SecondaryButton(title: controllers.discoveryActive
                                    ? "Recherche en cours…" : "Rechercher une manette",
                                    systemImage: "antenna.radiowaves.left.and.right",
                                    tint: Palette.cyan) {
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                pair(g.bottom, "Valider")
                pair(g.right, "Retour")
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
        HStack(spacing: 6) {
            GlyphBadge(glyph: glyph, size: compact ? 24 : 26)
            Text(label)
                .font(.system(size: compact ? 10 : 11, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
        }
    }
}
