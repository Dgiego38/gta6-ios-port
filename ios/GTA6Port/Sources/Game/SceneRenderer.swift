import Foundation
import Metal
import MetalKit
import simd
import QuartzCore
import Combine
import UIKit

/// Sommet du pipeline Metal (doit correspondre à `SceneVertex` dans Shaders.metal).
struct SceneVertex {
    var position: SIMD3<Float>
    var color: SIMD4<Float>
}

struct RenderStats: Equatable {
    var fps: Double = 0
    var triangles: Int = 0
    var vertices: Int = 0
    var drawCalls: Int = 0
    var targetFPS: Int = 60
    var resolutionScale: Double = 1
    var sampleCount: Int = 1
    var thermal: String = "Nominal"
    var memoryRelief: Bool = false
}

/// Réglage effectif du rendu, calculé à partir du preset, de la puce et de la
/// thermie de l'iPhone (itération 2 : réglage Metal adapté au matériel).
struct RenderTuning: Equatable {
    var targetFPS: Int
    var resolutionScale: Double
    var sampleCount: Int
    var thermal: ThermalLevel
    var memoryRelief: Bool
}

/// Rendu « bootstrap » : une scène 3D de ville au crépuscule (skyline néon,
/// route, soleil), projetée sur CPU puis dessinée via un pipeline Metal.
///
/// Objectif V1 : prouver la chaîne Metal + les entrées (sticks, boutons) en
/// attendant le vrai runtime de monde (voir docs/ROADMAP.md).
final class SceneRenderer: NSObject, MTKViewDelegate {

    // MARK: Dépendances

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let input: GameInput
    private let settings: SettingsStore
    private var pipeline: MTLRenderPipelineState?
    private weak var mtkView: MTKView?
    private var cancellables = Set<AnyCancellable>()
    private var memoryRelief = false

    /// Callback (throttlé) pour le HUD.
    var onStats: ((RenderStats) -> Void)?
    /// Callback quand X est pressé (change la palette néon).
    var onPaletteChange: (() -> Void)?

    // MARK: Caméra / monde

    private var aspect: Float = 1
    private var camPos = SIMD3<Float>(0, 1.7, -14)
    private var yaw: Float = 0
    private var bob: Float = 0
    private var time: Float = 0
    private var paletteIndex = 0
    private var wasXPressed = false

    private var buildings: [Building] = []
    private var quads: [Quad] = []

    // MARK: Stats

    private var lastFrameTime: CFTimeInterval = 0
    private var fpsSmoothed: Double = 0
    private var framesSincePublish = 0
    private var lastPublish: CFTimeInterval = 0
    private var lastStats = RenderStats()

    private let zMin: Float = 0
    private let zMax: Float = 2400
    private let fogFar: Float = 340

    // MARK: Types internes

    private struct Building {
        var x: Float
        var z: Float
        var width: Float
        var depth: Float
        var height: Float
        var color: SIMD4<Float>
    }

    private struct Quad {
        var depth: Float
        var points: [SIMD2<Float>]   // 4 points NDC (éventuellement découpés)
        var color: SIMD4<Float>
    }

    private struct Palettes {
        static let buildingColors: [[SIMD4<Float>]] = [
            // Coucher de soleil « Vice City »
            [SIMD4(0.98, 0.36, 0.52, 1), SIMD4(0.55, 0.30, 0.72, 1),
             SIMD4(0.20, 0.60, 0.86, 1), SIMD4(0.95, 0.62, 0.30, 1),
             SIMD4(0.30, 0.26, 0.48, 1)],
            // Nuit cyan / magenta
            [SIMD4(0.10, 0.85, 0.95, 1), SIMD4(0.95, 0.20, 0.75, 1),
             SIMD4(0.30, 0.30, 0.95, 1), SIMD4(0.55, 0.95, 0.80, 1),
             SIMD4(0.16, 0.18, 0.36, 1)],
            // Or / ambre
            [SIMD4(1.00, 0.72, 0.25, 1), SIMD4(0.95, 0.42, 0.20, 1),
             SIMD4(0.60, 0.25, 0.40, 1), SIMD4(0.90, 0.85, 0.55, 1),
             SIMD4(0.30, 0.20, 0.22, 1)]
        ]

