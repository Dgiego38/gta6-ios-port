import SwiftUI

enum AppRoute: Equatable, Hashable {
    case launcher
    case importer
    case settings
    case about
    case game
}

/// Modèle racine : possède les stores et pilote la navigation par pile de
/// routes (écran principal → import / réglages / à propos / jeu → retour).
/// Aucun écran n'est présenté en feuille modale : le bouton « Retour » et le
/// bouton B / Échap de la manette ramènent toujours à l'écran précédent ou au
/// menu principal sans quitter l'app.
final class AppModel: ObservableObject {

    /// Pile de navigation (le dernier élément est l'écran affiché).
    @Published private(set) var routeStack: [AppRoute] = [.launcher]
    /// Sélecteur Fichiers (ZIP ou dossier du jeu) présenté au niveau racine.
    @Published var showSourceImporter = false

    let store = GameDataStore()
    let settings = SettingsStore()
    let input = GameInput()
    let controllers: ControllerManager

    private let defaults = UserDefaults.standard
    private let autoPromptKey = "gta6.autoPromptedSource"

    init() {
        controllers = ControllerManager(input: input)
    }

    /// Écran actuellement affiché.
    var route: AppRoute { routeStack.last ?? .launcher }

    /// Le jeu est-il monté dans la pile (écran de jeu ou réglages par-dessus) ?
    var isGameMounted: Bool { routeStack.contains(.game) }

    func bootstrap() {
        store.refresh()
        // Disque externe mémorisé : retrouve le jeu directement sur le disque.
        store.restoreSourceIfNeeded()
        controllers.start()
    }

    // MARK: - Navigation

    func openImporter() {
        store.refresh()
        if route != .importer { routeStack.append(.importer) }
    }

    func openSettings() {
        if route != .settings { routeStack.append(.settings) }
    }

    func openAbout() {
        if route != .about { routeStack.append(.about) }
    }

    /// Retour à l'écran précédent (ou au menu principal si la pile est vide).
    func goBack() {
        guard routeStack.count > 1 else {
            routeStack = [.launcher]
            return
        }
        routeStack.removeLast()
        if route == .launcher || route == .game {
            store.refresh()
        }
    }

    /// Retour direct au menu principal (launcher), sans quitter l'app.
    func goHome() {
        input.clearAll()
        routeStack = [.launcher]
        store.refresh()
    }

    func quitToLauncher() {
        input.clearAll()
        routeStack = [.launcher]
        store.refresh()
    }

    /// Ouvre la session de jeu si les fichiers sont prêts. Retourne `false`
    /// sinon (il faut d'abord importer / réparer les fichiers).
    @discardableResult
    func openGameIfReady() -> Bool {
        store.refresh()
        guard store.status == .ready else { return false }
        input.clearAll()
        routeStack = [.launcher, .game]
        return true
    }

    // MARK: - Premier lancement

    /// Premier lancement sans données installées : ouvre l'écran d'import et
    /// le sélecteur Fichiers pour choisir le ZIP ou le dossier du jeu (une
    /// seule fois par installation de l'app).
    func autoPromptSourceIfNeeded() {
        guard route == .launcher,
              !showSourceImporter,
              !store.install.isBusy,
              store.status != .ready,
              !defaults.bool(forKey: autoPromptKey) else { return }
        defaults.set(true, forKey: autoPromptKey)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self,
                  self.route == .launcher,
                  !self.showSourceImporter,
                  !self.store.install.isBusy,
                  self.store.status != .ready else { return }
            Haptics.select()
            self.openImporter()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.route == .importer, !self.store.install.isBusy else { return }
                self.showSourceImporter = true
            }
        }
    }

    // MARK: - Sélecteur de source (ZIP ou dossier)

    /// Ouvre le sélecteur Fichiers (ZIP ou dossier du jeu).
    func chooseSourceFromImporter() {
        guard !store.install.isBusy else { return }
        showSourceImporter = true
    }

    /// Source choisie dans Fichiers : identifie les fichiers du catalogue,
    /// mémorise le marque-page et affiche l'écran de sélection / stockage.
    func handlePickedSource(_ urls: [URL]) {
        guard let url = urls.first else { return }
        store.stageSource(url: url)
        if route != .importer {
            routeStack.append(.importer)
        }
    }
}
