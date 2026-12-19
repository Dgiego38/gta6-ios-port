import Foundation
import Combine
import GameController
import QuartzCore

// MARK: - Constructeurs & glyphes

enum PadFamily: String, Codable {
    case playStation
    case xbox
    case nintendo
    case generic

    var title: String {
        switch self {
        case .playStation: return "PlayStation"
        case .xbox:        return "Xbox"
        case .nintendo:    return "Nintendo"
        case .generic:     return "Manette MFi / générique"
        }
    }

    /// Jeu de glyphes affiché dans l'UI et les hints en jeu, selon le
    /// constructeur détecté (DualSense/DualShock, Xbox, Switch/MFi).
    var glyphs: PadGlyphs {
        switch self {
        case .playStation:
            return PadGlyphs(bottom: "✕", right: "○", left: "□", top: "△",
                             l1: "L1", r1: "R1", l2: "L2", r2: "R2",
                             l3: "L3", r3: "R3", menu: "≡", options: "OPTIONS",
                             dpad: "✥")
        case .xbox:
            return PadGlyphs(bottom: "A", right: "B", left: "X", top: "Y",
                             l1: "LB", r1: "RB", l2: "LT", r2: "RT",
                             l3: "LS", r3: "RS", menu: "☰", options: "⧉",
                             dpad: "✥")
        case .nintendo:
            // Sur Nintendo, A est à droite et B en bas.
            return PadGlyphs(bottom: "B", right: "A", left: "Y", top: "X",
                             l1: "L", r1: "R", l2: "ZL", r2: "ZR",
                             l3: "L3", r3: "R3", menu: "+", options: "−",
                             dpad: "✥")
        case .generic:
            return PadGlyphs(bottom: "A", right: "B", left: "X", top: "Y",
                             l1: "L1", r1: "R1", l2: "L2", r2: "R2",
                             l3: "L3", r3: "R3", menu: "☰", options: "⧉",
                             dpad: "✥")
        }
    }
}

struct PadGlyphs: Equatable {
    let bottom: String   // bouton A / Croix
    let right: String    // bouton B / Rond
    let left: String     // bouton X / Carré
    let top: String      // bouton Y / Triangle
    let l1: String
    let r1: String
    let l2: String
    let r2: String
    let l3: String
    let r3: String
    let menu: String
    let options: String
    let dpad: String

    var confirm: String { bottom }
    var cancel: String { right }
}

struct PadInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let vendorName: String
    let productCategory: String
    let family: PadFamily
    let batteryPercent: Int?
    let charging: Bool

    var familyTitle: String { family.title }
}

// MARK: - Gestionnaire

final class ControllerManager: ObservableObject {

    @Published private(set) var pads: [PadInfo] = []
    @Published private(set) var discoveryActive = false

    let input: GameInput

    /// Reçoit les commandes de navigation (menus) et les boutons système.
    var onMenuCommand: ((MenuCommand) -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var attachedControllers: [ObjectIdentifier: GCController] = [:]
    private var lastDirection: MenuCommand?
    private var lastDirectionFire: CFTimeInterval = 0
    private var started = false

    init(input: GameInput) {
        self.input = input
    }

    // MARK: Cycle de vie

    func start() {
        guard !started else { return }
        started = true

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .GCControllerDidConnect,
                                       object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.attach(controller)
        })
        observers.append(nc.addObserver(forName: .GCControllerDidDisconnect,
                                       object: nil, queue: .main) { [weak self] note in
            guard let controller = note.object as? GCController else { return }
            self?.detach(controller)
        })

