import SwiftUI
import Combine

/// Écran de jeu (paysage). Session « bootstrap Metal » : la scène est rendue
/// par `SceneRenderer` (Metal) avec un réglage adapté à la puce, à la thermie
/// et au preset ; pilotée par les sticks/boutons tactiles et la manette.
struct GameView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var input: GameInput
    @EnvironmentObject private var controllers: ControllerManager

    @State private var stats = RenderStats()
    @State private var paused = false
    @State private var elapsed: Int = 0
    @State private var paletteIndex = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var chip: ChipInfo { DeviceCapabilities.shared.chip }

    /// Vrai seulement quand l'écran de jeu est au premier plan (pas sous les
    /// réglages ouverts depuis la pause).
    private var isActive: Bool { app.route == .game }

    var body: some View {
        ZStack {
            // --- Rendu Metal ---------------------------------------------------
            MetalSceneView(
                onStats: { stats = $0 },
                onPaletteChange: { paletteIndex = (paletteIndex + 1) % 3 }
            )
            .ignoresSafeArea()

            // --- Lisibilité du HUD ---------------------------------------------
            VStack(spacing: 0) {
                LinearGradient(colors: [Color.black.opacity(0.72), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 150)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // --- HUD -----------------------------------------------------------
            hud

            // --- Contrôles tactiles --------------------------------------------
            if !paused {
                if settings.touchControlsVisible {
                    TouchControlsView()
                        .opacity(settings.touchOpacity)
                        .transition(.opacity)
                } else {
                    showControlsPill
                }
            }

            // --- Pause ---------------------------------------------------------
            if paused {
                pauseOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
        .background(Color.black)
        .animation(.easeInOut(duration: 0.18), value: paused)
        .animation(.easeInOut(duration: 0.18), value: settings.touchControlsVisible)
        .onAppear {
            controllers.onMenuCommand = handleMenu
            input.clearAll()
        }
        .onDisappear {
            controllers.onMenuCommand = nil
            input.clearAll()
        }
        .onReceive(timer) { _ in
            if isActive && !paused { elapsed += 1 }
        }
    }

    // MARK: HUD

    private var hud: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    togglePause()
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.42)))
                        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paused ? "Reprendre" : "Pause")

                VStack(alignment: .leading, spacing: 1) {
                    Text("SESSION LOCALE")
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(Palette.neon)
                    Text(sessionSubtitle)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.black.opacity(0.38))
                )

                Spacer(minLength: 0)

                GearButton(accent: Palette.gold, size: 36) {
                    openSettingsFromPause()
                }

                if let pad = controllers.primaryPad {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(pad.family.title.uppercased())
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(Palette.ok)
                        Text(pad.name)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Palette.textDim)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.black.opacity(0.38))
                    )
                } else {
                    StatusPill(text: "TACTILE", color: Palette.textDim)
                        .padding(4)
                        .background(Capsule().fill(Color.black.opacity(0.38)))
                }
            }

            if settings.showHUD {
                statsRow
            }

            Spacer(minLength: 0)

            if !paused { hintsRow }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var sessionSubtitle: String {
        let preset = store.manifest?.preset ?? settings.preset.id
        let files = store.files.count
        return "Bootstrap Metal • \(chip.chipName) • preset \(preset) • \(files) archives • \(timeString(elapsed))"
    }

    private var statsRow: some View {
        HStack(spacing: 6) {
            stat("FPS", String(format: "%.0f", stats.fps), tint: Palette.ok)
            stat("CIBLE", "\(stats.targetFPS) FPS")
            stat("TRI", "\(stats.triangles)")
            stat("PRESET", "\(settings.preset.name.uppercased())\(settings.isAutomaticPreset ? " · AUTO" : "")")
            stat("RENDU", "\(Int((stats.resolutionScale * 100).rounded())) % • MSAA \(stats.sampleCount)×")
            stat("THERMIE", stats.memoryRelief ? "\(stats.thermal) • mémoire" : stats.thermal, tint: thermalColor)
            stat("MÉMOIRE", Format.memoryMB(DeviceCapabilities.shared.availableMemoryMB))
            stat("PALETTE", paletteName)
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var thermalColor: Color {
        switch stats.thermal {
        case ThermalLevel.critical.rawValue: return Palette.bad
        case ThermalLevel.serious.rawValue: return Palette.warn
        case ThermalLevel.fair.rawValue: return Palette.cyan
        default: return Palette.ok
        }
    }

    private var paletteName: String {
        switch paletteIndex % 3 {
        case 0: return "VICE"
        case 1: return "NEON"
        default: return "AMBER"
        }
    }

    private func stat(_ key: String, _ value: String, tint: Color = Palette.text) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(key)
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Palette.textFaint)
            Text(value)
                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.40))
        )
    }

    private var hintsRow: some View {
        HStack(spacing: 10) {
            if let pad = controllers.primaryPad {
                let g = pad.family.glyphs
                inGameHint(g.confirm, "Accélérer")
                inGameHint(g.cancel, "Freiner")
                inGameHint(g.left, "Palette")
                inGameHint(g.dpad, "Diriger")
                inGameHint(g.menu, "Pause")
            } else {
                Text("Stick gauche : diriger • Stick droit : caméra • A accélère • B freine • X palette")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.32))
        )
    }

    private func inGameHint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            GlyphBadge(glyph: glyph, size: 20)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
    }

    private var showControlsPill: some View {
        VStack {
            Spacer()
            Button {
                settings.touchControlsVisible = true
                Haptics.tap()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "hand.tap.fill")
                    Text("Afficher les boutons tactiles")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundStyle(Palette.cyan)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().stroke(Palette.cyan.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 22)
        }
    }

    // MARK: Pause (carte deux colonnes, tient en paysage sans défilement)

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.66).ignoresSafeArea()
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PAUSE")
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(
                            LinearGradient(colors: [Palette.neon, Palette.gold],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                    Text("Bootstrap Metal • preset \(settings.preset.name)\(settings.isAutomaticPreset ? " (auto)" : "")")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(chip.chipName) • GPU \(chip.gpuFamily) • cible \(stats.targetFPS) FPS • rendu \(Int((stats.resolutionScale * 100).rounded())) % • MSAA \(stats.sampleCount)×")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text("Le bouton Menu de la manette ouvre aussi la pause.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(2)
                    Text("Échap / B : reprendre.")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textFaint)
                }
                .frame(width: 230, alignment: .leading)

                VStack(spacing: 8) {
                    PrimaryButton(title: "REPRENDRE", systemImage: "play.fill") {
                        togglePause()
                    }
                    HStack(spacing: 7) {
                        SecondaryButton(title: settings.touchControlsVisible
                                        ? "Masquer le tactile" : "Afficher le tactile",
                                        systemImage: "hand.tap.fill", tint: Palette.cyan,
                                        compact: true) {
                            settings.touchControlsVisible.toggle()
                            Haptics.tap()
                        }
                        SecondaryButton(title: "Réglages", systemImage: "slider.horizontal.3",
                                        tint: Palette.gold, compact: true) {
                            openSettingsFromPause()
                        }
                    }
                    SecondaryButton(title: "Quitter vers le menu principal", systemImage: "house.fill",
                                    tint: Palette.bad, compact: true) {
                        Haptics.select()
                        app.quitToLauncher()
                    }
                }
                .frame(width: 256)
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Palette.surface.opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
            .padding(.horizontal, 22)
        }
    }

    // MARK: Actions

    /// Met la session en pause puis empile l'écran Réglages par-dessus le jeu
    /// (le bouton Retour ramène à la pause sans quitter l'app).
    private func openSettingsFromPause() {
        if !paused {
            paused = true
            input.clearAll()
            Haptics.select()
        }
        app.openSettings()
    }

    private func togglePause() {
        paused.toggle()
        if paused { input.clearAll() }
        Haptics.select()
    }

    private func handleMenu(_ command: MenuCommand) {
        guard isActive else { return }
        switch command {
        case .menu:
            togglePause()
        case .cancel:
            if paused { togglePause() }
        default:
            break
        }
    }

    private func timeString(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}