        static let skies: [(top: SIMD4<Float>, mid: SIMD4<Float>, horizon: SIMD4<Float>, sun: SIMD4<Float>)] = [
            (SIMD4(0.05, 0.04, 0.14, 1), SIMD4(0.36, 0.12, 0.36, 1), SIMD4(1.00, 0.45, 0.35, 1), SIMD4(1.00, 0.85, 0.45, 1)),
            (SIMD4(0.02, 0.04, 0.10, 1), SIMD4(0.06, 0.14, 0.34, 1), SIMD4(0.25, 0.60, 0.85, 1), SIMD4(0.85, 0.95, 1.00, 1)),
            (SIMD4(0.06, 0.03, 0.03, 1), SIMD4(0.36, 0.16, 0.06, 1), SIMD4(1.00, 0.70, 0.25, 1), SIMD4(1.00, 0.95, 0.70, 1))
        ]
    }

    // MARK: Init

    init(device: MTLDevice, input: GameInput, settings: SettingsStore) {
        self.device = device
        self.commandQueue = device.makeCommandQueue()!
        self.input = input
        self.settings = settings
        super.init()
        generateWorld()
        observeEnvironment()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func observeEnvironment() {
        // Changement de preset (auto ou manuel) → on réaccorde le rendu.
        settings.$selectedPresetID
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshTuning() }
            .store(in: &cancellables)

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(environmentDidChange),
                       name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        nc.addObserver(self, selector: #selector(environmentDidChange),
                       name: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(memoryWarning),
                       name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    @objc private func environmentDidChange() {
        DispatchQueue.main.async { [weak self] in self?.refreshTuning() }
    }

    @objc private func memoryWarning() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.memoryRelief = true
            self.refreshTuning()
        }
    }

    // MARK: Réglage matériel (puce + thermie + preset)

    /// Calcule la cadence, l'échelle de résolution et le MSAA effectifs.
    func currentTuning() -> RenderTuning {
        let preset = settings.preset
        let chip = DeviceCapabilities.shared.chip
        let thermal = DeviceCapabilities.shared.thermal
        let lowPower = DeviceCapabilities.shared.lowPowerMode

        var fps = preset.targetFPS > 0 ? preset.targetFPS : 60
        if chip.maxRefreshRate >= 120, let pm = preset.proMotionFPS, pm > fps,
           thermal == .nominal, !lowPower {
            fps = pm
        }
        if lowPower { fps = min(fps, 30) }
        fps = min(fps, thermal.fpsCap)

        var scale = preset.resolutionScale * thermal.resolutionFactor
        if memoryRelief { scale *= 0.75; fps = min(fps, 30) }
        scale = min(max(scale, 0.25), 1.0)

        var samples = preset.msaa >= 4 ? 4 : (preset.msaa >= 2 ? 2 : 1)
        if memoryRelief || thermal.severity >= 2 { samples = 1 }
        while samples > 1 && !device.supportsTextureSampleCount(samples) {
            samples /= 2
        }
        return RenderTuning(targetFPS: max(1, fps),
                            resolutionScale: scale,
                            sampleCount: samples,
                            thermal: thermal,
                            memoryRelief: memoryRelief)
    }

