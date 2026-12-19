import Foundation
import Metal
import CryptoKit

/// Rapport de recompilation des shaders pour l'iPhone (écrit dans
/// Application Support/GTA6Port/ShaderCache, relu au lancement).
struct ShaderCompileReport: Codable, Equatable {
    var schema: Int
    var compiledAt: String
    var deviceName: String
    var chipName: String
    var gpuFamily: String
    var supportsMetal3: Bool
    var sourceSHA256: String
    var fastMath: Bool
    var pipelines: [String]
    var binaryArchiveWritten: Bool
    var cacheBytes: Int64
    var durationMs: Int
    var shadersArchiveBytes: Int64?
    var note: String

    /// Ex. « 3 pipelines • 412 ms ».
    var shortSummary: String {
        "\(pipelines.count) pipelines • \(durationMs) ms"
    }
}

enum ShaderForgeError: LocalizedError {
    case noDevice
    case library(String)
    case function(String)
    case pipeline(String)

    var errorDescription: String? {
        switch self {
        case .noDevice:       return "Aucun GPU Metal disponible sur cet appareil."
        case .library(let m): return "Bibliothèque Metal : \(m)"
        case .function(let m): return "Fonction Metal introuvable : \(m)"
        case .pipeline(let m): return "Pipeline Metal : \(m)"
        }
    }
}

/// « Recompilation des shaders pour iPhone » exécutée après l'import du ZIP.
///
/// Étape réelle et propre à l'appareil :
/// 1. compile sur l'iPhone la bibliothèque Metal équivalente au runtime ;
/// 2. précompile les pipelines `scene_vertex`/`scene_fragment` pour les
///    cadences MSAA 1×, 2× et 4× en bgra8Unorm ;
/// 3. sérialise le tout dans un cache binaire Metal (`MTLBinaryArchive`,
///    `shaders_ios.metallib`) indexé par puce/GPU.
///
/// Honnêteté : les shaders Xbox (DXIL/SC) contenus dans `shaders.rpf` ne sont
/// pas exécutables sur Metal. Cette étape précompile les équivalents Metal
/// utilisés par le portage ; elle ne convertit pas le bytecode Xbox.
enum ShaderForge {

    static let schemaVersion = 1

    /// Source Metal identique à `Sources/Game/Shaders.metal`.
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct SceneVertex {
        float3 position;
        float4 color;
    };

    struct RasterizerData {
        float4 position [[position]];
        float4 color;
    };

    vertex RasterizerData scene_vertex(uint vid [[vertex_id]],
                                       constant SceneVertex *vertices [[buffer(0)]]) {
        RasterizerData out;
        SceneVertex v = vertices[vid];
        out.position = float4(v.position.xy, 0.0, 1.0);
        out.color = v.color;
        return out;
    }

