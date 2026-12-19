import SwiftUI

/// Écran « ZIP & fichiers du jeu » : flow classique d'import d'un portage.
/// On choisit le ZIP du jeu dans l'app Fichiers → l'app mémorise le chemin
/// (marque-page security-scoped), décompresse directement dans
/// `Documents/GameData`, vérifie les fichiers puis recompile les shaders
/// Metal pour la puce de l'iPhone. Aucun transfert réseau, aucun défilement.
struct GameFilesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    private let maxDisplayedFiles = 10

    var body: some View {
        MenuScaffold(title: "ZIP & fichiers du jeu",
                     subtitle: subtitle,
                     accent: Palette.cyan,
                     onClose: { closeSheet() }) {
            GeometryReader { geo in
                let leftWidth: CGFloat = min(344, max(272, geo.size.width * 0.44))
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 6) {
                        if store.install.isBusy || store.install.isFinished {
                            progressCard
                        } else {
                            sourceCard
                            statusActionsCard
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(width: leftWidth)

                    filesPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .onAppear { store.refresh() }
        .onDisappear { store.acknowledgeImportResult() }
    }

    private func closeSheet() {
        if !store.install.isBusy {
            store.acknowledgeImportResult()
        }
        dismiss()
    }

    private var subtitle: String {
        if store.install.isBusy {
            return "\(store.install.title) • \(Int(store.install.fraction * 100)) %"
        }
        if store.manifest != nil {
            return "Documents/GameData • \(store.files.count) archives • "
                + "\(Format.bytes(store.presentBytes)) / \(Format.bytes(store.expectedBytes))"
        }
        return "Choisissez le ZIP du jeu dans Fichiers — décompression directe + shaders iPhone"
    }

    // MARK: - Carte source (ZIP mémorisé)

    private var sourceCard: some View {
        Card(padding: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Zip du jeu")
                    Spacer(minLength: 0)
                    StatusPill(text: store.zipSource == nil ? "AUCUN ZIP" : "CHEMIN MÉMORISÉ",
                               color: store.zipSource == nil ? Palette.warn : Palette.cyan,
                               icon: store.zipSource == nil ? "doc.zipper" : "checkmark.circle.fill")
                }

                if let source = store.zipSource {
                    Text(source.name)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(Format.bytes(source.byteSize)) • lu en flux, sans copie")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("Aucun ZIP sélectionné")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                }

                Text(store.zipSource == nil
                     ? "ZIP avec manifest.json + archives .rpf : décompressé dans Documents/GameData."
                     : "Chemin mémorisé (marque-page Fichiers).")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Palette.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Button {
                    Haptics.select()
                    app.chooseZipFromFilesSheet()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.zipper")
                            .font(.system(size: 14, weight: .black))
                        Text("CHOISIR LE ZIP DU JEU")
                            .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                            .tracking(0.5)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .black))
                    }
                    .foregroundStyle(Color.black.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [Palette.cyan, Palette.cyan.opacity(0.75)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                }
                .buttonStyle(.plain)

                if store.zipSource != nil {
                    HStack(spacing: 5) {
                        if store.status != .ready {
                            SecondaryButton(title: "Reprendre l'import",
                                            systemImage: "arrow.clockwise",
                                            tint: Palette.ok, compact: true) {
                                Haptics.tap()
                                _ = store.resumeImport()
                            }
                        } else {
                            SecondaryButton(title: "Réimporter",
                                            systemImage: "arrow.clockwise",
                                            tint: Palette.gold, compact: true) {
                                Haptics.tap()
                                _ = store.resumeImport()
                            }
                        }
                        SecondaryButton(title: "Oublier le chemin",
                                        systemImage: "xmark",
                                        tint: Palette.bad, compact: true) {
                            store.forgetZipSource()
                            Haptics.tap()
                        }
                    }
                }
            }
        }
    }

    // MARK: - État + actions (sans import en cours)

    private var statusActionsCard: some View {
        Card(padding: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Installation")
                    Spacer(minLength: 0)
                    StatusPill(text: store.status.label, color: statusColor, icon: statusIcon)
                }

                if store.expectedBytes > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(LinearGradient(colors: [Palette.neon, Palette.cyan],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, geo.size.width * CGFloat(fraction)))
                        }
                    }
                    .frame(height: 6)
                    HStack {
                        Text("\(Format.bytes(store.presentBytes)) / \(Format.bytes(store.expectedBytes))")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        Text("\(Int(fraction * 100)) %")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                } else {
                    Text("Aucune archive installée pour l'instant.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(1)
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

                HStack(spacing: 5) {
                    Image(systemName: store.shadersCurrent ? "checkmark.seal.fill" : "bolt.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(store.shadersCurrent ? Palette.ok : Palette.gold)
                    Text(shadersLine)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.shadersCurrent ? Palette.ok : Palette.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.bad)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let manifest = store.manifest {
                    HStack(spacing: 5) {
                        InfoTile(title: "Preset", value: manifest.preset ?? "—", tint: Palette.cyan)
                        InfoTile(title: "Fichiers", value: "\(manifest.files.count)")
                        InfoTile(title: "Taille", value: manifest.extractedBytes.map { Format.bytes($0) } ?? "—")
                    }
                }

                HStack(spacing: 5) {
                    if case .verifying = store.status {
                        SecondaryButton(title: "Annuler", systemImage: "stop.fill",
                                        tint: Palette.bad, compact: true) {
                            store.cancelDeepVerify()
                        }
                    } else {
                        SecondaryButton(title: "Vérifier", systemImage: "arrow.clockwise",
                                        tint: Palette.ok, compact: true) {
                            store.refresh()
                            Haptics.tap()
                        }
                        SecondaryButton(title: "SHA-256", systemImage: "lock.shield",
                                        tint: Palette.cyan, compact: true) {
                            store.deepVerify()
                            Haptics.select()
                        }
                    }
                    if store.manifest != nil {
                        SecondaryButton(title: "Retirer", systemImage: "trash",
                                        tint: Palette.bad, compact: true) {
                            store.wipeInstalledData()
                            Haptics.select()
                        }
                    }
                }
            }
        }
    }

    private var shadersLine: String {
        if store.shadersCurrent, let report = store.shaderReport {
            return "Shaders iPhone : \(report.chipName) • \(report.pipelines.count) pipelines • \(report.durationMs) ms"
        }
        return "Shaders iPhone : à recompiler (faire l'import du ZIP)"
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

    private var statusIcon: String {
        switch store.status {
        case .ready: return "checkmark.circle.fill"
        case .noManifest, .unknown: return "square.and.arrow.down"
        case .incomplete: return "exclamationmark.triangle.fill"
        case .corrupt: return "xmark.octagon.fill"
        case .verifying: return "arrow.triangle.2.circlepath"
        }
    }

    // MARK: - Carte de progression (import + shaders)

    private var progressCard: some View {
        let p = store.install
        return Card(padding: 9) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Import du jeu")
                    Spacer(minLength: 0)
                    StatusPill(text: progressPill(p), color: progressColor(p))
                }

                Text(p.stage == .shaders
                     ? "2/2 • Recompilation des shaders pour l'iPhone"
                     : (p.isBusy ? "1/2 • Décompression directe du ZIP" : p.title))
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if p.isBusy || p.stage == .done {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(LinearGradient(colors: p.stage == .shaders
                                                     ? [Palette.gold, Palette.neon]
                                                     : [Palette.neon, Palette.cyan],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, geo.size.width * CGFloat(min(1, max(0, p.fraction)))))
                        }
                    }
                    .frame(height: 7)
                }

                if p.stage == .extracting, p.totalBytes > 0 {
                    HStack {
                        Text("\(Format.bytes(p.writtenBytes)) / \(Format.bytes(p.totalBytes))")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer(minLength: 4)
                        Text("\(Int(min(1, p.fraction) * 100)) %")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.cyan)
                    }
                    if !p.currentName.isEmpty {
                        Text(p.currentName)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Palette.textDim)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                if !p.message.isEmpty {
                    Text(p.message)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(p.stage == .done ? Palette.ok : Palette.textDim)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let report = p.shaderReport ?? (p.stage == .done ? store.shaderReport : nil) {
                    VStack(alignment: .leading, spacing: 2) {
                        reportLine("checkmark.seal.fill", "Shaders Metal • \(report.chipName) • GPU \(report.gpuFamily)", Palette.ok)
                        reportLine("square.stack.3d.up.fill", "\(report.pipelines.joined(separator: " / "))", Palette.cyan)
                        reportLine("internaldrive.fill",
                                   "Cache \((report.binaryArchiveWritten ? "binaire écrit" : "mémoire seule")) • \(Format.bytes(report.cacheBytes)) • \(report.durationMs) ms",
                                   Palette.gold)
                        Text("Les shaders Xbox de shaders.rpf ne sont pas exécutables sur Metal : le portage précompile ses équivalents Metal.")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(Palette.textFaint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let error = p.error {
                    Text(error)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Palette.bad)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if p.stage == .done, store.status == .ready {
                    Button {
                        Haptics.select()
                        store.acknowledgeImportResult()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            app.launchGameIfReady()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .black))
                            Text("JOUER MAINTENANT")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .tracking(0.6)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right.2")
                                .font(.system(size: 12, weight: .black))
                        }
                        .foregroundStyle(Color.black.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [Palette.neon, Color(red: 1.0, green: 0.32, blue: 0.42)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 5) {
                        SecondaryButton(title: "Fermer", systemImage: "xmark",
                                        tint: Palette.cyan, compact: true) {
                            closeSheet()
                        }
                        SecondaryButton(title: "Réimporter un ZIP", systemImage: "arrow.clockwise",
                                        tint: Palette.gold, compact: true) {
                            store.acknowledgeImportResult()
                            app.chooseZipFromFilesSheet()
                        }
                    }
                } else if p.isBusy {
                    HStack(spacing: 5) {
                        SecondaryButton(title: "Annuler l'import", systemImage: "stop.fill",
                                        tint: Palette.bad, compact: true) {
                            store.cancelImport()
                            Haptics.select()
                        }
                        Text("Le ZIP reste dans Fichiers ; les archives déjà extraites sont réutilisées à la reprise.")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(Palette.textFaint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if p.isFinished {
                    HStack(spacing: 5) {
                        if store.zipSource != nil {
                            SecondaryButton(title: "Reprendre", systemImage: "arrow.clockwise",
                                            tint: Palette.ok, compact: true) {
                                Haptics.tap()
                                _ = store.resumeImport()
                            }
                        }
                        SecondaryButton(title: "Choisir un autre ZIP", systemImage: "doc.zipper",
                                        tint: Palette.cyan, compact: true) {
                            store.acknowledgeImportResult()
                            app.chooseZipFromFilesSheet()
                        }
                        SecondaryButton(title: "Fermer", systemImage: "xmark",
                                        tint: Palette.textDim, compact: true) {
                            closeSheet()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func reportLine(_ icon: String, _ text: String, _ tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 12)
            Text(text)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(tint.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }

    private func progressPill(_ p: InstallProgress) -> String {
        switch p.stage {
        case .done: return "TERMINÉ"
        case .failed: return "ÉCHEC"
        case .cancelled: return "INTERROMPU"
        default: return "\(Int(min(1, max(0, p.fraction)) * 100)) %"
        }
    }

    private func progressColor(_ p: InstallProgress) -> Color {
        switch p.stage {
        case .done: return Palette.ok
        case .failed: return Palette.bad
        case .cancelled: return Palette.warn
        case .shaders: return Palette.gold
        default: return Palette.cyan
        }
    }

    // MARK: - Liste des archives (grille compacte, sans défilement)

    @ViewBuilder
    private var filesPanel: some View {
        Card(padding: 9) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Archives (\(store.files.count))")
                    Spacer(minLength: 0)
                    Text("triées par taille • présence + taille")
                        .font(.system(size: 9))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                if store.files.isEmpty {
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Aucune archive installée")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                        helpLine("1", "Préparez le ZIP du jeu (GTA6iOSPort-GameData.zip ou équivalent contenant manifest.json + archives .rpf).")
                        helpLine("2", "Touchez « Choisir le ZIP du jeu » : le sélecteur Fichiers s'ouvre.")
                        helpLine("3", "L'app mémorise le chemin, décompresse directement dans Documents/GameData, vérifie les fichiers et recompile les shaders pour l'iPhone.")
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

    private func helpLine(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(number)
                .font(.system(size: 9.5, weight: .black, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(width: 17, height: 17)
                .background(Circle().fill(Palette.cyan))
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.9))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fileChip(_ file: GameFileStatus) -> some View {
        HStack(spacing: 6) {
            Image(systemName: fileIcon(file))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(fileColor(file))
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
                    .minimumScaleFactor(0.72)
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
                .stroke(fileColor(file).opacity(0.22), lineWidth: 1)
        )
    }

    private func fileIcon(_ file: GameFileStatus) -> String {
        if !file.present { return "circle.dashed" }
        return file.sizeOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private func fileColor(_ file: GameFileStatus) -> Color {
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
