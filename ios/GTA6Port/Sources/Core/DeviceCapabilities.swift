import Foundation
import Metal
import UIKit
import Darwin

// MARK: - Puce & GPU

/// Description matérielle de l'iPhone : puce, classe de performance, GPU Metal
/// et écran. Sert au choix automatique du preset graphique et à l'affichage
/// du diagnostic (itération 2 : réglages pensés pour les puces Apple).
struct ChipInfo: Equatable {
    let machine: String            // identifiant matériel, ex. iPhone16,2
    let modelName: String          // nom commercial, ex. iPhone 15 Pro Max
    let chipName: String           // ex. A17 Pro
    /// 0 = entrée de gamme (A11–A13), 1 = milieu (A14/A15), 2 = haut (A15 Pro/A16), 3 = très haut (A17 Pro/A18).
    let tier: Int
    let maxRefreshRate: Int        // 60 ou 120 (ProMotion)
    let ramGB: Double
    let gpuFamily: String          // Apple6…Apple9
    let supportsMetal3: Bool
    let unifiedMemory: Bool
    let recommendedWorkingSetMB: Int
    let maxBufferMB: Int

    var chipLabel: String { "\(chipName) • \(gpuFamily)" }
    var proMotion: Bool { maxRefreshRate >= 120 }
}

/// Niveau thermique traduit de `ProcessInfo.ThermalState`.
enum ThermalLevel: String, Equatable {
    case nominal = "Nominal"
    case fair = "Chaud"
    case serious = "Très chaud"
    case critical = "Critique"

    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }

    /// Multiplicateur de résolution appliqué quand l'iPhone chauffe.
    var resolutionFactor: Double {
        switch self {
        case .nominal, .fair: return 1.0
        case .serious: return 0.8
        case .critical: return 0.62
        }
    }

    /// Plafond de cadence quand l'iPhone chauffe.
    var fpsCap: Int {
        switch self {
        case .nominal, .fair: return 120
        case .serious, .critical: return 30
        }
    }

    var severity: Int {
        switch self {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        }
    }
}

enum DeviceCapabilities {

    static let shared = DeviceCapabilities()

    let chip: ChipInfo

    private init() {
        let machine = Self.machineIdentifier()
        let physical = Double(ProcessInfo.processInfo.physicalMemory)
        let ramGB = physical / 1_073_741_824.0
        let spec = Self.lookup(machine: machine, ramGB: ramGB)
        let device = MTLCreateSystemDefaultDevice()
        let gpu = device.map { Self.gpuDescription($0) } ?? ("Metal indisponible", false)
        let workingSet = device.map { Int($0.recommendedMaxWorkingSetSize / 1_048_576) } ?? 0
        let maxBuffer = device.map { Int($0.maxBufferLength / 1_048_576) } ?? 0
        chip = ChipInfo(machine: machine,
                        modelName: spec.model,
                        chipName: spec.chip,
                        tier: spec.tier,
                        maxRefreshRate: spec.refresh,
                        ramGB: (ramGB * 10).rounded() / 10,
                        gpuFamily: gpu.0,
                        supportsMetal3: gpu.1,
                        unifiedMemory: device?.hasUnifiedMemory ?? true,
                        recommendedWorkingSetMB: workingSet,
                        maxBufferMB: maxBuffer)
    }

    // MARK: État courant

    var thermal: ThermalLevel {
        ThermalLevel(ProcessInfo.processInfo.thermalState)
    }

