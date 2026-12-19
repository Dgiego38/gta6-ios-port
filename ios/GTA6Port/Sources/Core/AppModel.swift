import SwiftUI

enum AppRoute: Equatable {
    case launcher
    case game
}

/// Modèle racine : possède les stores et pilote la navigation.
final class AppModel: ObservableObject {

    @Published var route: AppRoute = .launcher
    @Published var showFilesSheet = false
    @Published var filesSheetShowsMissingBanner = false
    @Published var showSettingsSheet = false
    @Published var showAboutSheet = false
    /// Sélecteur Fichiers (ZIP du jeu) présenté au niveau racine.
    @Published var showZipImporter = false

    let store = GameDataStore()
    let settings = SettingsStore()
    let input = GameInput()
    let controllers: ControllerManager

    private let defaults = UserDefaults.standard
    private let autoPromptKey = "gta6.autoPromptedZip"

    init() {
        controllers = ControllerManager(input: input)
    }

    func bootstrap() {
        store.refresh()
        controllers.start()
    }

    /// Premier lancement : demande le ZIP du jeu et ouvre le sélecteur Fichiers
    /// automatiquement (une seule fois par installation de l'app).
    func autoPromptZipIfNeeded() {
        guard route == .launcher,
              !showZipImporter,
              !showFilesSheet,
              !store.install.isBusy,
              store.status != .ready,
              !defaults.bool(forKey: autoPromptKey) else { return }
        defaults.set(true, forKey: autoPromptKey)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            guard let self,
                  self.route == .launcher,
                  !self.showZipImporter,
                  !self.showFilesSheet,
                  !self.store.install.isBusy,
                  self.store.status != .ready else { return }
            Haptics.select()
            self.showZipImporter = true
        }
    }

    /// « Jouer » : démarre si les fichiers sont prêts, sinon lance le flux
    /// d'installation classique (sélecteur de ZIP ou progression en cours).
    func requestPlay() -> Bool {
        store.refresh()
        switch store.status {
        case .ready:
            return true
        default:
            beginInstallFlow()
            return false
        }
    }

    /// Ouvre le sélecteur de ZIP, ou l'écran de progression si un import tourne.
    func beginInstallFlow() {
        store.refresh()
        if store.install.isBusy {
            showFilesSheet = true
        } else {
            filesSheetShowsMissingBanner = false
            showZipImporter = true
        }
    }

    /// ZIP choisi dans Fichiers : décompression directe + shaders iPhone.
    func handlePickedZip(_ urls: [URL]) {
        guard let url = urls.first else { return }
        filesSheetShowsMissingBanner = false
        store.startImport(from: url)
        // Affiche la progression (décompression + shaders) dès que le
        // sélecteur Fichiers a fini de se refermer.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.route == .launcher else { return }
            self.showFilesSheet = true
        }
    }

    /// Depuis l'écran « ZIP & fichiers du jeu » : referme la feuille puis
    /// ouvre le sélecteur Fichiers (un seul `.fileImporter` dans l'app).
    func chooseZipFromFilesSheet() {
        showFilesSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, self.route == .launcher else { return }
            self.showZipImporter = true
        }
    }

    func openFiles(highlightMissing: Bool = false) {
        store.refresh()
        filesSheetShowsMissingBanner = highlightMissing
        showFilesSheet = true
    }

    func quitToLauncher() {
        input.clearAll()
        route = .launcher
        store.refresh()
    }

    /// Lance la partie depuis l'écran d'import une fois les fichiers prêts.
    func launchGameIfReady() {
        store.refresh()
        guard store.status == .ready else { return }
        input.clearAll()
        route = .game
    }
}