        for controller in GCController.controllers() {
            attach(controller)
        }
        startDiscovery()
    }

    func stop() {
        let nc = NotificationCenter.default
        observers.forEach { nc.removeObserver($0) }
        observers.removeAll()
        GCController.stopWirelessControllerDiscovery()
        discoveryActive = false
        started = false
    }

    func startDiscovery() {
        discoveryActive = true
        GCController.startWirelessControllerDiscovery { [weak self] in
            DispatchQueue.main.async { self?.discoveryActive = false }
        }
    }

    // MARK: Détection du constructeur

    static func detectFamily(productCategory: String?, vendorName: String?) -> PadFamily {
        let hay = ((productCategory ?? "") + " " + (vendorName ?? "")).lowercased()

        let psTokens = ["dualsense", "dualshock", "playstation", "ps5", "ps4",
                        "sony", "ps controller"]
        if psTokens.contains(where: { hay.contains($0) }) { return .playStation }

        let xboxTokens = ["xbox", "microsoft", "xinput"]
        if xboxTokens.contains(where: { hay.contains($0) }) { return .xbox }

        let ninTokens = ["switch", "joy-con", "joycon", "nintendo", "pro controller"]
        if ninTokens.contains(where: { hay.contains($0) }) { return .nintendo }

        // Certaines manettes MFi déclarent un vendorName générique : on tente
        // une dernière heuristique sur le nom commercial.
        let name = (vendorName ?? "").lowercased()
        if name.contains("backbone") || name.contains("razer") ||
            name.contains("steelseries") || name.contains("horipad") {
            return .generic
        }
        return .generic
    }

    // MARK: Attache / détache

    private func attach(_ controller: GCController) {
        let key = ObjectIdentifier(controller)
        attachedControllers[key] = controller
        if controller.playerIndex == .indexUnset {
            controller.playerIndex = .index1
        }
        installHandlers(for: controller)
        refreshPads()
    }

    private func detach(_ controller: GCController) {
        let key = ObjectIdentifier(controller)
        attachedControllers.removeValue(forKey: key)
        if let gp = controller.extendedGamepad {
            gp.valueChangedHandler = nil
        }
        controller.microGamepad?.valueChangedHandler = nil
        input.clearAll()
        refreshPads()
    }

    private func installHandlers(for controller: GCController) {
        if let gp = controller.extendedGamepad {
            gp.valueChangedHandler = { [weak self] pad, _ in
                self?.readExtended(pad)
            }
        } else if let mg = controller.microGamepad {
            mg.reportsAbsoluteDpadValues = true
            mg.valueChangedHandler = { [weak self] pad, _ in
                self?.readMicro(pad)
            }
        }

        controller.buttonMenu?.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            DispatchQueue.main.async {
                self?.fire(.menu)
            }
        }
    }

    // MARK: Lecture de l'état

    private func readExtended(_ gp: GCExtendedGamepad) {
        var buttons: Set<PadButton> = []
        if gp.buttonA.isPressed { buttons.insert(.a) }
        if gp.buttonB.isPressed { buttons.insert(.b) }
        if gp.buttonX.isPressed { buttons.insert(.x) }
        if gp.buttonY.isPressed { buttons.insert(.y) }
        if gp.dpad.up.isPressed { buttons.insert(.up) }
        if gp.dpad.down.isPressed { buttons.insert(.down) }
        if gp.dpad.left.isPressed { buttons.insert(.left) }
        if gp.dpad.right.isPressed { buttons.insert(.right) }
        if gp.leftShoulder.isPressed { buttons.insert(.l1) }
        if gp.rightShoulder.isPressed { buttons.insert(.r1) }
        if gp.leftTrigger.isPressed { buttons.insert(.l2) }
        if gp.rightTrigger.isPressed { buttons.insert(.r2) }
        if gp.leftThumbstickButton?.isPressed == true { buttons.insert(.l3) }
        if gp.rightThumbstickButton?.isPressed == true { buttons.insert(.r3) }
        if gp.buttonMenu.isPressed { buttons.insert(.menu) }
        if gp.buttonOptions?.isPressed == true { buttons.insert(.options) }

        let left = CGPoint(x: CGFloat(gp.leftThumbstick.xAxis.value),
                           y: CGFloat(gp.leftThumbstick.yAxis.value))
        let right = CGPoint(x: CGFloat(gp.rightThumbstick.xAxis.value),
                            y: CGFloat(gp.rightThumbstick.yAxis.value))
        let lt = gp.leftTrigger.value
        let rt = gp.rightTrigger.value
        let dpadX = gp.dpad.xAxis.value
        let dpadY = gp.dpad.yAxis.value
        let stickX = gp.leftThumbstick.xAxis.value
        let stickY = gp.leftThumbstick.yAxis.value

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let previous = self.input.pressed
            self.input.setGamepad(left: left, right: right, LT: lt, RT: rt,
                                  buttons: buttons)
            if buttons.contains(.a), !previous.contains(.a) { self.fire(.confirm) }
            if buttons.contains(.b), !previous.contains(.b) { self.fire(.cancel) }
            if buttons.contains(.options), !previous.contains(.options) {
                self.fire(.options)
            }
            if let dir = self.menuDirection(dpadX: dpadX, dpadY: dpadY,
                                            stickX: stickX, stickY: stickY) {
                self.fire(dir)
            }
        }
    }

    private func readMicro(_ mg: GCMicroGamepad) {
        var buttons: Set<PadButton> = []
        if mg.buttonA.isPressed { buttons.insert(.a) }
        if mg.buttonX.isPressed { buttons.insert(.x) }
        if mg.dpad.up.isPressed { buttons.insert(.up) }
        if mg.dpad.down.isPressed { buttons.insert(.down) }
        if mg.dpad.left.isPressed { buttons.insert(.left) }
        if mg.dpad.right.isPressed { buttons.insert(.right) }
        if mg.buttonMenu.isPressed { buttons.insert(.menu) }

        let left = CGPoint(x: CGFloat(mg.dpad.xAxis.value),
                           y: CGFloat(mg.dpad.yAxis.value))
        let dpadX = mg.dpad.xAxis.value
        let dpadY = mg.dpad.yAxis.value

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let previous = self.input.pressed
            self.input.setGamepad(left: left, right: .zero, LT: 0, RT: 0,
                                  buttons: buttons)
            if buttons.contains(.a), !previous.contains(.a) { self.fire(.confirm) }
            if let dir = self.menuDirection(dpadX: dpadX, dpadY: dpadY,
                                            stickX: 0, stickY: 0) {
                self.fire(dir)
            }
        }
    }

    /// Transforme un stick/dpad en direction de menu, avec répétition lente
    /// quand on maintient.
    private func menuDirection(dpadX: Float, dpadY: Float,
                               stickX: Float, stickY: Float) -> MenuCommand? {
        let x = abs(stickX) > abs(dpadX) ? stickX : dpadX
        let y = abs(stickY) > abs(dpadY) ? stickY : dpadY
        let threshold: Float = 0.55

        guard abs(x) > threshold || abs(y) > threshold else {
            lastDirection = nil
            return nil
        }

        let dir: MenuCommand
        if abs(y) >= abs(x) {
            dir = y > 0 ? .up : .down
        } else {
            dir = x > 0 ? .right : .left
        }

        let now = CACurrentMediaTime()
        if dir != lastDirection || now - lastDirectionFire > 0.38 {
            lastDirection = dir
            lastDirectionFire = now
            return dir
        }
        return nil
    }

    private func fire(_ command: MenuCommand) {
        if command == .confirm || command == .cancel { Haptics.tap() }
        onMenuCommand?(command)
    }

    // MARK: Liste des manettes

    private func refreshPads() {
        let infos: [PadInfo] = attachedControllers.values
            .map { controller in
                let family = Self.detectFamily(productCategory: controller.productCategory,
                                               vendorName: controller.vendorName)
                let vendor = controller.vendorName ?? "Manette"
                let battery = controller.battery
                let level = battery?.batteryLevel ?? -1
                let percent = level >= 0 ? Int((level * 100).rounded()) : nil
                return PadInfo(id: UUID().uuidString,
                               name: controller.productCategory ?? vendor,
                               vendorName: vendor,
                               productCategory: controller.productCategory ?? "",
                               family: family,
                               batteryPercent: percent,
                               charging: battery?.batteryState == .charging)
            }
            .sorted { $0.name < $1.name }
        pads = infos
    }

    var primaryPad: PadInfo? { pads.first }
}
