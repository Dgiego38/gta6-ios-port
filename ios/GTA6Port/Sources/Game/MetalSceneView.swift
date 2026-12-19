import SwiftUI
import MetalKit

/// Enveloppe SwiftUI du `MTKView` piloté par `SceneRenderer`.
struct MetalSceneView: UIViewRepresentable {
    @EnvironmentObject private var input: GameInput
    @EnvironmentObject private var settings: SettingsStore

    var onStats: (RenderStats) -> Void
    var onPaletteChange: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isMultipleTouchEnabled = true
        view.isUserInteractionEnabled = true

        guard let device = MTLCreateSystemDefaultDevice() else {
            view.clearColor = MTLClearColor(red: 0.15, green: 0.02, blue: 0.03, alpha: 1)
            return view
        }

        let renderer = SceneRenderer(device: device, input: input, settings: settings)
        renderer.onStats = { [weak coordinator = context.coordinator] stats in
            coordinator?.onStats?(stats)
        }
        renderer.onPaletteChange = { [weak coordinator = context.coordinator] in
            coordinator?.onPaletteChange?()
        }

        context.coordinator.renderer = renderer
        context.coordinator.onStats = onStats
        context.coordinator.onPaletteChange = onPaletteChange
        context.coordinator.device = device

        view.delegate = renderer
        renderer.configure(view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.onStats = onStats
        context.coordinator.onPaletteChange = onPaletteChange
        // Applique un éventuel changement de preset (cible FPS) à chaud.
        context.coordinator.renderer?.applyFrameRate(settings.preset.targetFPS, to: uiView)
    }

    static func dismantleUIView(_ uiView: MTKView, coordinator: Coordinator) {
        uiView.delegate = nil
        uiView.isPaused = true
        coordinator.renderer?.onStats = nil
        coordinator.renderer?.onPaletteChange = nil
        coordinator.renderer = nil
    }

    final class Coordinator {
        var renderer: SceneRenderer?
        var device: MTLDevice?
        var onStats: ((RenderStats) -> Void)?
        var onPaletteChange: (() -> Void)?
    }
}

extension SceneRenderer {
    /// Ajuste la cadence cible sans recréer la vue Metal.
    func applyFrameRate(_ fps: Int, to view: MTKView) {
        let target = fps > 0 ? fps : 60
        if view.preferredFramesPerSecond != target {
            view.preferredFramesPerSecond = target
        }
    }
}
