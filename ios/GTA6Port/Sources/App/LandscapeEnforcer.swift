import Foundation
import UIKit

/// Verrouille l'app en paysage dès le lancement, même si le verrou de rotation
/// de l'iPhone est activé : le système respecte les orientations déclarées par
/// l'app (`supportedInterfaceOrientationsFor`) et `requestGeometryUpdate`
/// bascule la fenêtre en paysage si l'iPhone est tenu à la verticale.
final class AppDelegate: NSObject, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        LandscapeEnforcer.apply()
        return true
    }

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        .landscape
    }
}

enum LandscapeEnforcer {

    /// Masque imposé à toutes les fenêtres et contrôleurs racine.
    static func apply() {
        // L'AppDelegate ci-dessus répond `.landscape` pour toutes les fenêtres ;
        // on force aussi une demande de géométrie pour les scènes déjà créées.
        DispatchQueue.main.async {
            requestLandscape()
        }
    }

    /// Demande explicitement à chaque scène connectée de passer en paysage.
    static func requestLandscape() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            if #available(iOS 16.0, *) {
                let prefs = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)
                windowScene.requestGeometryUpdate(prefs) { _ in
                    // Refus possible si la scène est en transition : le masque
                    // de l'AppDelegate reste appliqué au prochain tour.
                }
                for window in windowScene.windows {
                    window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
                }
            }
        }
    }
}

extension UIWindowScene {
    /// Force le paysage pour une scène donnée (appelé à l'apparition de la vue racine).
    func enforceLandscape() {
        if #available(iOS 16.0, *) {
            let prefs = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)
            requestGeometryUpdate(prefs, errorHandler: nil)
            for window in windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
    }
}
