import Foundation
import Combine
import CoreGraphics

/// Boutons logiques, indépendants du constructeur de la manette.
enum PadButton: String, CaseIterable, Hashable {
    case a, b, x, y
    case up, down, left, right
    case l1, r1, l2, r2, l3, r3
    case menu, options
}

/// Commandes de navigation (menus et in-game), abstraites du périphérique.
enum MenuCommand: Equatable {
    case up, down, left, right
    case confirm, cancel, menu, options
}

/// État d'entrée unifié : fusionne stick tactile et manette physique.
/// Les sticks ne sont volontairement pas `@Published` (lus à 60 Hz par le
/// moteur) ; seuls les boutons le sont pour rafraîchir l'overlay tactile.
final class GameInput: ObservableObject {

    // Sticks manette (valeurs -1…1)
    private(set) var gamepadLeft: CGPoint = .zero
    private(set) var gamepadRight: CGPoint = .zero
    private(set) var gamepadLT: Float = 0
    private(set) var gamepadRT: Float = 0

    // Sticks tactiles (valeurs -1…1)
    var touchLeft: CGPoint = .zero {
        didSet { objectWillChange.send() }
    }
    var touchRight: CGPoint = .zero {
        didSet { objectWillChange.send() }
    }

    /// Boutons pressés (manette physique).
    @Published private(set) var pressed: Set<PadButton> = []
    /// Boutons pressés au tactile.
    @Published private(set) var touchPressed: Set<PadButton> = []

    /// Stick gauche effectif (tactile prioritaire s'il est actif).
    var leftStick: CGPoint {
        touchLeft == .zero ? gamepadLeft : touchLeft
    }

    var rightStick: CGPoint {
        touchRight == .zero ? gamepadRight : touchRight
    }

    // MARK: Manette

    func setGamepad(left: CGPoint, right: CGPoint, LT: Float, RT: Float, buttons: Set<PadButton>) {
        gamepadLeft = left
        gamepadRight = right
        gamepadLT = LT
        gamepadRT = RT
        if buttons != pressed {
            pressed = buttons
        }
    }

    // MARK: Tactile

    func setTouchStick(_ value: CGPoint, side: Side) {
        switch side {
        case .left:  if touchLeft != value { touchLeft = value }
        case .right: if touchRight != value { touchRight = value }
        }
    }

    func setTouchButton(_ button: PadButton, _ down: Bool) {
        if down {
            if !touchPressed.contains(button) {
                touchPressed.insert(button)
                Haptics.press()
            }
        } else {
            touchPressed.remove(button)
        }
    }

    func isDown(_ button: PadButton) -> Bool {
        pressed.contains(button) || touchPressed.contains(button)
    }

    func clearAll() {
        gamepadLeft = .zero
        gamepadRight = .zero
        gamepadLT = 0
        gamepadRT = 0
        if !pressed.isEmpty { pressed = [] }
        touchLeft = .zero
        touchRight = .zero
        if !touchPressed.isEmpty { touchPressed = [] }
    }

    enum Side { case left, right }
}
