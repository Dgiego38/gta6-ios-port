import SwiftUI

struct LauncherView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var controllers: ControllerManager

    @State private var selection: Int = 0
    @State private var appear = false

    private let items = LauncherItem.allCases

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                statusRow
                playSection
                menuSection
                ControllerSummaryCard()
                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 34)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $app.showFilesSheet) {
            GameFilesView(showMissingBanner: app.filesSheetShowsMissingBanner)
                .environmentObject(app)
                .environmentObject(store)
                .environmentObject(app.server)
                .environmentObject(settings)
        }
        .sheet(isPresented: $app.showSettingsSheet) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(settings)
                .environmentObject(controllers)
        }
        .sheet(isPresented: $app.showAboutSheet) {
            AboutView()
                .environmentObject(store)
                .environmentObject(controllers)
                .environmentObject(app.server)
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

    // MARK: En-tête

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatusPill(text: "iOS PORT", color: Palette.neon)
                StatusPill(text: "V\(Bundle.main.appVersion)", color: Palette.textDim)
                Spacer()
                if store.status == .ready {
                    StatusPill(text: "JEU PRÊT", color: Palette.ok, icon: "checkmark.circle.fill")
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("GTA")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("VI")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(colors: [Palette.neon, Palette.gold],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .shadow(color: Palette.neon.opacity(0.5), radius: 18)
            }

            Text("Launcher & runtime iOS — tactile, manettes, transfert Wi-Fi")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 10)
        .animation(.easeOut(duration: 0.35), value: appear)
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            StatusPill(text: store.status.label, color: storeStatusColor,
                       icon: storeStatusIcon)
            StatusPill(text: "PRESET \(settings.preset.name.uppercased())",
                       color: Palette.cyan)
            if let pad = controllers.primaryPad {
                StatusPill(text: pad.family.title.uppercased(), color: Palette.ok)
            } else {
                StatusPill(text: "TACTILE", color: Palette.textDim)
            }
            Spacer(minLength: 0)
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

    // MARK: Jouer

    private var playSection: some View {
        VStack(spacing: 10) {
            Button(action: launchSelectedPlay) {
                HStack(spacing: 14) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .black))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("JOUER")
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .tracking(1.2)
                        Text(playSubtitle)
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.75)
                    }
                    Spacer()
                    if selection == 0 {
                        Image(systemName: "chevron.right.2")
                            .font(.system(size: 16, weight: .black))
                            .opacity(0.8)
                    }
                }
                .foregroundStyle(Color.black.opacity(0.9))
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.neon,
                                                     Color(red: 1.0, green: 0.32, blue: 0.42)],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(selection == 0 ? Color.white.opacity(0.85) : .clear, lineWidth: 2)
                )
                .shadow(color: Palette.neon.opacity(0.4), radius: 22, y: 8)
                .scaleEffect(selection == 0 ? 1.015 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selection)
            }
            .buttonStyle(.plain)

            if store.status != .ready {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                    Text("Les fichiers du jeu ne sont pas encore dans l'app : le clic sur Jouer affiche l'écran d'import.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.warn.opacity(0.9))
                .padding(.horizontal, 4)
            }
        }
    }

    private var playSubtitle: String {
        switch store.status {
        case .ready:
            return "Fichiers vérifiés • \(store.manifest?.preset ?? "preset") • démarrer la session"
        default:
            return "Vérification des fichiers requise avant lancement"
        }
    }

    // MARK: Menu

    private var menuSection: some View {
        VStack(spacing: 10) {
            MenuButton(title: "FICHIERS DU JEU",
                       subtitle: filesSubtitle,
                       systemImage: "externaldrive.fill",
                       accent: Palette.cyan,
                       highlighted: selection == 1) {
                selection = 1
                app.openFiles(highlightMissing: store.status != .ready)
            }
            MenuButton(title: "RÉGLAGES",
                       subtitle: "Graphismes iPhone, contrôles tactiles, HUD, haptique",
                       systemImage: "slider.horizontal.3",
                       accent: Palette.gold,
                       highlighted: selection == 2) {
                selection = 2
                app.showSettingsSheet = true
            }
            MenuButton(title: "À PROPOS & DIAGNOSTIC",
                       subtitle: "Manettes, réseau, journal de vérification",
                       systemImage: "waveform.path.ecg",
                       accent: Palette.neon,
                       highlighted: selection == 3) {
                selection = 3
                app.showAboutSheet = true
            }
        }
    }

    private var filesSubtitle: String {
        switch store.status {
        case .ready:
            return "Manifeste OK • \(GameDataStore.formattedBytes(store.presentBytes)) présents"
        case .noManifest:
            return "Aucun manifeste — importer les fichiers du jeu"
        case .incomplete(let missing, _):
            return "\(missing) fichier(s) manquant(s) — importer depuis le PC"
        case .verifying:
            return "Vérification SHA-256 en cours…"
        case .corrupt:
            return "Archive corrompue — relancer le transfert"
        case .unknown:
            return "État inconnu — toucher pour vérifier"
        }
    }

    // MARK: Pied

    private var footer: some View {
        VStack(spacing: 8) {
            Divider().overlay(Palette.stroke)
            if let pad = controllers.primaryPad {
                let g = pad.family.glyphs
                HStack(spacing: 14) {
                    hint(g.dpad, "Naviguer")
                    hint(g.confirm, "Sélectionner")
                    hint(g.menu, "Menu")
                }
            } else {
                Text("Navigation tactile active • branchez une manette pour des hints adaptés")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textFaint)
            }
        }
        .padding(.top, 4)
    }

    private func hint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            GlyphBadge(glyph: glyph, size: 24)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.textDim)
        }
    }

    // MARK: Actions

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
