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

    let store = GameDataStore()
    let settings = SettingsStore()
    let input = GameInput()
    let server = FileServer.shared
    let controllers: ControllerManager

    init() {
        controllers = ControllerManager(input: input)
    }

    func bootstrap() {
        store.refresh()
        controllers.start()
    }

    /// Vérifie les fichiers au moment du clic sur « Jouer ».
    /// Retourne `true` si le jeu peut démarrer, sinon ouvre l'écran d'import.
    func requestPlay() -> Bool {
        store.refresh()
        switch store.status {
        case .ready:
            return true
        default:
            filesSheetShowsMissingBanner = true
            showFilesSheet = true
            return false
        }
    }

    func openFiles(highlightMissing: Bool = false) {
        store.refresh()
        filesSheetShowsMissingBanner = highlightMissing
        showFilesSheet = true
    }

    func quitToLauncher() {
        server.stop()
        input.clearAll()
        route = .launcher
        store.refresh()
    }
}
