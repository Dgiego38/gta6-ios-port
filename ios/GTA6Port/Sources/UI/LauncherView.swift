import SwiftUI

/// Lanceur paysage : identité + action principale à gauche, menu clair à
/// droite. Premier lancement : ouvre l'écran d'import et le sélecteur Fichiers
/// (ZIP ou dossier du jeu), puis l'utilisateur choisit ce qu'il veut garder.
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
            GeometryReader { geo in
                let menuWidth = min(336, max(268, geo.size.width * 0.42))
                VStack(spacing: 7) {
                    topBar
                    HStack(alignment: .top, spacing: 14) {
                        heroColumn
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        menuColumn
                            .frame(width: menuWidth)
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                    footer
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
        }
        .onAppear {
            controllers.onMenuCommand = handleMenu
            selection = 0
            appear = true
            store.refresh()
        }
        .onDisappear {
            controllers.onMenuCommand = nil
        }
    }

    // MARK: - Barre supérieure

    private var topBar: some View {
        HStack(spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.neon, Palette.gold],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 24, height: 24)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Color.black.opacity(0.85))
            }
            Text("GTA VI")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(Palette.text)
            StatusPill(text: "iOS PORT V\(Bundle.main.appVersion)", color: Palette.neon)
            Spacer(minLength: 4)
            StatusPill(text: "\(chip.chipName) • \(chip.gpuFamily)", color: Palette.cyan, icon: "cpu")
            StatusPill(text: store.status.label, color: storeStatusColor, icon: storeStatusIcon)
        }
        .frame(height: 26)
        .opacity(appear ? 1 : 0)
    }

    // MARK: - Colonne gauche (héros + action principale)

    private var heroColumn: some View {
        VStack(alignment: .leading, spacing: 5) {
            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("GTA")
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .foregroundStyle(Palette.text)
                Text("VI")
                    .font(.system(size: 54, weight: .black, design: .rounded))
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
                .minimumScaleFactor(0.68)

            Spacer(minLength: 4)

            Button(action: primaryAction) {
                HStack(spacing: 11) {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.16))
                        Image(systemName: primaryIcon)
                            .font(.system(size: 17, weight: .black))
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 0) {
                        Text(primaryTitle)
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(primarySubtitle)
                            .font(.system(size: 10, weight: .bold))
                            .opacity(0.82)
                            .lineLimit(1)
                            .minimumScaleFactor(0.66)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: primaryChevron)
                        .font(.system(size: 14, weight: .black))
                        .opacity(0.85)
                }
                .foregroundStyle(Color.black.opacity(0.90))
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .fill(LinearGradient(colors: store.status == .ready
                                             ? [Palette.ok, Palette.cyan]
                                             : [Palette.neon, Color(red: 1.0, green: 0.52, blue: 0.48)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                        .stroke(selection == 0 ? Color.white.opacity(0.85) : Color.white.opacity(0.12),
                                lineWidth: selection == 0 ? 2 : 1)
                )
                .shadow(color: (store.status == .ready ? Palette.ok : Palette.neon).opacity(0.34),
                        radius: 16, y: 5)
                .scaleEffect(selection == 0 ? 1.012 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selection)
            }
            .buttonStyle(.plain)

            if store.install.isBusy || store.install.isFinished {
                progressStrip
            }

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                InfoTile(title: "Archives",
                         value: store.status == .ready ? "\(store.files.count)" : "—",
                         tint: Palette.cyan)
                InfoTile(title: "Données",
                         value: store.status == .ready ? Format.bytes(store.presentBytes) : "aucune",
                         tint: Palette.text)
                InfoTile(title: "Shaders iPhone",
                         value: store.shadersCurrent ? "OK" : "à compiler",
                         tint: store.shadersCurrent ? Palette.ok : Palette.gold)
            }
        }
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
            Text("\(Int(store.install.fraction * 100)) % • \(store.install.title) — toucher pour le détail")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.cyan)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }

    private var primaryTitle: String {
        if store.status == .ready { return "JOUER" }
        if store.install.isBusy { return store.isExternalMode ? "CONTRÔLE EN COURS" : "IMPORT EN COURS" }
        if store.isExternalMode {
            return "OUVRIR LE JEU"
        }
        if case .incomplete = store.status { return "RÉPARER L'INSTALLATION" }
        return "CHOISIR LE JEU"
    }

    private var primarySubtitle: String {
        if store.status == .ready {
            let preset = store.manifest?.preset ?? settings.preset.id
            return "Lancer la session • \(Format.bytes(store.presentBytes)) • \(preset)"
        }
        if store.install.isBusy {
            return "\(Int(store.install.fraction * 100)) % • \(store.install.title)"
        }
        if let source = store.source {
            return source.kind == .folder
                ? "Disque externe • \(source.matchedFileCount) fichiers • lecture directe"
                : "\(source.name) • choisir ce qu'on garde et vérifier la place"
        }
        return "Brancher le disque, choisir le dossier du jeu dans Fichiers"
    }

    private var primaryIcon: String {
        if store.status == .ready { return "play.fill" }
        if store.install.isBusy { return "arrow.down.circle.fill" }
        if store.isExternalMode { return "externaldrive.fill" }
        return "square.and.arrow.down.fill"
    }

    private var primaryChevron: String {
        if store.status == .ready { return "chevron.right.2" }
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
        VStack(spacing: 4) {
            Rectangle().fill(Palette.stroke).frame(height: 1)
            HStack(spacing: 10) {
                if let pad = controllers.primaryPad {
                    let g = pad.family.glyphs
                    hint(g.dpad, "Naviguer")
                    hint(g.confirm, "Sélectionner")
                    hint(g.menu, "Importer")
                } else {
                    Text("Tout est tactile • branchez une manette pour les hints")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("PAYSAGE • SANS DÉFILEMENT")
                    .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(1)
            }
        }
        .frame(height: 22)
    }

    private func hint(_ glyph: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            GlyphBadge(glyph: glyph, size: 19)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(Palette.textDim)
                .lineLimit(1)
        }
    }

    // MARK: - Colonne droite (menu + manette)

    private var menuColumn: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("MENU")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.6)
                    .foregroundStyle(Palette.textFaint)
                Spacer(minLength: 0)
                Text(chip.modelName)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .frame(height: 18)

            MenuButton(title: "JEU & FICHIERS",
                       subtitle: filesSubtitle,
                       systemImage: "square.stack.3d.down.right.fill",
                       accent: Palette.cyan,
                       highlighted: selection == 1) {
                selection = 1
                Haptics.select()
                app.openImporter()
            }

            MenuButton(title: "RÉGLAGES",
                       subtitle: "Graphismes par puce, tactile, manette, HUD",
                       systemImage: "slider.horizontal.3",
                       accent: Palette.gold,
                       highlighted: selection == 2) {
                selection = 2
                Haptics.select()
                app.openSettings()
            }

            MenuButton(title: "À PROPOS & DIAGNOSTIC",
                       subtitle: "Puce Metal, thermie, mémoire, manettes",
                       systemImage: "waveform.path.ecg",
                       accent: Palette.neon,
                       highlighted: selection == 3) {
                selection = 3
                Haptics.select()
                app.openAbout()
            }

            ControllerSummaryCard(compact: true)
            Spacer(minLength: 0)
        }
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
            if store.isExternalMode {
                return "Disque • \(Format.bytes(store.presentBytes)) • shaders \(store.shadersCurrent ? "OK" : "à compiler")"
            }
            return "Installé • \(Format.bytes(store.presentBytes)) • shaders \(store.shadersCurrent ? "OK" : "à compiler")"
        case .noManifest:
            if let source = store.source {
                return "Source prête : \(source.name) (\(source.matchedFileCount) fichiers reconnus)"
            }
            return "Choisir le dossier du jeu (disque externe) ou un ZIP dans Fichiers"
        case .incomplete(let missing, _):
            return store.isExternalMode
                ? "\(missing) fichier(s) manquant(s) sur le disque — rebrancher / revérifier"
                : "\(missing) archive(s) manquante(s) — réimporter"
        case .verifying:
            return "Vérification SHA-256 en cours…"
        case .corrupt:
            return store.isExternalMode
                ? "Fichiers du disque illisibles — rebrancher le disque"
                : "Manifeste illisible ou archive corrompue"
        case .unknown:
            return "État inconnu — toucher pour vérifier"
        }
    }

    // MARK: - Actions

    private func primaryAction() {
        if store.status == .ready {
            if app.openGameIfReady() {
                Haptics.select()
            }
        } else {
            Haptics.select()
            app.openImporter()
        }
    }

    private func handleMenu(_ command: MenuCommand) {
        guard app.route == .launcher else { return }
        switch command {
        case .up:
            selection = (selection - 1 + items.count) % items.count
            Haptics.tap()
        case .down:
            selection = (selection + 1) % items.count
            Haptics.tap()
        case .confirm:
            activate(selection)
        case .cancel:
            break
        case .menu:
            selection = 1
            Haptics.select()
            app.openImporter()
        case .left, .right, .options:
            break
        }
    }

    private func activate(_ index: Int) {
        switch items[index] {
        case .play:
            primaryAction()
        case .files:
            Haptics.select()
            app.openImporter()
        case .settings:
            Haptics.select()
            app.openSettings()
        case .about:
            Haptics.select()
            app.openAbout()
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
