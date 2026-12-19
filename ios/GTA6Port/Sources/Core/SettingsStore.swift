import Foundation
import Combine
import UIKit

// MARK: - Presets graphiques iPhone

struct GraphicsPreset: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var summary: String
    var resolutionScale: Double
    var textureQuality: String
    var shadowQuality: String
    var drawDistanceMeters: Int
    var pedDensity: Double
    var trafficDensity: Double
    var targetFPS: Int
    var msaa: Int
    var motionBlur: Bool
    var reflections: String
    var recommendedDevice: String
    /// Classe de puce conseillée : 0 entrée (A11–A13), 1 milieu (A14/A15),
    /// 2 haut (A15 Pro/A16), 3 très haut (A17 Pro/A18).
    var tier: Int?
    /// Cadence utilisée sur écran 120 Hz (ProMotion) quand la thermie est nominale.
    var proMotionFPS: Int?
    /// Budget mémoire indicatif du preset (Mo).
    var memoryBudgetMB: Int?
}

struct GraphicsPresetFile: Codable {
    var version: Int
    var defaultPreset: String
    var presets: [GraphicsPreset]
}

/// Charge `iphone_graphics.json` (embarqué) et mémorise le choix de l'utilisateur.
/// Le mode « auto » (défaut) choisit le preset adapté à la puce de l'iPhone.
final class SettingsStore: ObservableObject {

    static let autoID = "auto"

    @Published var selectedPresetID: String {
        didSet { defaults.set(selectedPresetID, forKey: Keys.preset) }
    }
    @Published var touchControlsVisible: Bool {
        didSet { defaults.set(touchControlsVisible, forKey: Keys.touch) }
    }
    @Published var touchOpacity: Double {
        didSet { defaults.set(touchOpacity, forKey: Keys.touchOpacity) }
    }
    @Published var showHUD: Bool {
        didSet { defaults.set(showHUD, forKey: Keys.hud) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) }
    }
    @Published var invertCameraY: Bool {
        didSet { defaults.set(invertCameraY, forKey: Keys.invertY) }
    }
    @Published var stickSensitivity: Double {
        didSet { defaults.set(stickSensitivity, forKey: Keys.sensitivity) }
    }

    let catalog: GraphicsPresetFile
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let preset      = "gta6.preset"
        static let touch       = "gta6.touchControls"
        static let touchOpacity = "gta6.touchOpacity"
        static let hud         = "gta6.hud"
        static let haptics     = "gta6.haptics"
        static let invertY     = "gta6.invertCameraY"
        static let sensitivity = "gta6.stickSensitivity"
    }

    init() {
        catalog = Self.loadCatalog()
        let d = UserDefaults.standard
        let stored = d.string(forKey: Keys.preset) ?? catalog.defaultPreset
        if stored == Self.autoID || catalog.presets.contains(where: { $0.id == stored }) {
            selectedPresetID = stored
        } else {
            selectedPresetID = catalog.defaultPreset
        }
        touchControlsVisible = d.object(forKey: Keys.touch) as? Bool ?? true
        touchOpacity = d.object(forKey: Keys.touchOpacity) as? Double ?? 0.85
        showHUD = d.object(forKey: Keys.hud) as? Bool ?? true
        hapticsEnabled = d.object(forKey: Keys.haptics) as? Bool ?? true
        invertCameraY = d.object(forKey: Keys.invertY) as? Bool ?? false
        stickSensitivity = d.object(forKey: Keys.sensitivity) as? Double ?? 1.0
    }

    /// Vrai si l'utilisateur a laissé le choix automatique par puce.
    var isAutomaticPreset: Bool { selectedPresetID == Self.autoID }

    /// Preset conseillé pour une classe de puce donnée.
    func recommendedPresetID(forTier tier: Int) -> String {
        if let exact = catalog.presets.first(where: { ($0.tier ?? 0) == tier && $0.id != "ultra_low" }) {
            return exact.id
        }
        let clamped = min(max(tier, 0), 3)
        return catalog.presets
            .filter { $0.id != "ultra_low" }
            .min { abs(($0.tier ?? 0) - clamped) < abs(($1.tier ?? 0) - clamped) }?
            .id ?? "balanced"
    }

    var automaticPreset: GraphicsPreset {
        let id = recommendedPresetID(forTier: DeviceCapabilities.shared.chip.tier)
        return catalog.presets.first { $0.id == id } ?? fallbackPreset
    }

    /// Preset effectif (résout « auto » selon la puce détectée).
    var preset: GraphicsPreset {
        if isAutomaticPreset { return automaticPreset }
        return catalog.presets.first { $0.id == selectedPresetID } ?? automaticPreset
    }

    private var fallbackPreset: GraphicsPreset {
        GraphicsPreset(id: "fallback", name: "Équilibré", summary: "",
                       resolutionScale: 0.75, textureQuality: "Moyenne",
                       shadowQuality: "Moyen", drawDistanceMeters: 900,
                       pedDensity: 0.5, trafficDensity: 0.5,
                       targetFPS: 30, msaa: 0, motionBlur: false,
                       reflections: "Moyen", recommendedDevice: "Tous",
                       tier: 1, proMotionFPS: 30, memoryBudgetMB: 512)
    }

    private static func loadCatalog() -> GraphicsPresetFile {
        guard let url = Bundle.main.url(forResource: "iphone_graphics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(GraphicsPresetFile.self, from: data)
        else {
            return GraphicsPresetFile(version: 2, defaultPreset: "auto", presets: [])
        }
        return file
    }
}

// MARK: - Haptique

enum Haptics {
    private static var enabled: Bool {
        (UserDefaults.standard.object(forKey: "gta6.haptics") as? Bool) ?? true
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func select() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func press() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
    }
}
