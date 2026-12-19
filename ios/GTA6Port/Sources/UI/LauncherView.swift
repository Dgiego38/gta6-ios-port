import SwiftUI

/// Lanceur paysage : héros + « Jouer » à gauche, menu et manette à droite.
/// Aucun défilement : chaque écran tient dans la hauteur utile d'un iPhone
/// tenu horizontalement (≈ 300 pt utiles sous la barre de titre).
struct LauncherView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var controllers: ControllerManager

    @State private var selection: Int = 0
    @State private var appear = false

    private let items = LauncherItem.allCases
    private var chip: ChipInfo { DeviceCapabilities.shared.chip }

    var body: some View {
        ZStack {
            AppBackground()
            HStack(alignment: .center, spacing: 18) {
                heroPane
                menuPane
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
        }
        .fullScreenCover(isPresented: $app.showFilesSheet) {
            GameFilesView(showMissingBanner: app.filesSheetShowsMissingBanner)
                .environmentObject(app)
                .environmentObject(store)
                .environmentObject(settings)
        }
        .fullScreenCover(isPresented: $app.showSettingsSheet) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(settings)
                .environmentObject(controllers)
        }
        .fullScreenCover(isPresented: $app.showAboutSheet) {
            AboutView()
                .environmentObject(store)
                .environmentObject(controllers)
                .environmentObject(settings)
        }
        .onAppear {
            controllers.onMenuCommand = handleMenu
            selection = 0
            appear = true
        }
        .onDisappear {
            controllers.onMenuCommand = nil
        }
    }

    // MARK: - Colonne gauche (héros + Jouer)

    private var heroPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                StatusPill(text: "iOS PORT", color: Palette.neon)
                StatusPill(text: "V\(Bundle.main.appVersion)", color: Palette.textDim)
                Spacer(minLength: 0)
                if store.status == .ready {
                    StatusPill(text: "JEU PRÊT", color: Palette.ok, icon: "checkmark.circle.fill")
                }
            }

            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("GTA")
                    .font(.system(size: 58, weight: .black, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("VI")
                    .font(.system(size: 58, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(colors: [Palette.neon, Palette.gold],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .shadow(color: Palette.neon.opacity(0.5), radius: 16)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)

            Text("Runtime Metal • \(chip.chipName) • GPU \(chip.gpuFamily)\(chip.proMotion ? " • 120 Hz" : " • 60 Hz")")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer(minLength: 0)

            Button(action: launchSelectedPlay) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 20, weight: .black))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("JOUER")
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .tracking(1.2)
                        Text(playSubtitle)
                            .font(.system(size: 10.5, weight: .semibold))
                            .opacity(0.78)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 15, weight: .black))
                        .opacity(0.8)
                }
                .foregroundStyle(Color.black.opacity(0.9))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.neon,
                                                     Color(red: 1.0, green: 0.32, blue: 0.42)],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(selection == 0 ? Color.white.opacity(0.85) : .clear, lineWidth: 2)
                )
                .shadow(color: Palette.neon.opacity(0.4), radius: 18, y: 6)
                .scaleEffect(selection == 0 ? 1.015 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selection)
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                StatusPill(text: store.status.label, color: storeStatusColor, icon: storeStatusIcon)
                StatusPill(text: "PRESET \(settings.preset.name.uppercased())\(settings.isAutomaticPreset ? " · AUTO" : "")",
                           color: Palette.cyan)
                StatusPill(text: controllers.primaryPad?.family.title.uppercased() ?? "TACTILE",
                           color: controllers.primaryPad == nil ? Palette.textDim : Palette.ok)
            }
            .lineLimit(1)

            if store.status != .ready {
                Text("Fichiers absents : « Jouer » ouvre l'écran d'installation (import par Finder, Apple Devices ou Fichiers).")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Palette.warn.opacity(0.9))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 8)
        .animation(.easeOut(duration: 0.3), value: appear)
    }

    private var playSubtitle: String {
        switch store.status {
        case .ready:
            return "Fichiers vérifiés • \(store.manifest?.preset ?? "preset") • démarrer la session"
        default:
            return "Vérification des fichiers requise avant lancement"
        }
    }

    private var storeStatusColor: Color {
        switch store.status {
        case .ready: return Palette.ok
        case .noManifest, .unknown: return Palette.warn
        case .incomplete, .corrupt: return Palette.bad
        case .verifying: return Palette.cyan
        }
    }

    private var storeStatusIcon: String {
        switch store.status {
        case .ready: return "checkmark.circle.fill"
        case .noManifest, .unknown: return "tray.and.arrow.down"
        case .incomplete: return "exclamationmark.triangle.fill"
        case .corrupt: return "xmark.octagon.fill"
        case .verifying: return "arrow.triangle.2.circlepath"
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider().overlay(Palette.stroke)
            if let pad = controllers.primaryPad {
                let g = pad.family.glyphs
                HStack(spacing: 12) {
                    hint(g.dpad, "Naviguer")
                    hint(g.confirm, "Sélectionner")
                    hint(g.menu, "Fichiers")
                    Spacer(minLength: 0)
                }
            } else {
                Text("Navigation tactile active • branchez une manette pour des hints adaptés")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(1)
            }
        }
    }

    private func hint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            GlyphBadge(glyph: glyph, size: 21)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
    }

    // MARK: - Colonne droite (menu + manette)

    private var menuPane: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("MENU")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(Palette.textFaint)
                Spacer(minLength: 0)
                Text(chip.modelName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                GearButton(accent: Palette.gold) {
                    selection = 2
                    app.showSettingsSheet = true
                }
            }

            MenuButton(title: "FICHIERS DU JEU",
                       subtitle: filesSubtitle,
                       systemImage: "externaldrive.fill",
                       accent: Palette.cyan,
                       highlighted: selection == 1) {
                selection = 1
                app.openFiles(highlightMissing: store.status != .ready)
            }
            MenuButton(title: "RÉGLAGES",
                       subtitle: "Graphismes par puce, contrôles tactiles, HUD, haptique",
                       systemImage: "slider.horizontal.3",
                       accent: Palette.gold,
                       highlighted: selection == 2) {
                selection = 2
                app.showSettingsSheet = true
            }
            MenuButton(title: "À PROPOS & DIAGNOSTIC",
                       subtitle: "Puce, GPU Metal, thermie, manettes, mémoire",
                       systemImage: "waveform.path.ecg",
                       accent: Palette.neon,
                       highlighted: selection == 3) {
                selection = 3
                app.showAboutSheet = true
            }

            ControllerSummaryCard(compact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 8)
        .animation(.easeOut(duration: 0.3).delay(0.06), value: appear)
    }

    private var filesSubtitle: String {
        switch store.status {
        case .ready:
            return "Manifeste OK • \(Format.bytes(store.presentBytes)) présents"
        case .noManifest:
            return "Aucun manifeste — importer le dossier GameData"
        case .incomplete(let missing, _):
            return "\(missing) fichier(s) manquant(s) — import via Finder/Fichiers"
        case .verifying:
            return "Vérification SHA-256 en cours…"
        case .corrupt:
            return "Archive corrompue ou manifeste illisible"
        case .unknown:
            return "État inconnu — toucher pour vérifier"
        }
    }

    // MARK: - Actions

    private func launchSelectedPlay() {
        guard app.requestPlay() else {
            Haptics.select()
            return
        }
        Haptics.select()
        app.route = .game
    }

    private func handleMenu(_ command: MenuCommand) {
        guard !app.showFilesSheet, !app.showSettingsSheet, !app.showAboutSheet else {
            return
        }
        switch command {
        case .up:
            selection = (selection - 1 + items.count) % items.count
        case .down:
            selection = (selection + 1) % items.count
        case .confirm:
            activate(selection)
        case .cancel:
            break
        case .menu:
            selection = 1
            app.openFiles(highlightMissing: store.status != .ready)
        case .left, .right, .options:
            break
        }
    }

    private func activate(_ index: Int) {
        switch items[index] {
        case .play:
            launchSelectedPlay()
        case .files:
            app.openFiles(highlightMissing: store.status != .ready)
        case .settings:
            app.showSettingsSheet = true
        case .about:
            app.showAboutSheet = true
        }
    }
}

enum LauncherItem: Int, CaseIterable {
    case play, files, settings, about
}

extension Bundle {
    var appVersion: String {
        let short = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
