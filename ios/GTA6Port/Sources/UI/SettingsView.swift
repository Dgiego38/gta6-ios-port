import SwiftUI

/// Réglages pleine page en paysage, inspirés du panneau « gear » du portage
/// GTA V iOS : barre latérale de catégories + panneau détaillé, sans défilement.
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var controllers: ControllerManager

    enum Category: String, CaseIterable, Identifiable {
        case graphics, touch, controller, feedback

        var id: String { rawValue }

        var title: String {
            switch self {
            case .graphics:   return "Graphismes"
            case .touch:      return "Tactile"
            case .controller: return "Manette"
            case .feedback:   return "HUD & retours"
            }
        }

        var subtitle: String {
            switch self {
            case .graphics:   return "Presets par puce, thermie"
            case .touch:      return "Sticks, opacité, sensibilité"
            case .controller: return "Glyphes, batterie, recherche"
            case .feedback:   return "HUD, haptique, données"
            }
        }

        var icon: String {
            switch self {
            case .graphics:   return "slider.horizontal.3"
            case .touch:      return "hand.tap.fill"
            case .controller: return "gamecontroller.fill"
            case .feedback:   return "gauge.with.dots.needle.67percent"
            }
        }

        var accent: Color {
            switch self {
            case .graphics:   return Palette.gold
            case .touch:      return Palette.cyan
            case .controller: return Palette.ok
            case .feedback:   return Palette.neon
            }
        }
    }

    @State private var category: Category = .graphics

    private var chip: ChipInfo { DeviceCapabilities.shared.chip }

    var body: some View {
        MenuScaffold(title: "Réglages",
                     subtitle: "Presets par puce • tactile • manette • HUD — \(chip.chipLabel)",
                     accent: Palette.gold,
                     backTitle: app.isGameMounted ? "RETOUR À LA PAUSE" : "MENU PRINCIPAL",
                     onBack: {
                         Haptics.tap()
                         app.goBack()
                     }) {
            GeometryReader { geo in
                let sidebarWidth: CGFloat = geo.size.width < 660 ? 160 : 178
                HStack(alignment: .top, spacing: 10) {
                    sidebar
                        .frame(width: sidebarWidth)
                    Group {
                        switch category {
                        case .graphics:   graphicsPane
                        case .touch:      touchPane
                        case .controller: controllerPane
                        case .feedback:   feedbackPane
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }

    // MARK: - Barre latérale

    private var sidebar: some View {
        VStack(spacing: 5) {
            ForEach(Category.allCases) { item in
                SidebarRow(title: item.title,
                           subtitle: item.subtitle,
                           systemImage: item.icon,
                           accent: item.accent,
                           selected: category == item) {
                    category = item
                    Haptics.select()
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Image(systemName: "cpu")
                    .font(.system(size: 9, weight: .bold))
                Text("\(chip.chipName) • \(chip.gpuFamily) • \(String(format: "%.0f", chip.ramGB)) Go")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(Palette.textFaint)
        }
    }

    // MARK: - Graphismes

    private var graphicsPane: some View {
        GeometryReader { geo in
            let rightWidth = min(188, max(148, geo.size.width * 0.32))
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 7) {
                    presetSelector
                    presetDetail(settings.preset)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                deviceSummary
                    .frame(width: rightWidth)
            }
        }
    }

    private var presetSelector: some View {
        let columns = [GridItem(.flexible(), spacing: 5),
                       GridItem(.flexible(), spacing: 5),
                       GridItem(.flexible(), spacing: 5)]
        return LazyVGrid(columns: columns, spacing: 5) {
            presetChip(id: SettingsStore.autoID,
                       title: "Auto (puce)",
                       badge: "→ \(settings.automaticPreset.name)",
                       accent: Palette.neon,
                       selected: settings.isAutomaticPreset) {
                settings.selectedPresetID = SettingsStore.autoID
                Haptics.select()
            }
            ForEach(settings.catalog.presets) { preset in
                presetChip(id: preset.id,
                           title: preset.name,
                           badge: badge(for: preset),
                           accent: Palette.gold,
                           selected: !settings.isAutomaticPreset && settings.selectedPresetID == preset.id) {
                    settings.selectedPresetID = preset.id
                    Haptics.select()
                }
            }
        }
    }

    private func badge(for preset: GraphicsPreset) -> String {
        let fps = preset.proMotionFPS ?? preset.targetFPS
        let screen = chip.maxRefreshRate >= 120 && fps > preset.targetFPS
            ? "30/\(preset.targetFPS)/\(fps)"
            : "\(preset.targetFPS) FPS"
        return "\(Int(preset.resolutionScale * 100)) % • \(screen)"
    }

    private func presetChip(id: String, title: String, badge: String, accent: Color,
                            selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 9.5, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text(badge)
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .opacity(0.75)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.black.opacity(0.92) : Palette.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? accent : Palette.surface.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.55) : Palette.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .id(id)
    }

    private func presetDetail(_ preset: GraphicsPreset) -> some View {
        let recommended = settings.automaticPreset
        let recommendedForChip = settings.recommendedPresetID(forTier: chip.tier)
        let footer: String = preset.id == recommendedForChip
            ? "Conseillé pour \(chip.chipName) • \(preset.recommendedDevice)"
            : "Auto utiliserait « \(recommended.name) » • \(preset.recommendedDevice)"
        return Card(padding: 9) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(preset.name)
                        .font(.system(size: 14.5, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .layoutPriority(1)
                    StatusPill(text: settings.isAutomaticPreset ? "AUTO" : "MANUEL",
                               color: settings.isAutomaticPreset ? Palette.neon : Palette.textDim)
                        .fixedSize()
                    if preset.id == recommendedForChip {
                        StatusPill(text: "CONSEILLÉ", color: Palette.ok, icon: "checkmark.seal.fill")
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                }

                Text(preset.summary)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                let cols = [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4),
                            GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)]
                LazyVGrid(columns: cols, spacing: 4) {
                    InfoTile(title: "Résol.", value: "\(Int(preset.resolutionScale * 100)) %")
                    InfoTile(title: "Cible", value: "\(preset.targetFPS) FPS", tint: Palette.cyan)
                    InfoTile(title: "Textures", value: preset.textureQuality)
                    InfoTile(title: "Ombres", value: preset.shadowQuality)
                    InfoTile(title: "Portée", value: "\(preset.drawDistanceMeters) m")
                    InfoTile(title: "MSAA", value: preset.msaa == 0 ? "off" : "\(preset.msaa)×")
                    InfoTile(title: "PNJ", value: "\(Int(preset.pedDensity * 100)) %")
                    InfoTile(title: "Trafic", value: "\(Int(preset.trafficDensity * 100)) %")
                }
                Text(footer)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Palette.gold.opacity(0.95))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
    }

    private var deviceSummary: some View {
        let thermal = DeviceCapabilities.shared.thermal
        let thermalColor: Color
        switch thermal {
        case .nominal: thermalColor = Palette.ok
        case .fair: thermalColor = Palette.cyan
        case .serious: thermalColor = Palette.warn
        case .critical: thermalColor = Palette.bad
        }
        return Card(padding: 9) {
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(text: "Puce & mémoire")
                InfoTile(title: "Modèle", value: chip.modelName)
                HStack(spacing: 4) {
                    InfoTile(title: "Puce", value: chip.chipName, tint: Palette.gold)
                    InfoTile(title: "GPU Metal", value: chip.gpuFamily)
                }
                HStack(spacing: 4) {
                    InfoTile(title: "RAM", value: String(format: "%.0f Go", chip.ramGB))
                    InfoTile(title: "Écran", value: chip.proMotion ? "120 Hz" : "60 Hz", tint: Palette.cyan)
                }
                HStack(spacing: 4) {
                    InfoTile(title: "Thermie", value: thermal.rawValue, tint: thermalColor)
                    InfoTile(title: "Libre", value: Format.memoryMB(DeviceCapabilities.shared.availableMemoryMB))
                }
                HStack(spacing: 4) {
                    InfoTile(title: "Metal 3", value: chip.supportsMetal3 ? "oui" : "non")
                    InfoTile(title: "Budget", value: Format.memoryMB(chip.recommendedWorkingSetMB))
                }
                Text("Baisse auto : thermie sérieuse → 30 FPS, MSAA off, rendu ×0,8.")
                    .font(.system(size: 8.5))
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Tactile

    private var touchPane: some View {
        HStack(alignment: .top, spacing: 10) {
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "Boutons tactiles")
                    ToggleRow(title: "Boutons tactiles à l'écran",
                              subtitle: "Sticks virtuels + boutons d'action (masquables en jeu)",
                              isOn: $settings.touchControlsVisible,
                              tint: Palette.cyan)
                    sliderRow("Opacité des contrôles tactiles",
                              value: $settings.touchOpacity, range: 0.25...1.0,
                              format: "%.0f %%", scale: 100, tint: Palette.cyan)
                    Text("Si vous masquez les contrôles, un bouton « Afficher les boutons tactiles » reste accessible en bas de l'écran de jeu.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)

            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "Sticks & caméra")
                    sliderRow("Sensibilité des sticks",
                              value: $settings.stickSensitivity, range: 0.4...1.8,
                              format: "%.2f×", scale: 1, tint: Palette.gold)
                    ToggleRow(title: "Inverser l'axe Y caméra",
                              subtitle: "Haut = regarder vers le bas",
                              isOn: $settings.invertCameraY,
                              tint: Palette.neon)
                    ToggleRow(title: "HUD de diagnostic",
                              subtitle: "FPS, cible, thermie, preset, mémoire",
                              isOn: $settings.showHUD,
                              tint: Palette.cyan)
                    Text("Les deux sticks tactiles se pilotent au pouce ; sur manette, stick gauche = déplacement, stick droit = caméra.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>, format: String,
                           scale: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 4)
                Text(String(format: format, value.wrappedValue * scale))
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
            }
            Slider(value: value, in: range)
                .tint(tint)
        }
    }

    // MARK: - Manette

    private var controllerPane: some View {
        HStack(alignment: .top, spacing: 10) {
            ControllerSummaryCard()
                .frame(maxWidth: .infinity)
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: "Glyphes par constructeur")
                    Text("Les boutons à l'écran et les hints du HUD reprennent les glyphes de la manette détectée.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    GlyphLegend(family: controllers.primaryPad?.family ?? .playStation, compact: true)
                    Text("Sans manette : glyphes PlayStation par défaut. Bluetooth ou USB-C : DualSense, DualShock, Xbox, Switch Pro, MFi.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - HUD & retours

    private var feedbackPane: some View {
        HStack(alignment: .top, spacing: 10) {
            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: "Retours")
                    ToggleRow(title: "HUD de diagnostic en jeu",
                              subtitle: "FPS, cible, triangles, thermie, mémoire libre",
                              isOn: $settings.showHUD,
                              tint: Palette.cyan)
                    ToggleRow(title: "Haptique",
                              subtitle: "Vibrations sur les boutons et la manette",
                              isOn: $settings.hapticsEnabled,
                              tint: Palette.neon)
                    Text("Le HUD affiche aussi la cadence effective (cap 30 FPS et rendu réduit automatiquement si l'iPhone chauffe).")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)

            Card(padding: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionTitle(text: "Données & version")
                    InfoTile(title: "Version", value: "V\(Bundle.main.appVersion)")
                    HStack(spacing: 5) {
                        InfoTile(title: "Preset paquet", value: store.manifest?.preset ?? "—")
                        InfoTile(title: "Archives", value: "\(store.files.count)")
                    }
                    HStack(spacing: 5) {
                        InfoTile(title: "Taille extraite",
                                 value: (store.manifest?.extractedBytes).map { Format.bytes($0) } ?? "—")
                        InfoTile(title: "État", value: store.status.label, tint: Palette.cyan)
                    }
                    Text("Les réglages sont enregistrés sur l'iPhone et relus au prochain lancement.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