    var lowPowerMode: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Mémoire encore disponible pour le processus (octets), via `task_vm_info`.
    static func availableMemoryBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS, info.limit > info.phys_footprint else { return 0 }
        return UInt64(info.limit - info.phys_footprint)
    }

    var availableMemoryMB: Int {
        Int(Self.availableMemoryBytes() / 1_048_576)
    }

    // MARK: Détection

    static func machineIdentifier() -> String {
        var systemInfo = utsname()
        _ = uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let id = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(String(UnicodeScalar(UInt8(value))))
        }
        return id.isEmpty ? "iPhone" : id
    }

    private static func gpuDescription(_ device: MTLDevice) -> (String, Bool) {
        var family = "Metal"
        if #available(iOS 17.0, *), device.supportsFamily(.apple9) {
            family = "Apple9"
        } else if device.supportsFamily(.apple8) {
            family = "Apple8"
        } else if device.supportsFamily(.apple7) {
            family = "Apple7"
        } else if device.supportsFamily(.apple6) {
            family = "Apple6"
        } else if device.supportsFamily(.apple5) {
            family = "Apple5"
        } else if device.supportsFamily(.mac2) {
            family = "Mac2"
        }
        return (family, device.supportsFamily(.metal3))
    }

    private struct Spec {
        let model: String
        let chip: String
        let tier: Int
        let refresh: Int
    }

    /// Table des iPhone compatibles iOS 16+ (lancement 2026).
    private static let known: [String: (String, String, Int, Int)] = [
        "iPhone10,1": ("iPhone 8", "A11 Bionic", 0, 60),
        "iPhone10,4": ("iPhone 8", "A11 Bionic", 0, 60),
        "iPhone10,2": ("iPhone 8 Plus", "A11 Bionic", 0, 60),
        "iPhone10,5": ("iPhone 8 Plus", "A11 Bionic", 0, 60),
        "iPhone10,3": ("iPhone X", "A11 Bionic", 0, 60),
        "iPhone10,6": ("iPhone X", "A11 Bionic", 0, 60),
        "iPhone11,2": ("iPhone XS", "A12 Bionic", 0, 60),
        "iPhone11,4": ("iPhone XS Max", "A12 Bionic", 0, 60),
        "iPhone11,6": ("iPhone XS Max", "A12 Bionic", 0, 60),
        "iPhone11,8": ("iPhone XR", "A12 Bionic", 0, 60),
        "iPhone12,1": ("iPhone 11", "A13 Bionic", 0, 60),
        "iPhone12,3": ("iPhone 11 Pro", "A13 Bionic", 0, 60),
        "iPhone12,5": ("iPhone 11 Pro Max", "A13 Bionic", 0, 60),
        "iPhone12,8": ("iPhone SE (2e gén.)", "A13 Bionic", 0, 60),
        "iPhone13,1": ("iPhone 12 mini", "A14 Bionic", 1, 60),
        "iPhone13,2": ("iPhone 12", "A14 Bionic", 1, 60),
        "iPhone13,3": ("iPhone 12 Pro", "A14 Bionic", 1, 60),
        "iPhone13,4": ("iPhone 12 Pro Max", "A14 Bionic", 1, 60),
        "iPhone14,4": ("iPhone 13 mini", "A15 Bionic", 1, 60),
        "iPhone14,5": ("iPhone 13", "A15 Bionic", 1, 60),
        "iPhone14,2": ("iPhone 13 Pro", "A15 Bionic (GPU 5 cœurs)", 2, 120),
        "iPhone14,3": ("iPhone 13 Pro Max", "A15 Bionic (GPU 5 cœurs)", 2, 120),
        "iPhone14,6": ("iPhone SE (3e gén.)", "A15 Bionic", 1, 60),
        "iPhone14,7": ("iPhone 14", "A15 Bionic", 1, 60),
        "iPhone14,8": ("iPhone 14 Plus", "A15 Bionic", 1, 60),
        "iPhone15,2": ("iPhone 14 Pro", "A16 Bionic", 2, 120),
        "iPhone15,3": ("iPhone 14 Pro Max", "A16 Bionic", 2, 120),
        "iPhone15,4": ("iPhone 15", "A16 Bionic", 2, 60),
        "iPhone15,5": ("iPhone 15 Plus", "A16 Bionic", 2, 60),
        "iPhone16,1": ("iPhone 15 Pro", "A17 Pro", 3, 120),
        "iPhone16,2": ("iPhone 15 Pro Max", "A17 Pro", 3, 120),
        "iPhone17,1": ("iPhone 16 Pro", "A18 Pro", 3, 120),
        "iPhone17,2": ("iPhone 16 Pro Max", "A18 Pro", 3, 120),
        "iPhone17,3": ("iPhone 16", "A18", 3, 60),
        "iPhone17,4": ("iPhone 16 Plus", "A18", 3, 60),
        "iPhone17,5": ("iPhone 16e", "A18", 3, 60)
    ]

    /// Repli pour les modèles plus récents : numéro de génération + RAM.
    private static func lookup(machine: String, ramGB: Double) -> Spec {
        if let hit = known[machine] {
            return Spec(model: hit.0, chip: hit.1, tier: hit.2, refresh: hit.3)
        }
        let major = Int(machine.split(separator: ",").first?
            .replacingOccurrences(of: "iPhone", with: "") ?? "") ?? 0
        let tier: Int
        let chip: String
        let refresh: Int
        switch major {
        case ..<13:
            tier = 0; chip = "Apple A (ancien)"; refresh = 60
        case 13...14:
            tier = 1; chip = "Apple A14/A15"; refresh = 60
        case 15:
            tier = 2; chip = "Apple A16"; refresh = ramGB >= 6 ? 120 : 60
        default:
            tier = 3; chip = "Apple A17 Pro ou plus récent"; refresh = ramGB >= 8 ? 120 : 60
        }
        return Spec(model: machine, chip: chip, tier: tier, refresh: refresh)
    }
}

// MARK: - Mise en forme

enum Format {
    static func bytes(_ value: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useGB, .useMB, .useKB]
        return f.string(fromByteCount: value)
    }

    static func memoryMB(_ mb: Int) -> String {
        if mb >= 1024 {
            return String(format: "%.1f Go", Double(mb) / 1024.0)
        }
        return "\(mb) Mo"
    }
}
