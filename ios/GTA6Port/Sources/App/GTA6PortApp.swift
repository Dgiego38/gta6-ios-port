import SwiftUI
import UIKit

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
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            AppBackground()

            switch app.route {
            case .launcher:
                LauncherView()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            case .game:
                GameView()
                    .environmentObject(app)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: app.route)
        .statusBarHidden(true)
        .onAppear {
            LandscapeEnforcer.requestLandscape()
        }
    }
}