    fragment float4 scene_fragment(RasterizerData in [[stage_in]]) {
        return in.color;
    }
    """

    static var sourceSHA256: String {
        SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("GTA6Port/ShaderCache", isDirectory: true)
    }

    static var reportURL: URL {
        cacheDirectory.appendingPathComponent("shaders_ios_report.json")
    }

    static var archiveURL: URL {
        cacheDirectory.appendingPathComponent("shaders_ios.metallib")
    }

    static func loadReport() -> ShaderCompileReport? {
        guard let data = try? Data(contentsOf: reportURL),
              let report = try? JSONDecoder().decode(ShaderCompileReport.self, from: data) else {
            return nil
        }
        return report
    }

    /// Vrai si le rapport correspond à la puce et à la source actuelles.
    static func reportIsCurrent(_ report: ShaderCompileReport?) -> Bool {
        guard let report else { return false }
        let chip = DeviceCapabilities.shared.chip
        return report.sourceSHA256 == sourceSHA256
            && report.chipName == chip.chipName
            && report.gpuFamily == chip.gpuFamily
    }

    static func removeArtifacts() {
        try? FileManager.default.removeItem(at: cacheDirectory)
    }

    // MARK: Compilation sur l'appareil

    /// Compile la bibliothèque + les pipelines et écrit le cache binaire.
    /// Synchrone (à appeler depuis une tâche de fond) ; `progress` est appelé
    /// sur le thread courant avec une progression 0…1 et un libellé.
    static func compile(shadersArchiveURL: URL?,
                        progress: (Double, String) -> Void) -> Result<ShaderCompileReport, ShaderForgeError> {
        let started = Date()
        let chip = DeviceCapabilities.shared.chip
        guard let device = MTLCreateSystemDefaultDevice() else {
            return .failure(.noDevice)
        }

        progress(0.06, "Compilation de la bibliothèque Metal pour \(chip.chipName)…")
        let options = MTLCompileOptions()
        options.fastMathEnabled = true
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: source, options: options)
        } catch {
            return .failure(.library(error.localizedDescription))
        }
        guard let vertexFn = library.makeFunction(name: "scene_vertex") else {
            return .failure(.function("scene_vertex"))
        }
        guard let fragmentFn = library.makeFunction(name: "scene_fragment") else {
            return .failure(.function("scene_fragment"))
        }

        progress(0.28, "Précompilation des pipelines MSAA 1×/2×/4×…")
        var descriptors: [MTLRenderPipelineDescriptor] = []
        var names: [String] = []
        for samples in [1, 2, 4] {
            guard device.supportsTextureSampleCount(samples) else { continue }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = vertexFn
            d.fragmentFunction = fragmentFn
            d.rasterSampleCount = samples
            let att = d.colorAttachments[0]!
            att.pixelFormat = .bgra8Unorm
            att.isBlendingEnabled = true
            att.rgbBlendOperation = .add
            att.alphaBlendOperation = .add
            att.sourceRGBBlendFactor = .sourceAlpha
            att.destinationRGBBlendFactor = .oneMinusSourceAlpha
            att.sourceAlphaBlendFactor = .one
            att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            descriptors.append(d)
            names.append("scene • bgra8Unorm • MSAA \(samples)×")
        }
        guard !descriptors.isEmpty else {
            return .failure(.pipeline("aucun format MSAA pris en charge"))
        }

        for (index, descriptor) in descriptors.enumerated() {
            do {
                _ = try device.makeRenderPipelineState(descriptor: descriptor)
            } catch {
                return .failure(.pipeline("\(names[index]) : \(error.localizedDescription)"))
            }
            let fraction = 0.30 + 0.48 * Double(index + 1) / Double(descriptors.count)
            progress(fraction, "Pipeline \(names[index]) compilé…")
        }

        progress(0.84, "Écriture du cache binaire Metal…")
        var archiveWritten = false
        var cacheBytes: Int64 = 0
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            if fm.fileExists(atPath: archiveURL.path) {
                try? fm.removeItem(at: archiveURL)
            }
            let archiveDescriptor = MTLBinaryArchiveDescriptor()
            if let archive = device.makeBinaryArchive(descriptor: archiveDescriptor) {
                for descriptor in descriptors {
                    try archive.addRenderPipelineFunctions(with: descriptor)
                }
                try archive.serialize(to: archiveURL)
                archiveWritten = true
                if let attrs = try? fm.attributesOfItem(atPath: archiveURL.path),
                   let size = attrs[.size] as? NSNumber {
                    cacheBytes = size.int64Value
                }
            }
        } catch {
            // Non bloquant : les pipelines sont déjà compilés en mémoire.
            archiveWritten = false
        }

        let shadersBytes = shadersArchiveURL.flatMap { url -> Int64? in
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = attrs[.size] as? NSNumber else { return nil }
            return size.int64Value
        }

        let report = ShaderCompileReport(
            schema: schemaVersion,
            compiledAt: ISO8601DateFormatter().string(from: Date()),
            deviceName: device.name,
            chipName: chip.chipName,
            gpuFamily: chip.gpuFamily,
            supportsMetal3: chip.supportsMetal3,
            sourceSHA256: sourceSHA256,
            fastMath: true,
            pipelines: names,
            binaryArchiveWritten: archiveWritten,
            cacheBytes: cacheBytes,
            durationMs: Int(Date().timeIntervalSince(started) * 1000),
            shadersArchiveBytes: shadersBytes,
            note: "Shaders Metal précompilés pour cet iPhone. Les shaders Xbox (DXIL/SC) de shaders.rpf ne sont pas exécutables sur Metal : le portage utilise ses propres shaders Metal."
        )

        do {
            try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(report)
            try data.write(to: reportURL, options: .atomic)
        } catch {
            return .failure(.library("écriture du rapport : \(error.localizedDescription)"))
        }

        progress(1.0, "Shaders Metal prêts pour \(chip.chipName)")
        return .success(report)
    }
}
