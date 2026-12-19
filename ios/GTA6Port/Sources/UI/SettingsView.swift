import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var controllers: ControllerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        presetsSection
                        controlsSection
                        feedbackSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("OK") { dismiss() }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.neon)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Presets graphiques

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Presets graphiques iPhone")
            ForEach(settings.catalog.presets) { preset in
                presetRow(preset)
            }
            Text("Ces presets sont lus depuis iphone_graphics.json (généré avec le paquet de données). "
                 + "Ils pilotent résolution, textures, ombres, distance d'affichage et densité PNJ/trafic. "
                 + "Ajustables ensemble après chaque test sur ton iPhone.")
                .font(.system(size: 11))
                .foregroundStyle(Palette.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func presetRow(_ preset: GraphicsPreset) -> some View {
        let selected = settings.selectedPresetID == preset.id
        return Button {
            settings.selectedPresetID = preset.id
            Haptics.select()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(preset.name)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Palette.neon)
                    } else {
                        Image(systemName: "circle")
                            .foregroundStyle(Palette.textFaint)
                    }
                }
                Text(preset.summary)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                    GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 5) {
                    spec("Résolution", "\(Int(preset.resolutionScale * 100)) %")
                    spec("Cible", "\(preset.targetFPS) FPS")
                    spec("Textures", preset.textureQuality)
                    spec("Ombres", preset.shadowQuality)
                    spec("Affichage", "\(preset.drawDistanceMeters) m")
                    spec("MSAA", preset.msaa == 0 ? "off" : "\(preset.msaa)×")
                    spec("PNJ", "\(Int(preset.pedDensity * 100)) %")
                    spec("Trafic", "\(Int(preset.trafficDensity * 100)) %")
                }
                if !preset.recommendedDevice.isEmpty {
                    Text("Conseillé : \(preset.recommendedDevice)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Palette.gold.opacity(0.9))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? Palette.surfaceHi : Palette.surface.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Palette.neon.opacity(0.7) : Palette.stroke,
                            lineWidth: selected ? 1.6 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func spec(_ key: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10.5))
                .foregroundStyle(Palette.textFaint)
            Text(value)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.text.opacity(0.9))
        }
    }

    // MARK: Contrôles

    private var controlsSection: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: "Contrôles")
                ToggleRow(title: "Boutons tactiles à l'écran",
                          subtitle: "Sticks virtuels + boutons d'action (masquables)",
                          isOn: $settings.touchControlsVisible)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Opacité des contrôles tactiles")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text("\(Int(settings.touchOpacity * 100)) %")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                    Slider(value: $settings.touchOpacity, in: 0.25...1.0)
                        .tint(Palette.cyan)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Sensibilité des sticks")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(String(format: "%.2f×", settings.stickSensitivity))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                    Slider(value: $settings.stickSensitivity, in: 0.4...1.8)
                        .tint(Palette.cyan)
                }
                ToggleRow(title: "Inverser l'axe Y caméra",
                          subtitle: "Haut = regarder vers le bas",
                          isOn: $settings.invertCameraY)
                ToggleRow(title: "HUD de diagnostic",
                          subtitle: "FPS, triangles, preset, manette",
                          isOn: $settings.showHUD)
                if let pad = controllers.primaryPad {
                    Text("Manette active : \(pad.name) — glyphes \(pad.family.title)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.ok)
                }
            }
        }
    }

    private var feedbackSection: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: "Retour")
                ToggleRow(title: "Haptique",
                          subtitle: "Vibrations sur les boutons et la manette",
                          isOn: $settings.hapticsEnabled)
                if let manifest = store.manifest {
                    Text("Données : preset \(manifest.preset ?? "—") • \(manifest.files.count) archives • "
                         + GameDataStore.formattedBytes(manifest.extractedBytes ?? 0))
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.textDim)
                }
            }
        }
    }
}
