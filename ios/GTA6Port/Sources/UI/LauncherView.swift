import SwiftUI

/// Lanceur paysage : héros + gros bouton d'action à gauche, menu et manette à
/// droite. Premier lancement : demande le ZIP du jeu et ouvre le sélecteur
/// Fichiers (décompression directe + recompilation des shaders pour iPhone).
/// Aucun défilement : chaque écran tient dans la hauteur utile en paysage.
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
            HStack(alignment: .center, spacing: 16) {
                heroPane
                menuPane
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .fullScreenCover(isPresented: $app.showFilesSheet) {
            GameFilesView()
                .environmentObject(app)
                .environmentObject(store)
                .environmentObject(settings)
                .environmentObject(controllers)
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

    // MARK: - Colonne gauche (héros + action principale)

    private var heroPane: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Ligne 1 : identité + état d'installation (jamais tronqué).
            HStack(spacing: 5) {
                StatusPill(text: "iOS PORT", color: Palette.neon)
                StatusPill(text: "V\(Bundle.main.appVersion)", color: Palette.textDim)
                Spacer(minLength: 4)
                StatusPill(text: store.status.label, color: storeStatusColor, icon: storeStatusIcon)
            }

            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("GTA")
                    .font(.system(size: 56, weight: .black, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("VI")
                    .font(.system(size: 56, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(colors: [Palette.neon, Palette.gold],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .shadow(color: Palette.neon.opacity(0.5), radius: 14)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)

            Text("Runtime Metal • \(chip.chipName) • GPU \(chip.gpuFamily)\(chip.proMotion ? " • 120 Hz" : " • 60 Hz")")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 0)

            Button(action: primaryAction) {
                HStack(spacing: 11) {
                    Image(systemName: primaryIcon)
                        .font(.system(size: 19, weight: .black))
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(primaryTitle)
                            .font(.system(size: 21, weight: .black, design: .rounded))
                            .tracking(1.0)
                            .lineLimit(1)
                            .minimumScaleFactor(0.62)
                        Text(primarySubtitle)
                            .font(.system(size: 10, weight: .semibold))
                            .opacity(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: primaryChevron)
                        .font(.system(size: 14, weight: .black))
                        .opacity(0.8)
                }
                .foregroundStyle(Color.black.opacity(0.9))
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.neon,
                                                     Color(red: 1.0, green: 0.32, blue: 0.42)],
                                             startPoint: .topLeading,
                                             endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selection == 0 ? Color.white.opacity(0.85) : .clear, lineWidth: 2)
                )
                .shadow(color: Palette.neon.opacity(0.38), radius: 16, y: 5)
                .scaleEffect(selection == 0 ? 1.012 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selection)
            }
            .buttonStyle(.plain)

            if store.install.isBusy || (store.install.isFinished && store.status != .ready) {
                progressStrip
            }

            HStack(spacing: 5) {
                StatusPill(text: "PRESET \(settings.preset.name.uppercased())\(settings.isAutomaticPreset ? " · AUTO" : "")",
                           color: Palette.cyan)
                StatusPill(text: controllers.primaryPad?.family.title.uppercased() ?? "TACTILE",
                           color: controllers.primaryPad == nil ? Palette.textDim : Palette.ok)
                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 8)
        .animation(.easeOut(duration: 0.3), value: appear)
    }

    private var progressStrip: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.09))
                    Capsule()
                        .fill(LinearGradient(colors: [Palette.neon, Palette.cyan],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geo.size.width * CGFloat(min(1, max(0, store.install.fraction)))))
                }
            }
            .frame(height: 5)
            Text("\(Int(store.install.fraction * 100)) % • \(store.install.title)")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.cyan)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var primaryTitle: String {
        if store.status == .ready { return "JOUER" }
        if store.install.isBusy { return "INSTALLATION EN COURS" }
        return "INSTALLER LE JEU"
    }

    private var primarySubtitle: String {
        if store.status == .ready {
            let preset = store.manifest?.preset ?? settings.preset.id
            return "Lancer la session • \(Format.bytes(store.presentBytes)) • \(preset)"
        }
        if store.install.isBusy {
            return "\(Int(store.install.fraction * 100)) % • toucher pour le détail"
        }
        if let source = store.zipSource {
            return "Choisir un ZIP • mémorisé : \(source.name)"
        }
        return "Choisir le ZIP du jeu dans Fichiers"
    }

    private var primaryIcon: String {
        if store.status == .ready { return "play.fill" }
        if store.install.isBusy { return "arrow.down.circle.fill" }
        return "square.and.arrow.down.fill"
    }

    private var primaryChevron: String {
        if store.status == .ready { return "chevron.right.2" }
        if store.install.isBusy { return "chevron.right" }
        return "chevron.right"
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
        case .noManifest, .unknown: return "square.and.arrow.down"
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
                HStack(spacing: 10) {
                    hint(g.dpad, "Naviguer")
                    hint(g.confirm, "Sélectionner")
                    hint(g.menu, "Fichiers")
                    Spacer(minLength: 0)
                }
            } else {
                Text("Navigation tactile • branchez une manette pour les hints")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    private func hint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            GlyphBadge(glyph: glyph, size: 20)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
        }
    }

    // MARK: - Colonne droite (menu + manette)

    private var menuPane: some View {
        VStack(spacing: 6) {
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
                    .minimumScaleFactor(0.7)
                GearButton(accent: Palette.gold, size: 34) {
                    selection = 2
                    app.showSettingsSheet = true
                }
            }

            MenuButton(title: "ZIP & FICHIERS DU JEU",
                       subtitle: filesSubtitle,
                       systemImage: "doc.zipper",
                       accent: Palette.cyan,
                       highlighted: selection == 1) {
                selection = 1
                app.openFiles(highlightMissing: store.status != .ready)
            }
            MenuButton(title: "RÉGLAGES",
                       subtitle: "Graphismes par puce, tactile, HUD, haptique",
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
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 8)
        .animation(.easeOut(duration: 0.3).delay(0.06), value: appear)
    }

    private var filesSubtitle: String {
        if store.install.isBusy {
            return "\(store.install.title) • \(Int(store.install.fraction * 100)) %"
        }
        switch store.status {
        case .ready:
            return "Installé • \(Format.bytes(store.presentBytes)) • shaders \(store.shadersCurrent ? "OK" : "à compiler")"
        case .noManifest:
            return store.zipSource == nil
                ? "Choisir le ZIP du jeu (.zip) dans Fichiers"
                : "ZIP mémorisé : \(store.zipSource?.name ?? "")"
        case .incomplete(let missing, _):
            return "\(missing) archive(s) manquante(s) — relancer l'import"
        case .verifying:
            return "Vérification SHA-256 en cours…"
        case .corrupt:
            return "Archive corrompue ou manifeste illisible"
        case .unknown:
            return "État inconnu — toucher pour vérifier"
        }
    }

    // MARK: - Actions

    private func primaryAction() {
        if store.status == .ready {
            guard app.requestPlay() else {
                Haptics.select()
                return
            }
            Haptics.select()
            app.route = .game
        } else if store.install.isBusy {
            Haptics.tap()
            app.openFiles()
        } else {
            Haptics.select()
            app.beginInstallFlow()
        }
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
            primaryAction()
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
