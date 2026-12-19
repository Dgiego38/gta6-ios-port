import SwiftUI
import MetalKit

/// MTKView dont la taille du drawable est mise à l'échelle du preset
/// (`resolutionScale`) indépendamment de la résolution native de l'écran.
final class TunedMTKView: MTKView {
    var resolutionScale: CGFloat = 1.0 {
        didSet {
            if abs(oldValue - resolutionScale) > 0.001 {
                applyResolutionScale()
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyResolutionScale()
    }

    private func applyResolutionScale() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        autoResizeDrawable = false
        let scale = max(0.25, contentScaleFactor * resolutionScale)
        let size = CGSize(width: max(1, (bounds.width * scale).rounded()),
                          height: max(1, (bounds.height * scale).rounded()))
        if drawableSize != size {
            drawableSize = size
        }
    }
}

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
        let view = TunedMTKView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isMultipleTouchEnabled = true
        view.isUserInteractionEnabled = true
        view.autoResizeDrawable = false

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
        // Réaccorde cadence, résolution et MSAA (changement de preset, thermie…).
        context.coordinator.renderer?.applyTuning(to: uiView)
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
