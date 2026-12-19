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
}

struct GraphicsPresetFile: Codable {
    var version: Int
    var defaultPreset: String
    var presets: [GraphicsPreset]
}

/// Charge `iphone_graphics.json` (embarqué) et mémorise le choix de l'utilisateur.
final class SettingsStore: ObservableObject {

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
        selectedPresetID = d.string(forKey: Keys.preset) ?? catalog.defaultPreset
        touchControlsVisible = d.object(forKey: Keys.touch) as? Bool ?? true
        touchOpacity = d.object(forKey: Keys.touchOpacity) as? Double ?? 0.85
        showHUD = d.object(forKey: Keys.hud) as? Bool ?? true
        hapticsEnabled = d.object(forKey: Keys.haptics) as? Bool ?? true
        invertCameraY = d.object(forKey: Keys.invertY) as? Bool ?? false
        stickSensitivity = d.object(forKey: Keys.sensitivity) as? Double ?? 1.0
    }

    var preset: GraphicsPreset {
        catalog.presets.first { $0.id == selectedPresetID }
            ?? catalog.presets.first
            ?? GraphicsPreset(id: "fallback", name: "Équilibré", summary: "",
                              resolutionScale: 0.75, textureQuality: "Moyen",
                              shadowQuality: "Moyen", drawDistanceMeters: 900,
                              pedDensity: 0.5, trafficDensity: 0.5,
                              targetFPS: 30, msaa: 0, motionBlur: false,
                              reflections: "Moyen", recommendedDevice: "Tous")
    }

    private static func loadCatalog() -> GraphicsPresetFile {
        guard let url = Bundle.main.url(forResource: "iphone_graphics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(GraphicsPresetFile.self, from: data)
        else {
            return GraphicsPresetFile(version: 1, defaultPreset: "balanced", presets: [])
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
