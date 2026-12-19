import SwiftUI
import Combine

/// Écran de jeu. V1 : session « bootstrap Metal » — la scène est rendue par
/// `SceneRenderer` (Metal) et pilotée par les sticks/boutons tactiles et la
/// manette. Le monde GTA VI lui-même arrive par itérations (docs/ROADMAP.md).
struct GameView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var input: GameInput
    @EnvironmentObject private var controllers: ControllerManager

    @State private var stats = RenderStats()
    @State private var paused = false
    @State private var showSettings = false
    @State private var elapsed: Int = 0
    @State private var paletteIndex = 0

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var glyphs: PadGlyphs {
        (controllers.primaryPad?.family ?? .xbox).glyphs
    }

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
                    .frame(height: 150)
                Spacer()
                LinearGradient(colors: [.clear, Color.black.opacity(0.55)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 190)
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
            if !paused { elapsed += 1 }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(settings)
                .environmentObject(controllers)
        }
    }

    // MARK: HUD

    private var hud: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    togglePause()
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Color.black.opacity(0.42)))
                        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paused ? "Reprendre" : "Pause")

                VStack(alignment: .leading, spacing: 2) {
                    Text("SESSION LOCALE")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(Palette.neon)
                    Text(sessionSubtitle)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.38))
                )

                Spacer(minLength: 0)

                if let pad = controllers.primaryPad {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(pad.family.title.uppercased())
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(Palette.ok)
                        Text(pad.name)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.textDim)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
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

            Spacer()

            hintsRow
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var sessionSubtitle: String {
        let preset = store.manifest?.preset ?? settings.preset.id
        let files = store.files.count
        return "Bootstrap Metal • preset \(preset) • \(files) archives • \(timeString(elapsed))"
    }

    private var statsRow: some View {
        HStack(spacing: 8) {
            stat("FPS", String(format: "%.0f", stats.fps))
            stat("TRIS", "\(stats.triangles)")
            stat("CIBLE", "\(settings.preset.targetFPS) FPS")
            stat("PALETTE", paletteName)
            stat("PNJ/TRAFIC", "\(Int(settings.preset.pedDensity * 100))/\(Int(settings.preset.trafficDensity * 100)) %")
            Spacer(minLength: 0)
        }
    }

    private var paletteName: String {
        switch paletteIndex % 3 {
        case 0: return "VICE"
        case 1: return "NEON"
        default: return "AMBER"
        }
    }

    private func stat(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(key)
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .tracking(0.9)
                .foregroundStyle(Palette.textFaint)
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
                .monospacedDigit()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.black.opacity(0.38))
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
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.32))
        )
    }

    private func inGameHint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            GlyphBadge(glyph: glyph, size: 21)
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
                .padding(.vertical, 10)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().stroke(Palette.cyan.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 26)
        }
    }

    // MARK: Pause

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text("PAUSE")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(
                            LinearGradient(colors: [Palette.neon, Palette.gold],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                    Text("Bootstrap Metal • preset \(settings.preset.name)")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textDim)
                }
                .padding(.bottom, 6)

                PrimaryButton(title: "REPRENDRE", systemImage: "play.fill") {
                    togglePause()
                }

                SecondaryButton(title: settings.touchControlsVisible
                                ? "Masquer les boutons tactiles" : "Afficher les boutons tactiles",
                                systemImage: "hand.tap.fill", tint: Palette.cyan) {
                    settings.touchControlsVisible.toggle()
                    Haptics.tap()
                }

                SecondaryButton(title: "Réglages", systemImage: "slider.horizontal.3",
                                tint: Palette.gold) {
                    showSettings = true
                }

                SecondaryButton(title: "Quitter vers le launcher", systemImage: "xmark.circle",
                                tint: Palette.bad) {
                    app.quitToLauncher()
                }

                Text("Astuce : le bouton Menu de ta manette ouvre aussi la pause.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textFaint)
                    .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: 380)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Palette.surface.opacity(0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Palette.stroke, lineWidth: 1)
            )
            .padding(.horizontal, 24)
        }
    }

    // MARK: Actions

    private func togglePause() {
        paused.toggle()
        if paused { input.clearAll() }
        Haptics.select()
    }

    private func handleMenu(_ command: MenuCommand) {
        switch command {
        case .menu:
            if !showSettings { togglePause() }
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
