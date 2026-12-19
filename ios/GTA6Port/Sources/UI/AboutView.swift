import SwiftUI
import GameController
import UIKit

/// « À propos & diagnostic » : puce/GPU Metal, thermie, mémoire, session et
/// manettes — deux colonnes, sans défilement.
struct AboutView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var controllers: ControllerManager
    @EnvironmentObject private var settings: SettingsStore

    @State private var probeResult: String?

    private var chip: ChipInfo { DeviceCapabilities.shared.chip }

    var body: some View {
        MenuScaffold(title: "À propos & diagnostic",
                     subtitle: "GTA6 iOS Port V\(Bundle.main.appVersion) • portage non officiel, non affilié à Rockstar Games / Take-Two",
                     accent: Palette.neon,
                     backTitle: "MENU PRINCIPAL",
                     onBack: {
                         Haptics.tap()
                         app.goBack()
                     }) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 8) {
                    deviceCard
                    sessionCard
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 8) {
                    ControllerSummaryCard()
                    probeCard
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Appareil

    private var deviceCard: some View {
        let thermal = DeviceCapabilities.shared.thermal
        let thermalTint: Color
        switch thermal {
        case .nominal: thermalTint = Palette.ok
        case .fair: thermalTint = Palette.cyan
        case .serious: thermalTint = Palette.warn
        case .critical: thermalTint = Palette.bad
        }
        let cols = [GridItem(.flexible(), spacing: 5),
                    GridItem(.flexible(), spacing: 5),
                    GridItem(.flexible(), spacing: 5)]
        return Card(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Appareil & puce Metal")
                    Spacer(minLength: 0)
                    Text(chip.machine)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Palette.textFaint)
                }
                LazyVGrid(columns: cols, spacing: 5) {
                    InfoTile(title: "Modèle", value: chip.modelName)
                    InfoTile(title: "Puce", value: chip.chipName, tint: Palette.gold)
                    InfoTile(title: "GPU Metal", value: chip.gpuFamily, tint: Palette.cyan)
                    InfoTile(title: "Metal 3", value: chip.supportsMetal3 ? "oui" : "non")
                    InfoTile(title: "RAM", value: String(format: "%.0f Go", chip.ramGB))
                    InfoTile(title: "Écran", value: chip.proMotion ? "120 Hz ProMotion" : "60 Hz")
                    InfoTile(title: "Thermie", value: thermal.rawValue, tint: thermalTint)
                    InfoTile(title: "Mémoire libre", value: Format.memoryMB(DeviceCapabilities.shared.availableMemoryMB))
                    InfoTile(title: "Budget GPU", value: Format.memoryMB(chip.recommendedWorkingSetMB))
                    InfoTile(title: "Processeur", value: "\(ProcessInfo.processInfo.processorCount) cœurs")
                    InfoTile(title: "Énergie", value: DeviceCapabilities.shared.lowPowerMode ? "économie" : "normale")
                    InfoTile(title: "Système", value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
                }
            }
        }
    }

    // MARK: - Session

    private var sessionCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Session & données")
                let cols = [GridItem(.flexible(), spacing: 5),
                            GridItem(.flexible(), spacing: 5),
                            GridItem(.flexible(), spacing: 5)]
                LazyVGrid(columns: cols, spacing: 5) {
                    InfoTile(title: "État fichiers", value: store.status.label, tint: Palette.cyan)
                    InfoTile(title: "Preset graphique", value: "\(settings.preset.name)\(settings.isAutomaticPreset ? " (auto)" : "")", tint: Palette.gold)
                    InfoTile(title: "Tactile", value: settings.touchControlsVisible ? "affiché" : "masqué")
                    InfoTile(title: "Manifeste", value: store.manifest.map { "\($0.preset ?? "—") • \($0.files.count) archives" } ?? "aucun")
                    InfoTile(title: "Taille extraite",
                             value: (store.manifest?.extractedBytes).map { Format.bytes($0) } ?? "—")
                    InfoTile(title: "Bundle", value: Bundle.main.bundleIdentifier ?? "—")
                }
                Text("GameData : \(store.gameDataURL.path)")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    // MARK: - Sonde GameController

    private var probeCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Sonde GameController")
                HStack(spacing: 8) {
                    SecondaryButton(title: "Sonder les manettes",
                                    systemImage: "dot.radiowaves.left.and.right",
                                    tint: Palette.gold, compact: true) {
                        probeResult = probe()
                    }
                    .frame(width: 170)
                    Text("\(controllers.pads.count) manette(s) suivie(s) en direct")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                }
                if let probeResult {
                    Text(probeResult)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(Palette.text.opacity(0.9))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .textSelection(.enabled)
                } else {
                    Text("Teste la détection d'une manette et le mapping des boutons (vendorName, productCategory, famille de glyphes).")
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func probe() -> String {
        let list = GCController.controllers()
        if list.isEmpty { return "GCController.controllers() = 0 manette" }
        return list.map { c in
            let fam = ControllerManager.detectFamily(productCategory: c.productCategory,
                                                     vendorName: c.vendorName)
            return "\(c.vendorName ?? "?") | cat=\(c.productCategory.isEmpty ? "-" : c.productCategory) | vendor=\(c.vendorName ?? "-") | famille=\(fam.rawValue) | extended=\(c.extendedGamepad != nil)"
        }.joined(separator: "\n")
    }
}