    func refreshTuning() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.refreshTuning() }
            return
        }
        guard let view = mtkView else { return }
        applyTuning(to: view)
    }

    /// Applique le réglage effectif à la vue Metal (cadence, résolution, MSAA).
    func applyTuning(to view: MTKView) {
        let tuning = currentTuning()
        if view.preferredFramesPerSecond != tuning.targetFPS {
            view.preferredFramesPerSecond = tuning.targetFPS
        }
        if let tuned = view as? TunedMTKView,
           abs(tuned.resolutionScale - CGFloat(tuning.resolutionScale)) > 0.001 {
            tuned.resolutionScale = CGFloat(tuning.resolutionScale)
        }
        if view.sampleCount != tuning.sampleCount {
            view.sampleCount = tuning.sampleCount
            makePipeline(for: view)
        }
        lastStats.targetFPS = tuning.targetFPS
        lastStats.resolutionScale = tuning.resolutionScale
        lastStats.sampleCount = tuning.sampleCount
        lastStats.thermal = tuning.thermal.rawValue
        lastStats.memoryRelief = tuning.memoryRelief
    }

    func configure(_ view: MTKView) {
        mtkView = view
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.clearColor = MTLClearColor(red: 0.04, green: 0.04, blue: 0.09, alpha: 1)
        applyTuning(to: view)
    }

    private func makePipeline(for view: MTKView) {
        guard let library = device.makeDefaultLibrary(),
              let vertexFn = library.makeFunction(name: "scene_vertex"),
              let fragmentFn = library.makeFunction(name: "scene_fragment") else {
            return
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFn
        descriptor.fragmentFunction = fragmentFn
        descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
        descriptor.rasterSampleCount = max(1, view.sampleCount)

        let attachment = descriptor.colorAttachments[0]!
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .sourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        pipeline = try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    // MARK: Monde

    private func generateWorld() {
        // Générateur déterministe (LCG) pour un décor stable entre les lancements.
        var seed: UInt32 = 0x1A2B3C4D
        func next() -> Float {
            seed = seed &* 1664525 &+ 1013904223
            return Float(seed >> 8) / Float(0xFFFFFF)
        }

        for i in 0..<170 {
            let side: Float = (i % 2 == 0) ? -1 : 1
            let z = 8 + Float(i) * 14 + next() * 6
            let distanceFromRoad = 9 + next() * 14
            let x = side * distanceFromRoad
            let width = 5 + next() * 7
            let depth = 7 + next() * 8
            let t = Double(z - 600) / 420.0
            let downtown = Float(exp(-t * t))
            let height = 7 + next() * 18 + downtown * (18 + next() * 34)

            let palette = Palettes.buildingColors[0]
            let base = palette[Int(next() * Float(palette.count)) % palette.count]
            let shade = 0.62 + next() * 0.38
            let color = SIMD4<Float>(base.x * shade, base.y * shade, base.z * shade, 1)

            buildings.append(Building(x: x, z: z, width: width, depth: depth,
                                      height: height, color: color))
        }
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        aspect = Float(size.width / max(size.height, 1))
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt: Float
        if lastFrameTime == 0 {
            dt = 1.0 / 60.0
        } else {
            dt = Float(min(0.1, max(0.001, now - lastFrameTime)))
        }
        lastFrameTime = now

        update(dt: dt)
        buildGeometry()
        render(view: view)
        publishStats(now: now, dt: dt)
    }

    // MARK: Simulation

    private func update(dt: Float) {
        time += dt
        let left = input.leftStick
        let right = input.rightStick
        let sensitivity = Float(settings.stickSensitivity)

        yaw -= Float(right.x) * 2.1 * sensitivity * dt

        let forward = SIMD3<Float>(sin(yaw), 0, cos(yaw))
        let rightVec = SIMD3<Float>(cos(yaw), 0, -sin(yaw))

        var move = forward * Float(left.y) + rightVec * Float(left.x)
        let magnitude = simd_length(SIMD2<Float>(move.x, move.z))
        if magnitude > 1 {
            move = simd_normalize(move)
        }

        let boost = input.isDown(.a) || input.isDown(.l2) || input.gamepadRT > 0.25
        let brake = input.isDown(.b) || input.isDown(.r2)
        var speed: Float = boost ? 34 : 16
        if brake { speed = 0 }
        if magnitude < 0.05 { speed = 0 }

        camPos += move * speed * dt
        camPos.x = min(max(camPos.x, -7.5), 7.5)
        if camPos.z < -14 { camPos.z = -14 }
        if camPos.z > zMax - 60 { camPos.z = -14 }

        // Léger balancement de caméra pour donner vie au déplacement.
        bob += dt * (speed > 0 ? 7.5 : 1.2)
        let bobOffset = sin(bob) * (speed > 0 ? 0.035 : 0.01)

        // Palette néon : bouton X (ou Carré) → changement de palette.
        let xPressed = input.isDown(.x)
        if xPressed && !wasXPressed {
            paletteIndex = (paletteIndex + 1) % Palettes.buildingColors.count
            onPaletteChange?()
            for index in buildings.indices {
                let palette = Palettes.buildingColors[paletteIndex]
                let seedIndex = Int(abs(buildings[index].z * 7.13)) % palette.count
                let base = palette[seedIndex]
                let shade = 0.62 + 0.38 * abs(sin(buildings[index].x * 0.77))
                buildings[index].color = SIMD4<Float>(base.x * shade,
                                                      base.y * shade,
                                                      base.z * shade, 1)
            }
        }
        wasXPressed = xPressed

        // (camPos.y est modifié seulement pour le rendu via bobOffset)
        self.bobOffset = magnitude > 0.05 ? bobOffset : 0
    }

    private var bobOffset: Float = 0

    // MARK: Projection

    private func project(_ p: SIMD3<Float>) -> (ndc: SIMD2<Float>, depth: Float)? {
        let origin = SIMD3<Float>(camPos.x, camPos.y + bobOffset, camPos.z)
        let d = p - origin
        let forward = SIMD3<Float>(sin(yaw), 0, cos(yaw))
        let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
        let depth = simd_dot(d, forward)
        guard depth > 0.25 else { return nil }
        let x = simd_dot(d, right)
        let y = d.y
        let fy: Float = 1.28
        let fx = fy / max(aspect, 0.25)
        return (SIMD2<Float>(x / depth * fx, y / depth * fy), depth)
    }

    private func foggedColor(_ c: SIMD4<Float>, depth: Float) -> SIMD4<Float> {
        let t = min(max(depth / fogFar, 0), 1)
        let fog = Palettes.skies[paletteIndex].horizon
        let k = t * t
        return SIMD4<Float>(c.x * (1 - k) + fog.x * k,
                            c.y * (1 - k) + fog.y * k,
                            c.z * (1 - k) + fog.z * k, 1)
    }

    private func addWorldQuad(_ a: SIMD3<Float>, _ b: SIMD3<Float>,
                              _ c: SIMD3<Float>, _ d: SIMD3<Float>,
                              color: SIMD4<Float>, fog: Bool = true) {
        guard let pa = project(a), let pb = project(b),
              let pc = project(c), let pd = project(d) else { return }
        let avgDepth = (pa.depth + pb.depth + pc.depth + pd.depth) / 4
        let finalColor = fog ? foggedColor(color, depth: avgDepth) : color
        quads.append(Quad(depth: avgDepth,
                          points: [pa.ndc, pb.ndc, pc.ndc, pd.ndc],
                          color: finalColor))
    }

    private func addScreenQuad(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float,
                               color: SIMD4<Float>) {
        quads.append(Quad(depth: -1_000_000,
                          points: [SIMD2(x0, y0), SIMD2(x1, y0),
                                   SIMD2(x1, y1), SIMD2(x0, y1)],
                          color: color))
    }

    // MARK: Construction de la géométrie

    private func buildGeometry() {
        quads.removeAll(keepingCapacity: true)
        let sky = Palettes.skies[paletteIndex]

        // --- Ciel en bandes (espace écran, dessiné en premier) -------------
        addScreenQuad(-1, 0.18, 1, 1.01, color: sky.top)
        addScreenQuad(-1, 0.02, 1, 0.20, color: SIMD4<Float>(
            (sky.top.x + sky.mid.x) * 0.5, (sky.top.y + sky.mid.y) * 0.5,
            (sky.top.z + sky.mid.z) * 0.5, 1))
        addScreenQuad(-1, -0.10, 1, 0.04, color: sky.mid)
        addScreenQuad(-1, -0.22, 1, -0.08, color: SIMD4<Float>(
            (sky.mid.x + sky.horizon.x) * 0.5, (sky.mid.y + sky.horizon.y) * 0.5,
            (sky.mid.z + sky.horizon.z) * 0.5, 1))
        addScreenQuad(-1, -1.01, 1, -0.20, color: SIMD4<Float>(
            sky.horizon.x * 0.16, sky.horizon.y * 0.12, sky.horizon.z * 0.20, 1))

        // --- Soleil (octogone) lié à la direction du regard ----------------
        let sunAngle: Float = 0.55
        let relative = sunAngle - yaw
        let sunX = sin(relative) * 1.15
        if abs(sunX) < 1.5 {
            let cy: Float = 0.04
            let radius: Float = 0.17
            let segments = 8
            var previous = SIMD2<Float>(sunX + radius, cy)
            for i in 1...segments {
                let a = Float(i) / Float(segments) * Float.pi * 2
                let next = SIMD2<Float>(sunX + cos(a) * radius, cy + sin(a) * radius)
                quads.append(Quad(depth: -900_000,
                                  points: [SIMD2(sunX, cy), previous, next, next],
                                  color: SIMD4(sky.sun.x, sky.sun.y, sky.sun.z, 0.95)))
                previous = next
            }
        }

        // --- Route ----------------------------------------------------------
        let roadStart = (camPos.z - 20).rounded(.down)
        var z = roadStart
        while z < camPos.z + 260 {
            let x0: Float = -6.5, x1: Float = 6.5
            let asphalt = SIMD4<Float>(0.07, 0.07, 0.10, 1)
            addWorldQuad(SIMD3(x0, 0, z), SIMD3(x1, 0, z),
                         SIMD3(x1, 0, z + 10), SIMD3(x0, 0, z + 10), color: asphalt)

            // Tableaux de bord néon sur les bas-côtés
            let neon = SIMD4<Float>(sky.sun.x * 0.85, sky.sun.y * 0.45, sky.mid.z, 1)
            addWorldQuad(SIMD3(x0 - 0.5, 0, z), SIMD3(x0 - 0.1, 0, z),
                         SIMD3(x0 - 0.1, 0, z + 10), SIMD3(x0 - 0.5, 0, z + 10), color: neon)
            addWorldQuad(SIMD3(x1 + 0.1, 0, z), SIMD3(x1 + 0.5, 0, z),
                         SIMD3(x1 + 0.5, 0, z + 10), SIMD3(x1 + 0.1, 0, z + 10), color: neon)

            // Ligne médiane discontinue
            if Int(z.rounded()) % 20 == 0 {
                let lane = SIMD4<Float>(0.95, 0.85, 0.45, 1)
                addWorldQuad(SIMD3(-0.12, 0, z + 2), SIMD3(0.12, 0, z + 2),
                             SIMD3(0.12, 0, z + 7), SIMD3(-0.12, 0, z + 7), color: lane)
            }
            z += 10
        }

        // --- Immeubles ------------------------------------------------------
        let viewMin = camPos.z - 35
        let viewMax = camPos.z + fogFar + 40
        for b in buildings {
            guard b.z + b.depth > viewMin, b.z - 1 < viewMax else { continue }
            // Léger décalage de la rangée pour ne pas avoir un alignement parfait
            let x0 = b.x - b.width / 2
            let x1 = b.x + b.width / 2
            let z0 = b.z
            let z1 = b.z + b.depth
            let h = b.height
            let c = b.color

            // Face avant (z0) — la plus visible en arrivant
            addWorldQuad(SIMD3(x0, 0, z0), SIMD3(x1, 0, z0),
                         SIMD3(x1, h, z0), SIMD3(x0, h, z0),
                         color: SIMD4(c.x, c.y, c.z, 1))
            // Côté face à la route
            if b.x < 0 {
                addWorldQuad(SIMD3(x1, 0, z0), SIMD3(x1, 0, z1),
                             SIMD3(x1, h, z1), SIMD3(x1, h, z0),
                             color: SIMD4(c.x * 0.82, c.y * 0.82, c.z * 0.86, 1))
            } else {
                addWorldQuad(SIMD3(x0, 0, z1), SIMD3(x0, 0, z0),
                             SIMD3(x0, h, z0), SIMD3(x0, h, z1),
                             color: SIMD4(c.x * 0.82, c.y * 0.82, c.z * 0.86, 1))
            }
            // Face arrière (visible en regardant en arrière)
            addWorldQuad(SIMD3(x1, 0, z1), SIMD3(x0, 0, z1),
                         SIMD3(x0, h, z1), SIMD3(x1, h, z1),
                         color: SIMD4(c.x * 0.7, c.y * 0.7, c.z * 0.74, 1))
            // Toit éclairé par le soleil / néon
            let roof = SIMD4<Float>(min(1, c.x * 1.25 + 0.08),
                                    min(1, c.y * 1.25 + 0.08),
                                    min(1, c.z * 1.25 + 0.08), 1)
            addWorldQuad(SIMD3(x0, h, z0), SIMD3(x1, h, z0),
                         SIMD3(x1, h, z1), SIMD3(x0, h, z1), color: roof)

            // Bandeau néon en haut de façade (signature Vice City)
            let glow = SIMD4<Float>(sky.sun.x, sky.horizon.y * 0.75, sky.mid.z, 0.9)
            addWorldQuad(SIMD3(x0, h - 0.35, z0 - 0.02), SIMD3(x1, h - 0.35, z0 - 0.02),
                         SIMD3(x1, h - 0.1, z0 - 0.02), SIMD3(x0, h - 0.1, z0 - 0.02),
                         color: glow, fog: false)

            // Fenêtres allumées (petits rectangles sur la façade avant)
            if b.z - camPos.z < 90 {
                let rows = max(1, Int(h / 3.2))
                for row in 0..<rows {
                    let wy = Float(row) * 3.2 + 1.6
                    let flicker = sin(time * 1.7 + Float(row) * 1.3 + b.x) > 0.1
                    let wy2 = wy + 1.5
                    guard wy2 < h - 0.5 else { continue }
                    let wx0 = x0 + 0.8, wx1 = x1 - 0.8
                    let windowColor = flicker
                        ? SIMD4<Float>(1.0, 0.86, 0.55, 0.75)
                        : SIMD4<Float>(0.08, 0.08, 0.14, 0.6)
                    addWorldQuad(SIMD3(wx0, wy, z0 - 0.01), SIMD3(wx1, wy, z0 - 0.01),
                                 SIMD3(wx1, wy2, z0 - 0.01), SIMD3(wx0, wy2, z0 - 0.01),
                                 color: windowColor, fog: false)
                }
            }
        }
    }

    // MARK: Rendu

    private func render(view: MTKView) {
        guard let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let pipeline,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor) else {
            return
        }

        // Tri du peintre : écran d'abord (depth très négatif), puis du plus
        // lointain au plus proche.
        quads.sort { $0.depth > $1.depth }

        var vertices: [SceneVertex] = []
        vertices.reserveCapacity(quads.count * 6)
        for quad in quads {
            guard quad.points.count == 4 else { continue }
            let p0 = quad.points[0], p1 = quad.points[1]
            let p2 = quad.points[2], p3 = quad.points[3]
            let c = quad.color
            let sameColor = SIMD4<Float>(c.x, c.y, c.z, c.w)
            vertices.append(SceneVertex(position: SIMD3(p0.x, p0.y, 0), color: sameColor))
            vertices.append(SceneVertex(position: SIMD3(p1.x, p1.y, 0), color: sameColor))
            vertices.append(SceneVertex(position: SIMD3(p2.x, p2.y, 0), color: sameColor))
            vertices.append(SceneVertex(position: SIMD3(p0.x, p0.y, 0), color: sameColor))
            vertices.append(SceneVertex(position: SIMD3(p2.x, p2.y, 0), color: sameColor))
            vertices.append(SceneVertex(position: SIMD3(p3.x, p3.y, 0), color: sameColor))
        }

        if !vertices.isEmpty {
            let length = vertices.count * MemoryLayout<SceneVertex>.stride
            let buffer = vertices.withUnsafeBytes { raw -> MTLBuffer? in
                guard let base = raw.baseAddress else { return nil }
                return device.makeBuffer(bytes: base, length: length, options: .storageModeShared)
            }
            if let buffer {
                encoder.setRenderPipelineState(pipeline)
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0,
                                       vertexCount: vertices.count)
                lastStats.vertices = vertices.count
                lastStats.triangles = vertices.count / 3
                lastStats.drawCalls = 1
            }
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: Statistiques

    private func publishStats(now: CFTimeInterval, dt: Float) {
        let instant = 1.0 / Double(max(dt, 0.0001))
        fpsSmoothed = fpsSmoothed == 0 ? instant : fpsSmoothed * 0.9 + instant * 0.1
        framesSincePublish += 1

        if now - lastPublish >= 0.4 {
            lastPublish = now
            var stats = lastStats
            stats.fps = fpsSmoothed
            if stats != lastStats || framesSincePublish > 0 {
                let snapshot = stats
                DispatchQueue.main.async { [weak self] in
                    self?.onStats?(snapshot)
                }
            }
            framesSincePublish = 0
        }
    }
}
