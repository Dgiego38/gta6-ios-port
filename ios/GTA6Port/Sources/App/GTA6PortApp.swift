import SwiftUI

@main
struct GTA6PortApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.store)
                .environmentObject(app.settings)
                .environmentObject(app.input)
                .environmentObject(app.controllers)
                .environmentObject(app.server)
                .preferredColorScheme(.dark)
                .onAppear {
                    app.bootstrap()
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
    }
}
