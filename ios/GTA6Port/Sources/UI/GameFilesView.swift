import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct GameFilesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var server: FileServer
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let showMissingBanner: Bool

    @State private var showImporter = false
    @State private var bannerDismissed = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if showMissingBanner, store.status != .ready, !bannerDismissed {
                            missingBanner
                        }
                        statusCard
                        actionsCard
                        transferCard
                        filesList
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 30)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Fichiers du jeu")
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
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { store.importManifest(from: url) }
            case .failure(let error):
                store.refresh()
                _ = error
            }
        }
        .onAppear {
            store.refresh()
        }
    }

    // MARK: Bannière « fichiers requis »

    private var missingBanner: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Palette.warn.opacity(0.18))
                        .frame(width: 46, height: 46)
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.warn)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("FICHIERS DU JEU REQUIS")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Text("Le portage a besoin des données du jeu dans le dossier de l'app (Documents/GameData). "
                         + "Elles ne sont pas incluses dans le .ipa.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    bannerDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Palette.textDim)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 10) {
                step(1, "Sur le PC, préparez le paquet :",
                     code: "python tools/pack_game_data.py apply --preset under100 --out D:\\gta6_pack --yes")
                step(2, "Lancez le transfert Wi-Fi ci-dessous (même réseau que l'iPhone), puis :",
                     code: "python tools/send_to_device.py --host <IP>:\(server.port) --dir D:\\gta6_pack\\GameData")
                step(3, "Ou sans script : ouvrez l'adresse Wi-Fi dans le navigateur du PC et déposez le dossier GameData.",
                     code: nil)
                step(4, "Alternative : partage de fichiers iTunes/Finder ou AirDrop du dossier GameData, puis « Vérifier ».",
                     code: nil)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(0.28))
            )
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.warn.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Palette.warn.opacity(0.45), lineWidth: 1.2)
        )
    }

    private func step(_ n: Int, _ text: String, code: String?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Palette.warn))
            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.text.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                if let code {
                    Text(code)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.cyan)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: État

    private var statusCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("ÉTAT DE L'INSTALLATION")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(Palette.textDim)
                    Spacer()
                    StatusPill(text: store.status.label, color: statusColor)
                }

                if store.expectedBytes > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(LinearGradient(colors: [Palette.neon, Palette.cyan],
                                                         startPoint: .leading,
                                                         endPoint: .trailing))
                                    .frame(width: max(6, geo.size.width * fraction))
                            }
                        }
                        .frame(height: 8)

                        HStack {
                            Text("\(GameDataStore.formattedBytes(store.presentBytes)) / \(GameDataStore.formattedBytes(store.expectedBytes))")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.text)
                            Spacer()
                            Text("\(Int(fraction * 100)) %")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.cyan)
                        }
                    }
                }

                if case .verifying(let progress) = store.status {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: progress)
                            .tint(Palette.cyan)
                        Text("SHA-256 : \(Int(progress * 100)) % — ne quittez pas l'app")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textDim)
                    }
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Palette.bad)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let manifest = store.manifest {
                    HStack(spacing: 6) {
                        meta("Preset", manifest.preset ?? "—")
                        meta("Fichiers", "\(manifest.files.count)")
                        meta("Schéma", "v\(manifest.schemaVersion ?? 1)")
                    }
                }

                if let date = store.lastCheck {
                    Text("Dernière vérification : \(date.formatted(date: .omitted, time: .standard))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.textFaint)
                }
            }
        }
    }

    private func meta(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(key.uppercased())
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Palette.textFaint)
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.surfaceHi)
        )
    }

    private var fraction: Double {
        guard store.expectedBytes > 0 else { return 0 }
        return min(1, Double(store.presentBytes) / Double(store.expectedBytes))
    }

    private var statusColor: Color {
        switch store.status {
        case .ready: return Palette.ok
        case .noManifest, .unknown: return Palette.warn
        case .incomplete, .corrupt: return Palette.bad
        case .verifying: return Palette.cyan
        }
    }

    // MARK: Actions

    private var actionsCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(text: "Vérification")
                HStack(spacing: 10) {
                    SecondaryButton(title: "Vérifier", systemImage: "arrow.clockwise",
                                    tint: Palette.ok) {
                        store.refresh()
                        Haptics.tap()
                    }
                    if case .verifying = store.status {
                        SecondaryButton(title: "Annuler", systemImage: "stop.fill",
                                        tint: Palette.bad) {
                            store.cancelDeepVerify()
                        }
                    } else {
                        SecondaryButton(title: "SHA-256 complet", systemImage: "lock.shield",
                                        tint: Palette.cyan) {
                            store.deepVerify()
                            Haptics.select()
                        }
                    }
                }

                HStack(spacing: 10) {
                    SecondaryButton(title: "Importer manifest.json", systemImage: "doc.badge.plus",
                                    tint: Palette.gold) {
                        showImporter = true
                    }
                }

                if store.manifest != nil {
                    SecondaryButton(title: "Retirer le manifeste (garde les fichiers)",
                                    systemImage: "trash", tint: Palette.textDim) {
                        store.removeManifest()
                    }
                }

                Text("« Vérifier » contrôle la présence et la taille de chaque archive (instantané). "
                     + "« SHA-256 » relit 100 % des fichiers : lent sur 100 Go, à réserver au diagnostic.")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Transfert Wi-Fi

    private var transferCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: "Transfert Wi-Fi (PC → iPhone)")
                    Spacer()
                    if server.running {
                        StatusPill(text: "EN ÉCOUTE", color: Palette.ok, icon: "wifi")
                    }
                }

                if server.running {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ouvrez cette adresse sur le PC (même Wi-Fi) :")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.textDim)
                        HStack(spacing: 8) {
                            Text(server.baseURL ?? "http://<IP>:\(server.port)")
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .foregroundStyle(Palette.cyan)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = server.baseURL
                                copied = true
                                Haptics.tap()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                    copied = false
                                }
                            } label: {
                                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Palette.cyan)
                                    .padding(8)
                                    .background(Circle().fill(Palette.cyan.opacity(0.14)))
                            }
                            .buttonStyle(.plain)
                        }
                        Text("Script recommandé (reprise possible, gros fichiers) :")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.textDim)
                        Text("python tools/send_to_device.py --host \(server.address ?? "<IP>"):\(server.port) --dir D:\\gta6_pack\\GameData")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.text.opacity(0.85))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)

                        if let current = server.currentUpload {
                            VStack(alignment: .leading, spacing: 3) {
                                ProgressView(value: server.currentProgress)
                                    .tint(Palette.neon)
                                Text("↑ \(current) — \(Int(server.currentProgress * 100)) %")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Palette.text)
                                    .lineLimit(1)
                            }
                        }

                        if !server.recentLog.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(server.recentLog.prefix(5).enumerated()), id: \.offset) { entry in
                                    Text(entry.element)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(Palette.textDim)
                                        .lineLimit(1)
                                }
                            }
                        }

                        if let error = server.lastError {
                            Text(error)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.bad)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    Text("Activez le serveur pour pousser les fichiers depuis le PC par Wi-Fi, "
                         + "sans câble ni iTunes. Les fichiers arrivent directement dans Documents/GameData.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    if server.running {
                        SecondaryButton(title: "Arrêter le serveur", systemImage: "stop.circle",
                                        tint: Palette.bad) {
                            server.stop()
                        }
                        SecondaryButton(title: "Vérifier", systemImage: "arrow.clockwise",
                                        tint: Palette.ok) {
                            store.refresh()
                        }
                    } else {
                        SecondaryButton(title: "Démarrer le transfert Wi-Fi", systemImage: "wifi",
                                        tint: Palette.cyan) {
                            server.start()
                            Haptics.select()
                        }
                    }
                }
            }
        }
    }

    // MARK: Liste des fichiers

    @ViewBuilder
    private var filesList: some View {
        if store.files.isEmpty {
            Card(padding: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Aucun manifeste chargé")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.text)
                    Text("Le manifeste est généré par tools/pack_game_data.py (manifest.json) et listé ici "
                         + "avec l'état de chaque archive.")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Archives (\(store.files.count))")
                ForEach(store.files) { file in
                    fileRow(file)
                }
            }
        }
    }

    private func fileRow(_ file: GameFileStatus) -> some View {
        HStack(spacing: 10) {
            Image(systemName: file.present ? (file.sizeOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                           : "circle.dashed")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(file.present ? (file.sizeOK ? Palette.ok : Palette.warn) : Palette.bad)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(file.path)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(detail(file))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Palette.textDim)
            }
            Spacer(minLength: 0)
            if file.expectedBytes >= 1_000_000_000 {
                Text(GameDataStore.formattedBytes(file.expectedBytes))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.textDim)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Palette.surface.opacity(0.8))
        )
    }

    private func detail(_ file: GameFileStatus) -> String {
        guard let actual = file.actualBytes else {
            return "absent — attendu \(GameDataStore.formattedBytes(file.expectedBytes))"
        }
        if file.sizeOK { return "présent • taille conforme" }
        return "taille différente : \(GameDataStore.formattedBytes(actual)) au lieu de \(GameDataStore.formattedBytes(file.expectedBytes))"
    }
}
