import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// Écran « Fichiers du jeu » en paysage, sans défilement et sans transfert
/// réseau : l'import se fait par USB (Finder / Apple Devices), AirDrop ou
/// l'app Fichiers dans `Documents/GameData`.
struct GameFilesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    let showMissingBanner: Bool

    @State private var showImporter = false
    @State private var bannerDismissed = false

    private let maxDisplayedFiles = 10

    var body: some View {
        MenuScaffold(title: "Fichiers du jeu",
                     subtitle: subtitle,
                     accent: Palette.cyan,
                     onClose: { dismiss() }) {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 8) {
                    statusCard
                    actionsCard
                    importHelpCard
                }
                .frame(width: 336)

                filesPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { store.importManifest(from: url) }
            case .failure:
                store.refresh()
            }
        }
        .onAppear {
            store.refresh()
        }
    }

    private var subtitle: String {
        if store.manifest == nil {
            return "Aucun manifeste • import par Finder, Apple Devices ou Fichiers (plus de transfert Wi-Fi)"
        }
        return "Documents/GameData • \(store.files.count) archives • "
            + "\(Format.bytes(store.presentBytes)) / \(Format.bytes(store.expectedBytes))"
    }

    // MARK: - État

    private var statusCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("ÉTAT DE L'INSTALLATION")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(Palette.textDim)
                    Spacer(minLength: 0)
                    StatusPill(text: store.status.label, color: statusColor)
                }

                if showMissingBanner, store.status != .ready, !bannerDismissed {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.warn)
                        Text("Fichiers du jeu requis : déposez le dossier GameData dans l'app (voir ci-dessous).")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.warn.opacity(0.95))
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        Button {
                            bannerDismissed = true
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .black))
                                .foregroundStyle(Palette.textDim)
                                .padding(4)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Palette.warn.opacity(0.10)))
                }

                if store.expectedBytes > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(LinearGradient(colors: [Palette.neon, Palette.cyan],
                                                         startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(6, geo.size.width * fraction))
                            }
                        }
                        .frame(height: 7)

                        HStack {
                            Text("\(Format.bytes(store.presentBytes)) / \(Format.bytes(store.expectedBytes))")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.text)
                            Spacer()
                            Text("\(Int(fraction * 100)) %")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.cyan)
                        }
                    }
                }

                if case .verifying(let progress) = store.status {
                    HStack(spacing: 8) {
                        ProgressView(value: progress)
                            .tint(Palette.cyan)
                        Text("SHA-256 \(Int(progress * 100)) %")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.bad)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let manifest = store.manifest {
                    HStack(spacing: 5) {
                        InfoTile(title: "Preset", value: manifest.preset ?? "—", tint: Palette.cyan)
                        InfoTile(title: "Fichiers", value: "\(manifest.files.count)")
                        InfoTile(title: "Schéma", value: "v\(manifest.schemaVersion ?? 1)")
                    }
                }

                if let date = store.lastCheck {
                    Text("Dernière vérification : \(date.formatted(date: .omitted, time: .standard))")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Palette.textFaint)
                }
            }
        }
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

    // MARK: - Actions

    private var actionsCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Vérification")
                HStack(spacing: 6) {
                    SecondaryButton(title: "Vérifier", systemImage: "arrow.clockwise",
                                    tint: Palette.ok, compact: true) {
                        store.refresh()
                        Haptics.tap()
                    }
                    if case .verifying = store.status {
                        SecondaryButton(title: "Annuler", systemImage: "stop.fill",
                                        tint: Palette.bad, compact: true) {
                            store.cancelDeepVerify()
                        }
                    } else {
                        SecondaryButton(title: "SHA-256 complet", systemImage: "lock.shield",
                                        tint: Palette.cyan, compact: true) {
                            store.deepVerify()
                            Haptics.select()
                        }
                    }
                }
                HStack(spacing: 6) {
                    SecondaryButton(title: "Importer manifest.json", systemImage: "doc.badge.plus",
                                    tint: Palette.gold, compact: true) {
                        showImporter = true
                    }
                    if store.manifest != nil {
                        SecondaryButton(title: "Retirer le manifeste", systemImage: "trash",
                                        tint: Palette.bad, compact: true) {
                            store.removeManifest()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Aide d'import (sans transfert réseau)

    private var importHelpCard: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 4) {
                SectionTitle(text: "Installer GameData sur l'iPhone")
                helpLine("1", "Branchez l'iPhone en USB (ou AirDrop / app Fichiers).")
                helpLine("2", "macOS : Finder → iPhone → Fichiers → GTA6 Port. Windows : Apple Devices → Fichiers → GTA6 Port.")
                helpLine("3", "Déposez le dossier GameData (manifest.json + archives), puis « Vérifier ».")
                Text("Le paquet « iphone » (monde + audio réduit) fait moins de 100 Go une fois décompressé.")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Palette.textFaint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private func helpLine(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(number)
                .font(.system(size: 9, weight: .black, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Palette.cyan))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
    }

    // MARK: - Liste des archives (grille compacte, sans défilement)

    @ViewBuilder
    private var filesPanel: some View {
        Card(padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Archives (\(store.files.count))")
                    Spacer(minLength: 0)
                    Text("triées par taille • présence + taille")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(1)
                }
                if store.files.isEmpty {
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Aucun manifeste chargé")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                        Text("Le manifeste est généré par tools/pack_game_data.py (manifest.json) dans GameData. "
                             + "Déposez le dossier via Finder / Apple Devices / Fichiers, ou importez seulement manifest.json.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Palette.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                } else {
                    let columns = [GridItem(.flexible(), spacing: 6),
                                   GridItem(.flexible(), spacing: 6)]
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(Array(store.files.prefix(maxDisplayedFiles))) { file in
                            fileChip(file)
                        }
                    }
                    if store.files.count > maxDisplayedFiles {
                        Text("+ \(store.files.count - maxDisplayedFiles) autres archives (détail dans manifest.json)")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Palette.textDim)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func fileChip(_ file: GameFileStatus) -> some View {
        HStack(spacing: 6) {
            Image(systemName: statusIcon(file))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(statusColor(file))
                .frame(width: 15)
            VStack(alignment: .leading, spacing: 1) {
                Text(file.path)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(chipDetail(file))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Palette.surfaceHi.opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(statusColor(file).opacity(0.22), lineWidth: 1)
        )
    }

    private func statusIcon(_ file: GameFileStatus) -> String {
        if !file.present { return "circle.dashed" }
        return file.sizeOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private func statusColor(_ file: GameFileStatus) -> Color {
        if !file.present { return Palette.bad }
        return file.sizeOK ? Palette.ok : Palette.warn
    }

    private func chipDetail(_ file: GameFileStatus) -> String {
        guard let actual = file.actualBytes else {
            return "absent • attendu \(Format.bytes(file.expectedBytes))"
        }
        if file.sizeOK { return "\(Format.bytes(file.expectedBytes)) • taille OK" }
        return "\(Format.bytes(actual)) au lieu de \(Format.bytes(file.expectedBytes))"
    }
}
