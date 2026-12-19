import SwiftUI
import GameController
import UIKit

struct AboutView: View {
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var controllers: ControllerManager
    @EnvironmentObject private var server: FileServer
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @State private var probeResult: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        versionCard
                        padCard
                        buildCard
                        deviceCard
                        probeCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("À propos & diagnostic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fermer") { dismiss() }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.neon)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var versionCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("GTA")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                    Text("VI")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Palette.neon, Palette.gold],
                                                        startPoint: .leading, endPoint: .trailing))
                    Spacer()
                    StatusPill(text: "V\(Bundle.main.appVersion)", color: Palette.neon)
                }
                Text("Portage iOS non officiel — launcher SwiftUI, entrées manette/tactile, bootstrap Metal. "
                     + "Ce projet n'est affilié ni à Rockstar Games ni à Take-Two.")
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                infoRow("Bundle", Bundle.main.bundleIdentifier ?? "—")
                infoRow("Documents", store.documentsURL.path)
                infoRow("GameData", store.gameDataURL.path)
            }
        }
    }

    private var padCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Manettes détectées (\(controllers.pads.count))")
                if controllers.pads.isEmpty {
                    Text("Aucune manette connectée. Branchez une DualSense, DualShock, Xbox, Switch Pro ou MFi en Bluetooth/USB-C, "
                         + "puis touchez « Rechercher ».")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(controllers.pads) { pad in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(pad.name)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                            Spacer()
                            StatusPill(text: pad.family.title, color: Palette.ok)
                        }
                        Text("vendorName : \(pad.vendorName) • productCategory : \(pad.productCategory.isEmpty ? "—" : pad.productCategory)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Palette.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                        GlyphLegend(family: pad.family, compact: true)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Palette.surfaceHi)
                    )
                }
                SecondaryButton(title: controllers.discoveryActive
                                ? "Recherche en cours…" : "Rechercher une manette",
                                systemImage: "antenna.radiowaves.left.and.right",
                                tint: Palette.cyan) {
                    if !controllers.discoveryActive { controllers.startDiscovery() }
                }
            }
        }
    }

    private var buildCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Session")
                infoRow("État des fichiers", store.status.label)
                infoRow("Preset graphique", settings.preset.name)
                infoRow("Contrôles tactiles", settings.touchControlsVisible ? "affichés" : "masqués")
                infoRow("Serveur Wi-Fi", server.running ? (server.baseURL ?? "en écoute") : "arrêté")
                if let manifest = store.manifest {
                    infoRow("Manifeste", "preset \(manifest.preset ?? "—"), \(manifest.files.count) fichiers")
                    infoRow("Taille extraite", GameDataStore.formattedBytes(manifest.extractedBytes ?? 0))
                    if let target = manifest.target?.underTarget {
                        infoRow("Sous la cible", target ? "oui" : "non")
                    }
                }
                infoRow("Manette", controllers.primaryPad?.name ?? "aucune")
            }
        }
    }

    private var deviceCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Appareil")
                infoRow("Modèle", Self.deviceIdentifier())
                infoRow("Système", "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
                infoRow("Écran", "\(Int(UIScreen.main.nativeBounds.width))×\(Int(UIScreen.main.nativeBounds.height)) @\(String(format: "%.0f", UIScreen.main.scale))x")
                infoRow("Processeur", "\(ProcessInfo.processInfo.processorCount) cœurs")
                infoRow("RAM", Self.physicalMemory())
            }
        }
    }

    private var probeCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Sonde GameController")
                Text("Teste la détection d'une manette et le mapping des boutons.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textDim)
                SecondaryButton(title: "Sonder les manettes",
                                systemImage: "dot.radiowaves.left.and.right",
                                tint: Palette.gold) {
                    probeResult = probe()
                }
                if let probeResult {
                    Text(probeResult)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.text.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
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

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(key)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Palette.textDim)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.text.opacity(0.9))
                .multilineTextAlignment(.trailing)
                .lineLimit(3)
                .truncationMode(.middle)
        }
    }

    private static func deviceIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let id = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(String(UnicodeScalar(UInt8(value))))
        }
        return id.isEmpty ? UIDevice.current.model : id
    }

    private static func physicalMemory() -> String {
        String(format: "%.1f Go", Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0)
    }
}
