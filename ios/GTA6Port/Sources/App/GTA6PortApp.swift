import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
struct GTA6PortApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.store)
                .environmentObject(app.settings)
                .environmentObject(app.input)
                .environmentObject(app.controllers)
                .preferredColorScheme(.dark)
                .onAppear {
                    app.bootstrap()
                    LandscapeEnforcer.apply()
                    app.autoPromptSourceIfNeeded()
                }
        }
    }
}

/// Racine de navigation : empile les écrans sans feuille modale (aucun risque
/// de rester bloqué) ; l'écran de jeu reste monté sous les réglages ouverts
/// depuis la pause. Un seul `.fileImporter` pour tout le jeu (ZIP ou dossier).
struct RootView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            AppBackground()

            if app.isGameMounted {
                GameView()
                    .transition(.opacity)
                    .zIndex(1)
            } else if app.route == .launcher {
                LauncherView()
                    .transition(.opacity)
                    .zIndex(1)
            }

            switch app.route {
            case .importer:
                GameFilesView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(2)
            case .settings:
                SettingsView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(2)
            case .about:
                AboutView()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(2)
            case .launcher, .game:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.22), value: app.route)
        .statusBarHidden(true)
        .fileImporter(isPresented: $app.showSourceImporter,
                      allowedContentTypes: [.zip, .folder],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls): app.handlePickedSource(urls)
            case .failure: break
            }
        }
        .onAppear {
            LandscapeEnforcer.requestLandscape()
        }
    }
}
