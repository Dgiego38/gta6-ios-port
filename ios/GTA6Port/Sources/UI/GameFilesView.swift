import SwiftUI

/// Écran « Jeu & fichiers » : flow de portage classique.
/// 1) On choisit dans Fichiers un ZIP ou un dossier contenant le jeu ; l'app
///    identifie chaque fichier via le catalogue complet (tous les fichiers de
///    base, groupés) sans rien extraire.
/// 2) L'utilisateur coche ce qu'il veut garder ; l'app calcule la taille réelle
///    depuis la source et vérifie l'espace libre de l'iPhone.
/// 3) L'import copie / extrait en flux uniquement la sélection dans
///    `Documents/GameData`, écrit le manifeste puis recompile les shaders Metal
///    pour la puce de l'iPhone. Reprise possible, aucun transfert réseau.
struct GameFilesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: GameDataStore

    private let gridColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        MenuScaffold(title: "Jeu & fichiers",
                     subtitle: subtitle,
                     accent: Palette.cyan,
                     backTitle: "MENU PRINCIPAL",
                     onBack: { close() }) {
            if store.install.isBusy || store.install.isFinished {
                progressLayout
            } else {
                selectionLayout
            }
        }
        .onAppear {
            store.refresh()
            store.restoreSourceIfNeeded()
            store.refreshFreeSpace()
        }
    }

    private var subtitle: String {
        if store.install.isBusy {
            return "\(store.install.title) • \(Int(store.install.fraction * 100)) %"
        }
        if store.install.isFinished {
            return "\(store.install.title) • \(store.status.label)"
        }
        if let manifest = store.manifest {
            if store.isExternalMode {
                return "Disque externe : \(manifest.files.count) archives • \(Format.bytes(store.presentBytes)) • aucune copie"
            }
            return "Installé : \(manifest.files.count) archives • \(Format.bytes(store.presentBytes)) / \(Format.bytes(store.expectedBytes))"
        }
        return "Dossier du jeu sur disque externe → contrôle → shaders iPhone • lecture directe, aucune copie"
    }

    private func close() {
        if !store.install.isBusy {
            store.acknowledgeImportResult()
        }
        Haptics.tap()
        app.goBack()
    }

    // MARK: - Écran de sélection (source + place + groupes)

    private var selectionLayout: some View {
        GeometryReader { geo in
            let leftWidth: CGFloat = min(300, max(238, geo.size.width * 0.37))
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 7) {
                    sourceCard
                    storageCard
                    Spacer(minLength: 0)
                }
                .frame(width: leftWidth)

                selectionPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    // MARK: Carte source

    private var sourceCard: some View {
        Card(padding: 9, accent: Palette.cyan) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    SectionTitle(text: "1 • Source du jeu")
                    Spacer(minLength: 0)
                    if let source = store.source {
                        StatusPill(text: source.kind == .zip ? "ZIP" : "SUR PLACE",
                                   color: source.kind == .zip ? Palette.cyan : Palette.ok,
                                   icon: source.kind == .zip ? "doc.zipper" : "externaldrive.connected.to.line.below")
                    } else {
                        StatusPill(text: "AUCUNE", color: Palette.warn, icon: "folder.badge.questionmark")
                    }
                }

                if let source = store.source {
                    Text(source.name)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(sourceInfoLine(source))
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(2)
                        .minimumScaleFactor(0.62)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 5) {
                        SecondaryButton(title: "Changer de source",
                                        systemImage: "folder.fill",
                                        tint: Palette.cyan, compact: true) {
                            Haptics.tap()
                            app.chooseSourceFromImporter()
                        }
                        SecondaryButton(title: "Oublier",
                                        systemImage: "xmark",
                                        tint: Palette.bad, compact: true) {
                            Haptics.tap()
                            store.forgetZipSource()
                        }
                    }
                } else {
                    Text("Aucune source sélectionnée")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)

                    Text("Branchez le disque, puis choisissez le dossier du jeu dans Fichiers. L'app lit le jeu sur place : rien n'est copié dans l'app.")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        Haptics.select()
                        app.chooseSourceFromImporter()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 13, weight: .black))
                            Text("CHOISIR LE DOSSIER DU JEU")
                                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                .tracking(0.4)
                                .lineLimit(1)
                                .minimumScaleFactor(0.62)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .black))
                        }
                        .foregroundStyle(Color.black.opacity(0.9))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(LinearGradient(colors: [Palette.cyan, Palette.cyan.opacity(0.72)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    }
                    .buttonStyle(.plain)
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Palette.bad)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Carte stockage + CTA import

    private var storageCard: some View {
        Card(padding: 9, accent: Palette.ok) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    SectionTitle(text: store.isExternalMode ? "2 • Compatibilité & shaders" : "2 • Place & import")
                    Spacer(minLength: 0)
                    if store.source == nil {
                        StatusPill(text: "EN ATTENTE", color: Palette.textFaint, icon: "hourglass")
                    } else if store.isExternalMode {
                        StatusPill(text: "LECTURE DIRECTE", color: Palette.ok, icon: "externaldrive.fill.badge.checkmark")
                    } else if store.fitsStorage {
                        StatusPill(text: "ÇA TIENT", color: Palette.ok, icon: "checkmark.circle.fill")
                    } else {
                        StatusPill(text: "PLACE INSUFFISANTE", color: Palette.bad, icon: "exclamationmark.triangle.fill")
                    }
                }

                HStack(spacing: 4) {
                    Text(store.isExternalMode ? "Disque : \(Format.bytes(store.freeBytes)) libres" : "Libre : \(Format.bytes(store.freeBytes))")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.text)
                    Spacer(minLength: 4)
                    Text("Sélection : \(Format.bytes(store.selectedBytes))")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.cyan)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.68)

                if !store.isExternalMode {
                    GeometryReader { geo in
                        let ratio = gaugeRatio
                        let tint: Color = store.source == nil
                            ? Palette.textFaint
                            : (store.fitsStorage ? Palette.ok : Palette.bad)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(LinearGradient(colors: [tint, tint.opacity(0.65)],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(ratio > 0 ? 6 : 0, geo.size.width * CGFloat(ratio)))
                        }
                    }
                    .frame(height: 6)
                }

                if let error = store.lastError, store.source == nil {
                    Text(error)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Palette.warn)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(spaceLine)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(store.source != nil && !store.fitsStorage ? Palette.bad : Palette.textDim)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: startImport) {
                    HStack(spacing: 8) {
                        Image(systemName: store.isExternalMode ? "bolt.shield.fill" : "arrow.down.circle.fill")
                            .font(.system(size: 14, weight: .black))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(store.isExternalMode ? "VÉRIFIER & SHADERS" : "IMPORTER LA SÉLECTION")
                                .font(.system(size: 13.5, weight: .black, design: .rounded))
                                .tracking(0.5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.66)
                            Text(importButtonDetail)
                                .font(.system(size: 9, weight: .bold))
                                .opacity(0.8)
                                .lineLimit(1)
                                .minimumScaleFactor(0.66)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                    }
                    .foregroundStyle(Color.black.opacity(0.90))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(LinearGradient(colors: [Palette.ok, Palette.cyan],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canImport)
                .opacity(canImport ? 1 : 0.42)

                shaderStatusLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var canImport: Bool {
        store.source != nil && store.isSelectionReady && store.fitsStorage && !store.install.isBusy
    }

    private var gaugeRatio: Double {
        guard store.freeBytes > 0, store.selectedBytes > 0 else { return 0 }
        return min(1, Double(store.selectedBytes) / Double(store.freeBytes))
    }

    private var spaceLine: String {
        guard store.source != nil else {
            return "Choisissez le dossier du jeu sur le disque externe : rien n'est copié dans l'app."
        }
        if store.isExternalMode {
            return "Lecture directe sur le disque : 0 octet copié dans l'app. Le disque doit rester branché pendant la session."
        }
        if store.requiredAdditionalBytes == 0 {
            return "Tous les fichiers cochés sont déjà installés."
        }
        if !store.fitsStorage {
            return "Il manque \(Format.bytes(max(0, store.requiredAdditionalBytes + store.selectionMarginBytes - store.freeBytes))). Décochez des groupes ou libérez de la place."
        }
        return "À écrire : \(Format.bytes(store.requiredAdditionalBytes)) (+ marge \(Format.bytes(store.selectionMarginBytes)) pour le manifeste et les shaders)."
    }

    private var importButtonDetail: String {
        guard store.source != nil else { return "choisissez d'abord une source" }
        let count = store.selectedMatches.count
        if count == 0 { return "aucun groupe coché" }
        if store.isExternalMode {
            return "lecture directe • \(count) fichier(s) • \(Format.bytes(store.selectedBytes))"
        }
        return "\(count) fichier(s) • \(Format.bytes(store.selectedBytes))"
    }

    private func sourceInfoLine(_ source: SourceState) -> String {
        if source.kind == .zip {
            return "ZIP • \(source.matchedFileCount) fichiers du jeu reconnus • \(Format.bytes(source.totalMatchedBytes))"
        }
        return "Dossier sur disque • \(source.matchedFileCount) fichiers du jeu reconnus • \(Format.bytes(source.totalMatchedBytes)) • rien n'est copié"
    }

    @ViewBuilder
    private var shaderStatusLine: some View {
        if case .verifying(let progress) = store.status {
            HStack(spacing: 5) {
                ProgressView(value: progress)
                    .tint(Palette.cyan)
                    .scaleEffect(x: 1, y: 0.7, anchor: .center)
                Text("SHA-256 \(Int(progress * 100)) %")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.cyan)
                    .lineLimit(1)
                Button("Annuler") {
                    store.cancelDeepVerify()
                }
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(Palette.bad)
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 5) {
                Image(systemName: store.shadersCurrent ? "checkmark.seal.fill" : "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(shadersLine)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                Spacer(minLength: 0)
            }
            .foregroundStyle(store.shadersCurrent ? Palette.ok : Palette.gold)
        }
    }

    private var shadersLine: String {
        if store.shadersCurrent, let report = store.shaderReport {
            return "Shaders iPhone : OK • \(report.pipelines.count) pipelines • \(report.durationMs) ms • \(Format.bytes(report.cacheBytes))"
        }
        return "Shaders iPhone : à recompiler après l'import"
    }

    private func startImport() {
        guard canImport else {
            Haptics.tap()
            return
        }
        Haptics.select()
        _ = store.beginSelectedImport()
    }

    // MARK: - Panneau de sélection des groupes

    private var selectionPanel: some View {
        Card(padding: 9, accent: Palette.neon) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    SectionTitle(text: "Ce que vous voulez garder")
                    Spacer(minLength: 0)
                    tinyButton("Essentiels", tint: Palette.cyan) {
                        guard store.source != nil else { return }
                        store.selectEssentials()
                        Haptics.tap()
                    }
                    tinyButton("Tout", tint: Palette.gold) {
                        guard store.source != nil else { return }
                        store.selectAllAvailable()
                        Haptics.tap()
                    }
                }

                if store.source == nil || store.catalog.groups.isEmpty {
                    emptySelectionState
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 6) {
                        ForEach(store.catalog.orderedGroups) { group in
                            groupTile(group)
                        }
                    }
                    Spacer(minLength: 0)
                    installedBar
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var emptySelectionState: some View {
        VStack(alignment: .leading, spacing: 7) {
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Palette.cyan.opacity(0.14))
                        .frame(width: 46, height: 46)
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Palette.cyan)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Choisissez d'abord la source du jeu")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("ZIP du jeu ou dossier du jeu dans Fichiers. L'app reconnaît alors les fichiers de base et vous laisse cocher ce qu'elle doit garder.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Palette.textDim)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            helpLine("1", "Touchez « Choisir un ZIP ou un dossier » à gauche.")
            helpLine("2", "L'app liste les fichiers du jeu trouvés dans la source (catalogue complet : monde, audio, scénario, cinématiques, navigation, animations, packs, décor, mini-jeux, BVH4, fichiers Xbox/PC).")
            helpLine("3", "Dossier sur disque externe : l'app lit le jeu sur place (aucune copie) puis recompile les shaders Metal. ZIP : elle importe la sélection dans l'app.")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func helpLine(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(number)
                .font(.system(size: 9.5, weight: .black, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(width: 17, height: 17)
                .background(Circle().fill(Palette.cyan))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.text.opacity(0.9))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func groupTile(_ group: CatalogGroup) -> some View {
        let available = store.isGroupAvailable(group.id)
        let locked = group.id == "core"
        let selected = store.isGroupSelected(group.id) && (available || locked)
        let tint = groupAccent(group.id)
        let size = store.groupSize(group, in: store.source)
        let count = store.matches(for: group).count

        return Button {
            guard available, !locked else { return }
            Haptics.select()
            store.toggleGroup(group.id)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: tileIcon(group: group, available: available, selected: selected, locked: locked))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(selected ? tint : Palette.textFaint)
                    .frame(width: 13)
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.shortTitle.uppercased())
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                        .tracking(0.4)
                        .foregroundStyle(available ? Palette.text : Palette.textFaint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    Text(tileDetail(group: group, available: available, selected: selected, size: size, count: count, locked: locked))
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(tileDetailColor(available: available, selected: selected, tint: tint))
                        .lineLimit(1)
                        .minimumScaleFactor(0.58)
                }
                Spacer(minLength: 0)
                if locked && available {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Palette.textFaint)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? tint.opacity(0.18) : Palette.surfaceHi.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(selected ? tint.opacity(0.78) : Palette.stroke, lineWidth: selected ? 1.4 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!available || locked)
        .opacity(available ? 1 : 0.42)
        .accessibilityLabel("\(group.title), \(available ? Format.bytes(size) : "absent de la source")")
    }

    private func groupAccent(_ id: String) -> Color {
        switch id {
        case "core":       return Palette.neon
        case "audio":      return Palette.cyan
        case "story", "movies", "packs": return Palette.gold
        case "navmeshes", "restofworld": return Palette.ok
        case "anim", "minigames": return Palette.cyan
        case "bvh":        return Palette.cyan
        default:           return Palette.textDim
        }
    }

    private func tileIcon(group: CatalogGroup, available: Bool, selected: Bool, locked: Bool) -> String {
        if !available { return "nosign" }
        if locked { return "lock.fill" }
        return selected ? "checkmark.circle.fill" : "circle"
    }

    private func tileDetail(group: CatalogGroup, available: Bool, selected: Bool, size: Int64, count: Int, locked: Bool) -> String {
        if !available { return locked ? "indispensable • absent" : "absent de la source" }
        if locked { return "\(Format.bytes(size)) • \(count) fichiers" }
        if selected { return "\(Format.bytes(size)) • coché" }
        return "\(Format.bytes(size)) • \(count) fichiers"
    }

    private func tileDetailColor(available: Bool, selected: Bool, tint: Color) -> Color {
        if !available { return Palette.textFaint }
        return selected ? tint.opacity(0.95) : Palette.textDim
    }

    private var installedBar: some View {
        Group {
            if store.manifest != nil {
                VStack(spacing: 4) {
                    Rectangle().fill(Palette.stroke).frame(height: 1)
                    HStack(spacing: 5) {
                        Image(systemName: store.status == .ready ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(store.status == .ready ? Palette.ok : Palette.warn)
                        Text(store.isExternalMode
                             ? "Sur le disque : \(store.files.count) archives • \(Format.bytes(store.presentBytes))"
                             : "Installé : \(store.files.count) archives • \(Format.bytes(store.presentBytes))")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                        Spacer(minLength: 4)
                        tinyButton("Vérifier", tint: Palette.ok) {
                            store.refresh()
                            Haptics.tap()
                        }
                        if !store.isExternalMode {
                            tinyButton("SHA-256", tint: Palette.cyan) {
                                store.deepVerify()
                                Haptics.select()
                            }
                            tinyButton("Retirer", tint: Palette.bad) {
                                store.wipeInstalledData()
                                Haptics.select()
                            }
                        }
                    }
                }
                .frame(height: 26)
            }
        }
    }

    private func tinyButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(tint)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(Capsule().fill(tint.opacity(0.14)))
                .overlay(Capsule().stroke(tint.opacity(0.42), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    // MARK: - Écran de progression / résultat

    private var progressLayout: some View {
        GeometryReader { geo in
            let rightWidth: CGFloat = min(292, max(228, geo.size.width * 0.36))
            HStack(alignment: .top, spacing: 10) {
                progressCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                summaryCard
                    .frame(width: rightWidth)
            }
        }
    }

    private var progressCard: some View {
        let p = store.install
        return Card(padding: 10, accent: progressColor(p)) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    SectionTitle(text: store.isExternalMode ? "Jeu sur disque externe" : "Import du jeu")
                    Spacer(minLength: 0)
                    StatusPill(text: progressPill(p), color: progressColor(p), icon: progressIcon(p))
                }

                stepRow(p)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(p.title)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    Spacer(minLength: 4)
                    Text("\(Int(min(1, max(0, p.fraction)) * 100)) %")
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(progressColor(p))
                        .monospacedDigit()
                }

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
                    .frame(height: 8)
                }

                if p.stage == .extracting, p.totalBytes > 0 {
                    HStack {
                        Text("\(Format.bytes(p.writtenBytes)) / \(Format.bytes(p.totalBytes))")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Palette.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        Spacer(minLength: 4)
                        if p.fileCount > 0 {
                            Text("Fichier \(p.fileIndex)/\(p.fileCount)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.cyan)
                                .lineLimit(1)
                        }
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
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(p.stage == .done ? Palette.ok : Palette.textDim)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let report = p.shaderReport ?? (p.stage == .done ? store.shaderReport : nil) {
                    VStack(alignment: .leading, spacing: 3) {
                        reportLine("checkmark.seal.fill",
                                   "Shaders Metal • \(report.chipName) • GPU \(report.gpuFamily) • \(report.durationMs) ms",
                                   Palette.ok)
                        reportLine("square.stack.3d.up.fill",
                                   "Pipelines : \(report.pipelines.joined(separator: " / "))",
                                   Palette.cyan)
                        reportLine("internaldrive.fill",
                                   "Cache \(report.binaryArchiveWritten ? "binaire écrit" : "mémoire seule") • \(Format.bytes(report.cacheBytes))",
                                   Palette.gold)
                        Text("Les shaders Xbox (DXIL/SC) de shaders.rpf ne sont pas exécutables sur Metal : le portage précompile ses équivalents Metal pour cet iPhone.")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(Palette.textFaint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let error = p.error {
                    Text(error)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.bad)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                if p.isBusy {
                    HStack(spacing: 7) {
                        SecondaryButton(title: "Annuler l'import",
                                        systemImage: "stop.fill",
                                        tint: Palette.bad, compact: true) {
                            Haptics.select()
                            store.cancelImport()
                        }
                        .frame(width: 156)
                        Text("Reprise possible : les archives déjà complètes sont réutilisées.")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Palette.textFaint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    HStack(spacing: 6) {
                        SecondaryButton(title: "Choisir une autre source",
                                        systemImage: "folder",
                                        tint: Palette.cyan, compact: true) {
                            store.acknowledgeImportResult()
                            Haptics.tap()
                            app.chooseSourceFromImporter()
                        }
                        SecondaryButton(title: "Retour au menu",
                                        systemImage: "house.fill",
                                        tint: Palette.textDim, compact: true) {
                            if !store.install.isBusy { store.acknowledgeImportResult() }
                            Haptics.tap()
                            app.goHome()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func stepRow(_ p: InstallProgress) -> some View {
        let labels = store.isExternalMode
            ? ["Contrôle", "Shaders", "Prêt"]
            : ["Fichiers", "Manifeste", "Shaders", "Prêt"]
        let active = activeStep(p)
        return HStack(spacing: 4) {
            ForEach(0..<labels.count, id: \.self) { index in
                let done = index < active || p.stage == .done
                let current = index == active && p.stage != .done
                HStack(spacing: 4) {
                    Image(systemName: done ? "checkmark.circle.fill" : (current ? "circle.inset.filled" : "circle"))
                        .font(.system(size: 9, weight: .bold))
                    Text(labels[index].uppercased())
                        .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                        .tracking(0.4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(done ? Palette.ok : (current ? Palette.cyan : Palette.textFaint))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(current ? Palette.cyan.opacity(0.16) : Palette.surfaceHi.opacity(0.55))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(current ? Palette.cyan.opacity(0.6) : Palette.stroke, lineWidth: 1)
                )
            }
        }
    }

    private func activeStep(_ p: InstallProgress) -> Int {
        if store.isExternalMode {
            switch p.stage {
            case .shaders: return 1
            case .done:    return 2
            default:       return 0
            }
        }
        switch p.stage {
        case .validating: return 1
        case .shaders:    return 2
        case .done:       return 3
        default:          return 0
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
                .minimumScaleFactor(0.62)
        }
    }

    private func progressPill(_ p: InstallProgress) -> String {
        switch p.stage {
        case .done:      return "TERMINÉ"
        case .failed:    return "ÉCHEC"
        case .cancelled: return "INTERROMPU"
        case .shaders:   return "SHADERS"
        default:         return "\(Int(min(1, max(0, p.fraction)) * 100)) %"
        }
    }

    private func progressColor(_ p: InstallProgress) -> Color {
        switch p.stage {
        case .done:      return Palette.ok
        case .failed:    return Palette.bad
        case .cancelled: return Palette.warn
        case .shaders:   return Palette.gold
        default:         return Palette.cyan
        }
    }

    private func progressIcon(_ p: InstallProgress) -> String {
        switch p.stage {
        case .done:      return "checkmark.seal.fill"
        case .failed:    return "xmark.octagon.fill"
        case .cancelled: return "pause.circle.fill"
        case .shaders:   return "bolt.fill"
        default:         return "arrow.down.circle.fill"
        }
    }

    private var summaryCard: some View {
        Card(padding: 10, accent: Palette.gold) {
            VStack(alignment: .leading, spacing: 5) {
                SectionTitle(text: "Résumé")

                if let source = store.source {
                    InfoTile(title: "Source",
                             value: source.kind == .zip ? "ZIP • \(source.name)" : "Disque • \(source.name)",
                             tint: Palette.cyan)
                } else if let saved = store.zipSource {
                    InfoTile(title: "Source mémorisée", value: saved.name, tint: Palette.cyan)
                } else {
                    InfoTile(title: "Source", value: "aucune", tint: Palette.warn)
                }

                HStack(spacing: 5) {
                    InfoTile(title: "Sélection",
                             value: "\(store.selectedMatches.count) fichiers",
                             tint: Palette.text)
                    InfoTile(title: "Taille",
                             value: Format.bytes(store.selectedBytes),
                             tint: Palette.cyan)
                }

                HStack(spacing: 5) {
                    InfoTile(title: store.isExternalMode ? "Disque libre" : "Libre",
                             value: Format.bytes(store.freeBytes),
                             tint: Palette.ok)
                    InfoTile(title: store.isExternalMode ? "Sur disque" : "Installé",
                             value: store.status == .ready ? Format.bytes(store.presentBytes) : store.status.label,
                             tint: store.status == .ready ? Palette.ok : Palette.warn)
                }

                if store.install.isFinished {
                    Spacer(minLength: 0)
                    resultActions
                } else {
                    Spacer(minLength: 0)
                    Text(store.isExternalMode
                         ? "Le disque reste la source du jeu : rien n'est copié. Ne le débranchez pas pendant la session."
                         : "Vous pouvez quitter cet écran ou verrouiller l'iPhone : l'import reprendra au fichier suivant.")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Palette.textFaint)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder
    private var resultActions: some View {
        let p = store.install
        if p.stage == .done {
            if store.status == .ready {
                PrimaryButton(title: "JOUER MAINTENANT", systemImage: "play.fill", tint: Palette.ok) {
                    Haptics.select()
                    store.acknowledgeImportResult()
                    if !app.openGameIfReady() {
                        Haptics.tap()
                        app.openImporter()
                    }
                }
            } else {
                SecondaryButton(title: "Vérifier les fichiers",
                                systemImage: "arrow.clockwise",
                                tint: Palette.ok, compact: true) {
                    store.refresh()
                }
            }
        } else if p.stage == .failed || p.stage == .cancelled {
            if store.source != nil {
                PrimaryButton(title: p.stage == .cancelled ? "REPRENDRE L'IMPORT" : "RÉESSAYER",
                              systemImage: "arrow.clockwise",
                              tint: Palette.cyan) {
                    Haptics.select()
                    _ = store.resumeImport()
                }
            } else {
                PrimaryButton(title: "CHOISIR UNE SOURCE", systemImage: "folder.badge.plus", tint: Palette.cyan) {
                    Haptics.select()
                    store.acknowledgeImportResult()
                    app.chooseSourceFromImporter()
                }
            }
        }
    }
}
