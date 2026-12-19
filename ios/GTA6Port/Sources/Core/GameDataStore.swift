import Foundation
import Combine
import CryptoKit

// MARK: - Modèles du manifeste (produit par tools/pack_game_data.py ou l'app)

struct GameManifest: Codable {
    struct Target: Codable {
        var maxExtractedBytes: Int64?
        var underTarget: Bool?
    }

    struct Entry: Codable {
        var path: String
        var size: Int64
        var sha256: String?
        var tier: Int?
        var resumed: Bool?
    }

    var schemaVersion: Int?
    var generatedAt: String?
    var preset: String?
    var presetDescription: String?
    var sourceRoot: String?
    var fileCount: Int?
    var extractedBytes: Int64?
    var target: Target?
    var files: [Entry]
    var notes: [String]?
}

struct GameFileStatus: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let expectedBytes: Int64
    let actualBytes: Int64?
    var present: Bool { actualBytes != nil }
    var sizeOK: Bool { actualBytes == expectedBytes }
    var displayName: String { (path as NSString).lastPathComponent }
}

enum InstallStatus: Equatable {
    case unknown
    case noManifest
    case incomplete(missing: Int, partial: Int)
    case ready
    case verifying(progress: Double)
    case corrupt(String)

    var label: String {
        switch self {
        case .unknown:                 return "NON VÉRIFIÉ"
        case .noManifest:              return "NON INSTALLÉ"
        case .incomplete:              return "INCOMPLET"
        case .ready:                   return "PRÊT"
        case .verifying:               return "VÉRIFICATION"
        case .corrupt:                 return "CORROMPU"
        }
    }
}

// MARK: - Source (dossier ou ZIP) et import sélectif

enum SourceKind: String, Codable {
    case zip
    case folder

    var label: String { self == .zip ? "ZIP" : "Dossier" }
    var icon: String { self == .zip ? "doc.zipper" : "folder.fill" }
}

/// Source choisie dans Fichiers, mémorisée par marque-page security-scoped
/// (survit aux relances) + nom/taille pour l'affichage. Le nom `ZipSource`
/// est conservé pour relire les marque-pages déjà enregistrés.
struct ZipSource: Codable, Equatable {
    var name: String
    var byteSize: Int64
    var path: String
    var bookmark: Data
    var savedAt: String
    var kind: String?

    var sourceKind: SourceKind { SourceKind(rawValue: kind ?? "zip") ?? .zip }
}

/// Fichier du catalogue trouvé dans la source choisie.
struct SourceMatch: Equatable {
    let installPath: String
    let sourcePath: String
    let size: Int64
    let alias: Bool
}

/// Résultat de l'inspection d'un dossier ou d'un ZIP : quels fichiers du
/// catalogue sont présents, sous quel nom et avec quelle taille réelle.
struct SourceState: Equatable {
    let kind: SourceKind
    let name: String
    let path: String
    let matches: [String: SourceMatch]
    let matchedGroups: Set<String>
    let totalMatchedBytes: Int64
    let matchedFileCount: Int
}

enum InstallStage: String, Equatable {
    case idle
    case scanning
    case extracting
    case shaders
    case validating
    case done
    case failed
    case cancelled
}

struct InstallProgress: Equatable {
    var stage: InstallStage = .idle
    var currentName: String = ""
    var fileIndex: Int = 0
    var fileCount: Int = 0
    var writtenBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var fraction: Double = 0
    var message: String = ""
    var error: String? = nil
    var duration: Double = 0
    var shaderReport: ShaderCompileReport? = nil

    var isBusy: Bool {
        switch stage {
        case .scanning, .extracting, .shaders, .validating: return true
        default: return false
        }
    }

    var isFinished: Bool {
        stage == .done || stage == .failed || stage == .cancelled
    }

    var title: String {
        switch stage {
        case .idle:       return "Prêt à importer"
        case .scanning:   return "Analyse de la source…"
        case .extracting: return "Import \(fileIndex)/\(max(1, fileCount))"
        case .shaders:    return "Recompilation des shaders pour iPhone"
        case .validating: return "Vérification des fichiers…"
        case .done:       return "Installation terminée"
        case .failed:     return "Échec de l'installation"
        case .cancelled:  return "Import interrompu"
        }
    }
}

// MARK: - Store

/// Gère `Documents/GameData` : lecture du manifeste, contrôle de présence et
/// de taille de chaque archive, vérification SHA-256 optionnelle, et import
/// sélectif depuis un dossier ou un ZIP choisi dans Fichiers.
///
/// L'utilisateur choisit d'abord la source (dossier du jeu ou ZIP), voit ce
/// que l'app a identifié (catalogue complet `game_catalog.json`), coche ce
/// qu'il veut garder, l'app vérifie l'espace libre de l'iPhone puis n'importe
/// que la sélection (copie en flux depuis le dossier ou extraction en flux
/// depuis le ZIP), écrit le manifeste et recompile les shaders Metal.
final class GameDataStore: ObservableObject {

    static let folderName = "GameData"
    static let manifestName = "manifest.json"

    @Published private(set) var status: InstallStatus = .unknown
    @Published private(set) var manifest: GameManifest?
    @Published private(set) var files: [GameFileStatus] = []
    @Published private(set) var lastCheck: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var presentBytes: Int64 = 0
    @Published private(set) var expectedBytes: Int64 = 0
    @Published private(set) var missingPaths: [String] = []

    /// Source mémorisée (marque-page security-scoped).
    @Published private(set) var zipSource: ZipSource?
    /// Source inspectée (dossier ou ZIP) prête pour le choix des groupes.
    @Published private(set) var source: SourceState?
    /// Racine du dossier du jeu quand il est lu sur place (disque externe) :
    /// aucun fichier n'est copié dans l'app.
    @Published private(set) var externalRoot: URL?
    /// Groupes du catalogue cochés pour le prochain import.
    @Published private(set) var selection: Set<String> = ["core"]
    /// Espace libre (octets) sur le volume de Documents.
    @Published private(set) var freeBytes: Int64 = 0
    /// Avancement de l'import en cours / dernier import.
    @Published private(set) var install = InstallProgress()
    /// Dernier rapport de recompilation des shaders (relu du cache disque).
    @Published private(set) var shaderReport: ShaderCompileReport?

    /// Catalogue complet des fichiers du jeu (embarqué).
    let catalog = GameCatalog.shared

    private var verifyTask: Task<Void, Never>?
    private var importTask: Task<Void, Never>?
    /// Jeton d'accès security-scoped gardé pendant toute la session pour lire
    /// directement le dossier du jeu sur le disque externe.
    private var externalScope: URL?
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let zipSource = "gta6.zipSource"
        static let selection = "gta6.selection"
    }

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var gameDataURL: URL {
        documentsURL.appendingPathComponent(Self.folderName, isDirectory: true)
    }

    var manifestURL: URL {
        gameDataURL.appendingPathComponent(Self.manifestName)
    }

    /// Les shaders compilés sur cet iPhone correspondent-ils à la puce actuelle ?
    var shadersCurrent: Bool {
        ShaderForge.reportIsCurrent(shaderReport)
    }

    /// Vrai quand la source est un dossier lu sur place (disque externe) :
    /// l'app ne copie rien dans Documents/GameData.
    var isExternalMode: Bool { source?.kind == .folder }

    /// URL réelle d'un fichier du catalogue dans la source externe.
    func externalFileURL(for match: SourceMatch) -> URL? {
        externalRoot?.appendingPathComponent(match.sourcePath)
    }

    init() {
        createFolders()
        loadZipSource()
        shaderReport = ShaderForge.loadReport()
        refreshFreeSpace()
    }

    // MARK: Dossiers

    func createFolders() {
        let fm = FileManager.default
        for url in [documentsURL, gameDataURL] {
            if !fm.fileExists(atPath: url.path) {
                try? fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
        }
    }

    func refreshFreeSpace() {
        // En lecture directe, la jauge affiche l'espace du disque externe.
        freeBytes = ZipArchive.availableCapacity(at: externalRoot ?? gameDataURL)
    }

    // MARK: Contrôle

    /// Relit le manifeste et vérifie présence + taille de chaque fichier.
    /// Ne hache rien : instantané même sur 80 Go.
    func refresh() {
        lastCheck = Date()
        refreshFreeSpace()

        if isExternalMode {
            refreshExternal()
            return
        }

        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            manifest = nil
            files = []
            missingPaths = []
            presentBytes = 0
            expectedBytes = 0
            status = .noManifest
            return
        }

        do {
            let data = try Data(contentsOf: manifestURL)
            let decoded = try JSONDecoder().decode(GameManifest.self, from: data)
            manifest = decoded
            lastError = nil

            var rows: [GameFileStatus] = []
            var missing: [String] = []
            var present: Int64 = 0
            var expected: Int64 = 0

            for entry in decoded.files {
                let url = gameDataURL.appendingPathComponent(entry.path)
                let size = Self.fileSize(url)
                rows.append(GameFileStatus(path: entry.path,
                                           expectedBytes: entry.size,
                                           actualBytes: size))
                expected += entry.size
                if let size {
                    present += size
                } else {
                    missing.append(entry.path)
                }
            }

            files = rows.sorted { $0.expectedBytes > $1.expectedBytes }
            missingPaths = missing
            presentBytes = present
            expectedBytes = expected

            let partial = rows.filter { $0.present && !$0.sizeOK }.count
            if missing.isEmpty && partial == 0 {
                status = .ready
            } else {
                status = .incomplete(missing: missing.count, partial: partial)
            }
        } catch {
            lastError = "Manifeste illisible : \(error.localizedDescription)"
            status = .corrupt(error.localizedDescription)
            files = []
            missingPaths = []
        }
    }

    /// Contrôle en lecture directe : chaque fichier du catalogue trouvé dans la
    /// source externe est vérifié (présence + taille). Le groupe « Monde &
    /// moteur » doit être complet pour que l'état passe à PRÊT.
    private func refreshExternal() {
        guard let state = source, let root = externalRoot else {
            manifest = nil
            files = []
            missingPaths = []
            presentBytes = 0
            expectedBytes = 0
            status = .noManifest
            return
        }

        let matches = Array(state.matches.values)
        var rows: [GameFileStatus] = []
        var missing: [String] = []
        var present: Int64 = 0
        var expected: Int64 = 0

        for match in matches {
            let actual = Self.fileSize(root.appendingPathComponent(match.sourcePath))
            rows.append(GameFileStatus(path: match.installPath,
                                       expectedBytes: match.size,
                                       actualBytes: actual))
            expected += match.size
            if let actual {
                present += actual
            } else {
                missing.append(match.installPath)
            }
        }

        // Le groupe « Monde & moteur » doit être présent en entier.
        if let core = catalog.group("core") {
            for file in core.files where state.matches[file.path] == nil {
                if !missing.contains(file.path) { missing.append(file.path) }
            }
        }

        let partial = rows.filter { $0.present && !$0.sizeOK }.count
        files = rows.sorted { $0.expectedBytes > $1.expectedBytes }
        missingPaths = missing
        presentBytes = present
        expectedBytes = expected
        lastError = nil
        manifest = GameManifest(schemaVersion: 1,
                                generatedAt: ISO8601DateFormatter().string(from: Date()),
                                preset: "external",
                                presetDescription: "Lecture directe sur disque externe (aucune copie)",
                                sourceRoot: state.name,
                                fileCount: matches.count,
                                extractedBytes: expected,
                                target: nil,
                                files: matches.map {
                                    GameManifest.Entry(path: $0.installPath,
                                                       size: $0.size,
                                                       sha256: nil,
                                                       tier: nil,
                                                       resumed: nil)
                                },
                                notes: ["Source externe : \(state.name). Aucun fichier copié dans l'app."])
        status = (missing.isEmpty && partial == 0 && !matches.isEmpty)
            ? .ready
            : .incomplete(missing: missing.count, partial: partial)
    }

    /// Vérification profonde : recalcule le SHA-256 de chaque archive qui a
    /// une empreinte dans le manifeste. Opération lente → à lancer à la demande.
    func deepVerify() {
        verifyTask?.cancel()
        if isExternalMode {
            lastError = "Lecture directe : le catalogue ne contient pas d'empreintes SHA-256. « Vérifier » contrôle la présence et la taille des fichiers sur le disque."
            refresh()
            return
        }
        guard let manifest, !manifest.files.isEmpty else {
            status = .noManifest
            return
        }
        let entries = manifest.files.filter { $0.sha256 != nil }
        guard !entries.isEmpty else {
            lastError = "Aucune empreinte SHA-256 dans ce manifeste (import personnalisé) : utilisez « Vérifier » (présence + taille)."
            refresh()
            return
        }
        status = .verifying(progress: 0)
        let base = gameDataURL

        verifyTask = Task.detached(priority: .utility) { [weak self] in
            var mismatches: [String] = []
            for (index, entry) in entries.enumerated() {
                if Task.isCancelled { return }
                guard let expected = entry.sha256 else { continue }
                let url = base.appendingPathComponent(entry.path)
                guard let actual = try? Self.sha256(of: url) else {
                    mismatches.append("\(entry.path) (absent)")
                    continue
                }
                if actual.lowercased() != expected.lowercased() {
                    mismatches.append("\(entry.path) (SHA-256 différent)")
                }
                let progress = Double(index + 1) / Double(entries.count)
                await MainActor.run { [weak self] in
                    self?.status = .verifying(progress: progress)
                }
            }
            let failures = mismatches
            await MainActor.run { [weak self] in
                guard let self else { return }
                if failures.isEmpty {
                    self.status = .ready
                    self.lastError = nil
                } else {
                    let summary = failures.joined(separator: ", ")
                    self.lastError = "Fichiers corrompus : " + summary
                    self.status = .corrupt(summary)
                }
                self.lastCheck = Date()
            }
        }
    }

    func cancelDeepVerify() {
        verifyTask?.cancel()
        verifyTask = nil
        refresh()
    }

    // MARK: Marque-page de la source

    private func loadZipSource() {
        guard let data = defaults.data(forKey: Keys.zipSource),
              let saved = try? JSONDecoder().decode(ZipSource.self, from: data) else {
            zipSource = nil
            return
        }
        zipSource = saved
    }

    /// Résout le marque-page mémorisé en URL utilisable (security-scoped).
    func resolveZipSourceURL() -> URL? {
        guard let saved = zipSource else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: saved.bookmark,
                        options: [.withoutUI],
                        relativeTo: nil,
                        bookmarkDataIsStale: &stale)
    }

    /// Oublie la source mémorisée (les fichiers déjà installés restent).
    func forgetZipSource() {
        guard !install.isBusy else { return }
        deactivateExternalScope()
        defaults.removeObject(forKey: Keys.zipSource)
        defaults.removeObject(forKey: Keys.selection)
        zipSource = nil
        source = nil
        selection = ["core"]
        lastError = nil
        refresh()
    }

    /// Garde l'accès security-scoped au dossier du disque externe pendant
    /// toute la session (lecture directe des archives).
    private func activateExternalScope(_ url: URL) {
        deactivateExternalScope()
        _ = url.startAccessingSecurityScopedResource()
        externalScope = url
        externalRoot = url
    }

    private func deactivateExternalScope() {
        if let scope = externalScope {
            scope.stopAccessingSecurityScopedResource()
        }
        externalScope = nil
        externalRoot = nil
    }

    private func saveSelection() {
        defaults.set(Array(selection), forKey: Keys.selection)
    }

    // MARK: Inspection de la source (dossier ou ZIP)

    /// Recharge la source mémorisée (marque-page) au lancement / à l'ouverture
    /// de l'écran, pour retrouver la sélection et permettre « Reprendre ».
    func restoreSourceIfNeeded() {
        guard source == nil, !install.isBusy, let url = resolveZipSourceURL() else { return }
        stageSource(url: url, restoreSavedSelection: true)
    }

    /// Inspecte un dossier ou un ZIP choisi dans Fichiers : identifie les
    /// fichiers du catalogue présents, mémorise le chemin et prépare la
    /// sélection par défaut selon l'espace libre.
    func stageSource(url: URL, restoreSavedSelection: Bool = false) {
        guard !install.isBusy else { return }
        lastError = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        let kind: SourceKind = isDirectory ? .folder : .zip

        var found: [String: SourceMatch] = [:]
        do {
            if isDirectory {
                // Le dossier choisi peut être la racine du jeu ou contenir un
                // unique sous-dossier « game » (arborescence PC d'origine).
                var bases: [(URL, String)] = [(url, "")]
                let nested = url.appendingPathComponent("game", isDirectory: true)
                var nestedIsDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: nested.path, isDirectory: &nestedIsDir),
                   nestedIsDir.boolValue {
                    bases.append((nested, "game/"))
                }
                for group in catalog.groups {
                    for file in group.files {
                        let candidates = (file.aliases ?? []) + [file.path]
                        search: for (base, prefix) in bases {
                            for candidate in candidates {
                                let candidateURL = base.appendingPathComponent(candidate)
                                guard let size = Self.fileSize(candidateURL) else { continue }
                                found[file.path] = SourceMatch(installPath: file.path,
                                                               sourcePath: prefix + candidate,
                                                               size: size,
                                                               alias: candidate != file.path)
                                break search
                            }
                        }
                    }
                }
            } else {
                let archive = try ZipArchive(url: url)
                let plan = try archive.makePlan(requireGamePackage: false)
                var byPath: [String: PlannedEntry] = [:]
                for item in plan {
                    byPath[item.relativePath.lowercased()] = item
                }
                for group in catalog.groups {
                    for file in group.files {
                        let candidates = (file.aliases ?? []) + [file.path]
                        for candidate in candidates {
                            guard let planned = byPath[candidate.lowercased()] else { continue }
                            found[file.path] = SourceMatch(installPath: file.path,
                                                           sourcePath: planned.relativePath,
                                                           size: planned.size,
                                                           alias: candidate != file.path)
                            break
                        }
                    }
                }
            }
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return
        }

        guard !found.isEmpty else {
            lastError = "Aucun fichier du jeu reconnu dans « \(url.lastPathComponent) ». Choisissez le dossier du jeu ou un ZIP qui contient les archives .rpf."
            return
        }

        if let bookmark = try? url.bookmarkData(options: .minimalBookmark,
                                                includingResourceValuesForKeys: nil,
                                                relativeTo: nil) {
            let size: Int64 = isDirectory ? 0 : (Self.fileSize(url) ?? 0)
            let saved = ZipSource(name: url.lastPathComponent,
                                  byteSize: size,
                                  path: url.path,
                                  bookmark: bookmark,
                                  savedAt: ISO8601DateFormatter().string(from: Date()),
                                  kind: kind.rawValue)
            zipSource = saved
            if let data = try? JSONEncoder().encode(saved) {
                defaults.set(data, forKey: Keys.zipSource)
            }
        }

        let matchedGroups = Set(catalog.groups.filter { group in
            group.files.contains { found[$0.path] != nil }
        }.map { $0.id })

        let state = SourceState(kind: kind,
                                name: url.lastPathComponent,
                                path: url.path,
                                matches: found,
                                matchedGroups: matchedGroups,
                                totalMatchedBytes: found.values.reduce(Int64(0)) { $0 + $1.size },
                                matchedFileCount: found.count)
        source = state
        if isDirectory {
            // Lecture directe : on garde l'accès au dossier (disque externe).
            activateExternalScope(url)
        } else {
            deactivateExternalScope()
        }
        install = InstallProgress()
        lastError = nil
        refreshFreeSpace()
        lastError = nil
        refresh()

        if restoreSavedSelection, let saved = defaults.stringArray(forKey: Keys.selection) {
            let valid = Set(saved).intersection(matchedGroups).union(["core"])
            selection = valid
        } else {
            autoSelect()
        }
    }

    // MARK: Sélection (ce que l'utilisateur veut garder)

    func matches(for group: CatalogGroup, in state: SourceState? = nil) -> [SourceMatch] {
        guard let state = state ?? source else { return [] }
        return group.files.compactMap { state.matches[$0.path] }
    }

    func groupSize(_ group: CatalogGroup, in state: SourceState? = nil) -> Int64 {
        matches(for: group, in: state).reduce(Int64(0)) { $0 + $1.size }
    }

    func groupSize(_ id: String, in state: SourceState? = nil) -> Int64 {
        guard let group = catalog.group(id) else { return 0 }
        return groupSize(group, in: state)
    }

    func isGroupAvailable(_ id: String) -> Bool {
        source?.matchedGroups.contains(id) ?? false
    }

    func isGroupSelected(_ id: String) -> Bool {
        id == "core" || selection.contains(id)
    }

    /// Fichiers de la sélection (le cœur « Monde & moteur » est toujours inclus).
    var selectedMatches: [SourceMatch] {
        guard let state = source else { return [] }
        var result: [SourceMatch] = []
        var seen = Set<String>()
        for group in catalog.groups where group.id == "core" || selection.contains(group.id) {
            for match in matches(for: group, in: state) where seen.insert(match.installPath).inserted {
                result.append(match)
            }
        }
        return result.sorted { $0.installPath < $1.installPath }
    }

    var selectedBytes: Int64 {
        selectedMatches.reduce(Int64(0)) { $0 + $1.size }
    }

    /// Octets restant à écrire (les fichiers déjà complets sont sautés).
    /// En lecture directe, rien n'est écrit : zéro octet à prévoir.
    var requiredAdditionalBytes: Int64 {
        if isExternalMode { return 0 }
        return Self.additionalBytes(for: selectedMatches, base: gameDataURL)
    }

    /// Marge de sécurité pour les écritures (manifeste, cache shaders).
    var selectionMarginBytes: Int64 { 300_000_000 }

    var fitsStorage: Bool {
        if isExternalMode { return true }
        if requiredAdditionalBytes == 0 { return true }
        // Capacité inconnue (0) : on ne bloque pas, l'écriture échouera
        // proprement si la place manque réellement.
        if freeBytes <= 0 { return true }
        return freeBytes >= requiredAdditionalBytes + selectionMarginBytes
    }

    var isSelectionReady: Bool {
        source != nil && selection.contains("core") && !selectedMatches.isEmpty
    }

    func toggleGroup(_ id: String) {
        guard id != "core" else { return }
        if selection.contains(id) {
            selection.remove(id)
        } else {
            selection.insert(id)
        }
        saveSelection()
    }

    /// Sélection par défaut : cœur + tout ce qui tient dans l'espace libre
    /// (audio d'abord, puis scénario, cinématiques, navigation, etc.).
    func autoSelect() {
        guard let state = source else {
            selection = ["core"]
            return
        }
        if state.kind == .folder {
            // Lecture directe : la place n'a plus d'importance, tout ce que la
            // source contient peut être coché.
            selection = state.matchedGroups.union(["core"])
            saveSelection()
            return
        }
        refreshFreeSpace()
        var picked: Set<String> = ["core"]
        var used = groupSize("core", in: state)
        let budget = max(0, freeBytes - selectionMarginBytes)
        for group in catalog.groups where group.id != "core" {
            guard group.id != "bvh" && group.id != "platform" else { continue }
            guard state.matchedGroups.contains(group.id) else { continue }
            let size = groupSize(group, in: state)
            if size > 0 && used + size <= budget {
                picked.insert(group.id)
                used += size
            }
        }
        selection = picked
        saveSelection()
    }

    /// Tout ce que la source contient (y compris caches BVH4 / fichiers Xbox).
    func selectAllAvailable() {
        guard let state = source else { return }
        selection = state.matchedGroups.union(["core"])
        saveSelection()
    }

    /// Cœur + audio uniquement (si présents dans la source).
    func selectEssentials() {
        selection = ["core", "audio"]
        saveSelection()
    }

    // MARK: Import de la sélection

    /// Lance (ou reprend) l'import des fichiers cochés depuis la source
    /// mémorisée : copie en flux depuis un dossier ou extraction en flux depuis
    /// un ZIP, écriture du manifeste, puis recompilation des shaders iPhone.
    @discardableResult
    func beginSelectedImport() -> Bool {
        guard !install.isBusy else { return false }
        if source == nil { restoreSourceIfNeeded() }
        guard let state = source else {
            lastError = "Choisissez d'abord un dossier ou un ZIP du jeu dans Fichiers."
            return false
        }
        guard selection.contains("core") else {
            lastError = "Le groupe « Monde & moteur » est indispensable."
            return false
        }
        let picked = selectedMatches
        guard !picked.isEmpty else {
            lastError = "Aucun fichier sélectionné n'est présent dans la source."
            return false
        }
        // Dossier choisi (disque externe) : lecture directe, aucune copie.
        if state.kind == .folder {
            return startExternalRun(state: state, picked: picked)
        }
        refreshFreeSpace()
        let remaining = Self.additionalBytes(for: picked, base: gameDataURL)
        if freeBytes > 0 && remaining > 0 && freeBytes < remaining + selectionMarginBytes {
            lastError = "Espace insuffisant : il faut \(Format.bytes(remaining + selectionMarginBytes)) libres sur l'iPhone (libre : \(Format.bytes(freeBytes))). Décochez des groupes ou libérez de la place."
            return false
        }

        let chosenGroups = catalog.groups.filter { $0.id == "core" || selection.contains($0.id) }
        let presetDesc = "Sélection personnalisée : " + chosenGroups.map { $0.title }.joined(separator: ", ")
        let notes = [
            "Installé depuis \(state.kind == .zip ? "un ZIP" : "un dossier") choisi dans Fichiers : \(state.name).",
            "Seuls les groupes cochés ont été importés (\(picked.count) fichiers sur \(state.matchedFileCount) reconnus dans la source).",
            "Contrôle : présence + taille ; SHA-256 seulement si le manifeste fournit des empreintes.",
            "Les shaders Xbox (DXIL/SC) de shaders.rpf ne sont pas exécutables sur Metal : le portage précompile ses équivalents Metal sur l'iPhone."
        ]
        let manifest = GameManifest(schemaVersion: 1,
                                    generatedAt: ISO8601DateFormatter().string(from: Date()),
                                    preset: "custom",
                                    presetDescription: presetDesc,
                                    sourceRoot: state.name,
                                    fileCount: picked.count,
                                    extractedBytes: picked.reduce(Int64(0)) { $0 + $1.size },
                                    target: nil,
                                    files: picked.map {
                                        GameManifest.Entry(path: $0.installPath,
                                                           size: $0.size,
                                                           sha256: nil,
                                                           tier: nil,
                                                           resumed: nil)
                                    },
                                    notes: notes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let manifestData = try? encoder.encode(manifest) else {
            lastError = "Impossible de préparer le manifeste."
            return false
        }

        lastError = nil
        verifyTask?.cancel()
        verifyTask = nil
        let url = resolveZipSourceURL() ?? URL(fileURLWithPath: state.path)
        let kind = state.kind
        let base = gameDataURL
        let manifestURL = base.appendingPathComponent(Self.manifestName)
        let started = Date()
        let scoped = url.startAccessingSecurityScopedResource()

        install = InstallProgress(stage: .extracting,
                                  message: "Préparation de l'import (\(picked.count) fichiers, \(Format.bytes(remaining))…)")

        importTask = Task.detached(priority: .userInitiated) { [weak self] in
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let archive: ZipArchive?
                var planByPath: [String: PlannedEntry] = [:]
                if kind == .zip {
                    let opened = try ZipArchive(url: url)
                    let plan = try opened.makePlan(requireGamePackage: false)
                    for item in plan {
                        planByPath[item.relativePath] = item
                    }
                    archive = opened
                } else {
                    archive = nil
                }

                let total = picked.reduce(Int64(0)) { $0 + $1.size }
                var doneBase = Self.completedBytes(of: picked, base: base)
                await self?.updateInstall { p in
                    p.stage = .extracting
                    p.fileCount = picked.count
                    p.totalBytes = total
                    p.writtenBytes = doneBase
                    p.fraction = total > 0 ? Double(doneBase) / Double(total) : 0
                    p.message = kind == .zip
                        ? "Extraction en flux du ZIP vers Documents/GameData…"
                        : "Copie en flux du dossier vers Documents/GameData…"
                }

                for (index, match) in picked.enumerated() {
                    if Task.isCancelled { throw ZipError.cancelled }
                    let dest = base.appendingPathComponent(match.installPath)
                    await self?.updateInstall { p in
                        p.fileIndex = index + 1
                        p.currentName = match.installPath
                    }
                    if Self.fileSize(dest) == match.size {
                        // Déjà importé (reprise) : sauté.
                        doneBase += match.size
                        await self?.updateInstall { p in
                            p.writtenBytes = doneBase
                            p.fraction = total > 0 ? min(1, Double(doneBase) / Double(total)) : 0
                        }
                        continue
                    }
                    var lastTick = Date.distantPast
                    let baseOffset = doneBase
                    let report: (Int64) -> Void = { written in
                        let now = Date()
                        if now.timeIntervalSince(lastTick) >= 0.2 || written >= match.size {
                            lastTick = now
                            let done = baseOffset + written
                            let fraction = total > 0 ? min(1, Double(done) / Double(total)) : 0
                            Task { @MainActor [weak self] in
                                self?.updateInstall { p in
                                    p.writtenBytes = done
                                    p.fraction = fraction
                                }
                            }
                        }
                    }
                    if kind == .zip {
                        guard let opened = archive, let planned = planByPath[match.sourcePath] else {
                            throw ZipError.invalid("\(match.sourcePath) introuvable dans le ZIP.")
                        }
                        try opened.extract(planned.entry,
                                           to: dest,
                                           isCancelled: { Task.isCancelled },
                                           progress: report)
                    } else {
                        try Self.copyFile(from: url.appendingPathComponent(match.sourcePath),
                                          to: dest,
                                          expected: match.size,
                                          isCancelled: { Task.isCancelled },
                                          progress: report)
                    }
                    doneBase += match.size
                }

                // Manifeste écrit en dernier : GameData n'est « prêt » qu'à la fin.
                await self?.updateInstall { p in
                    p.stage = .validating
                    p.fraction = 1
                    p.writtenBytes = total
                    p.currentName = ""
                    p.message = "Écriture du manifeste et contrôle des tailles…"
                }
                try manifestData.write(to: manifestURL, options: .atomic)

                let filesReady: Bool = await MainActor.run { [weak self] in
                    self?.refresh()
                    return self?.status == .ready
                }

                // Étape « Recompiler les shaders pour iPhone ».
                await self?.updateInstall { p in
                    p.stage = .shaders
                    p.fraction = 0
                    p.message = "Précompilation Metal pour \(DeviceCapabilities.shared.chip.chipName)…"
                }
                let shadersURL = base.appendingPathComponent("shaders.rpf")
                let result = ShaderForge.compile(shadersArchiveURL: shadersURL) { fraction, label in
                    Task { @MainActor [weak self] in
                        self?.updateInstall { p in
                            p.fraction = fraction
                            p.message = label
                        }
                    }
                }
                let elapsed = Date().timeIntervalSince(started)

                switch result {
                case .success(let report):
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.shaderReport = report
                        var done = InstallProgress(stage: .done,
                                                   fileCount: picked.count,
                                                   writtenBytes: total,
                                                   totalBytes: total,
                                                   fraction: 1,
                                                   message: report.binaryArchiveWritten
                                                       ? "Fichiers importés + shaders Metal précompilés (cache binaire écrit)."
                                                       : "Fichiers importés + shaders Metal précompilés.",
                                                   duration: elapsed,
                                                   shaderReport: report)
                        if !filesReady {
                            done.stage = .failed
                            done.error = "Fichiers copiés mais manifeste incomplet : relancez l'import."
                        }
                        self.install = done
                        self.install.fraction = 1
                        self.lastCheck = Date()
                        self.refreshFreeSpace()
                    }
                case .failure(let error):
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.install = InstallProgress(stage: filesReady ? .done : .failed,
                                                       fileCount: picked.count,
                                                       writtenBytes: total,
                                                       totalBytes: total,
                                                       fraction: 1,
                                                       message: "Fichiers importés. Shaders non recompilés.",
                                                       error: error.localizedDescription,
                                                       duration: elapsed,
                                                       shaderReport: self.shaderReport)
                        self.lastCheck = Date()
                    }
                }
            } catch let zipError as ZipError {
                if case .cancelled = zipError {
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.refresh()
                        let p = InstallProgress(stage: .cancelled,
                                                fileCount: self.install.fileCount,
                                                writtenBytes: self.install.writtenBytes,
                                                totalBytes: self.install.totalBytes,
                                                fraction: self.install.fraction,
                                                message: "Import interrompu. Relancez-le : les fichiers déjà complets sont réutilisés.")
                        self.install = p
                    }
                } else {
                    await self?.failImport(zipError.localizedDescription, elapsed: Date().timeIntervalSince(started))
                }
            } catch {
                await self?.failImport("Import impossible : \(error.localizedDescription)",
                                       elapsed: Date().timeIntervalSince(started))
            }
        }
        return true
    }

    /// Lecture directe depuis un dossier (disque externe branché à l'iPhone) :
    /// contrôle de compatibilité (présence + taille), puis recompilation des
    /// shaders Metal. Aucun fichier n'est copié dans Documents/GameData.
    @discardableResult
    private func startExternalRun(state: SourceState, picked: [SourceMatch]) -> Bool {
        guard let root = externalRoot else {
            lastError = "Le disque du jeu n'est plus accessible. Rebranchez-le et choisissez à nouveau le dossier du jeu."
            return false
        }
        let shadersMatch = state.matches["shaders.rpf"]
        let shadersURL = shadersMatch.flatMap { externalFileURL(for: $0) }
        let total = picked.reduce(Int64(0)) { $0 + $1.size }
        lastError = nil
        verifyTask?.cancel()
        verifyTask = nil
        let started = Date()

        install = InstallProgress(stage: .validating,
                                  fileCount: picked.count,
                                  totalBytes: total,
                                  fraction: 0,
                                  message: "Contrôle des fichiers sur le disque externe (aucune copie)…")

        importTask = Task.detached(priority: .userInitiated) { [weak self] in
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }

            var missing: [String] = []
            var modified: [String] = []
            for match in picked {
                let size = Self.fileSize(root.appendingPathComponent(match.sourcePath))
                if size == nil {
                    missing.append(match.installPath)
                } else if size != match.size {
                    modified.append(match.installPath)
                }
            }
            if !missing.isEmpty || !modified.isEmpty {
                let detail = (missing + modified).prefix(3).joined(separator: ", ")
                await self?.failImport("Fichiers introuvables ou modifiés sur le disque : \(detail). Rebranchez le disque et resélectionnez le dossier.",
                                       elapsed: Date().timeIntervalSince(started))
                return
            }

            await MainActor.run { [weak self] in
                self?.refresh()
            }

            await self?.updateInstall { p in
                p.stage = .shaders
                p.fraction = 0
                p.message = "Précompilation Metal pour \(DeviceCapabilities.shared.chip.chipName)…"
            }
            let result = ShaderForge.compile(shadersArchiveURL: shadersURL) { fraction, label in
                Task { @MainActor [weak self] in
                    self?.updateInstall { p in
                        p.fraction = fraction
                        p.message = label
                    }
                }
            }
            let elapsed = Date().timeIntervalSince(started)

            switch result {
            case .success(let report):
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.shaderReport = report
                    let bytes = self.selectedBytes
                    self.install = InstallProgress(stage: .done,
                                                   fileCount: picked.count,
                                                   writtenBytes: bytes,
                                                   totalBytes: bytes,
                                                   fraction: 1,
                                                   message: "Jeu lu sur le disque externe (aucune copie) + shaders Metal prêts pour \(report.chipName).",
                                                   duration: elapsed,
                                                   shaderReport: report)
                    self.lastCheck = Date()
                    self.refreshFreeSpace()
                }
            case .failure(let error):
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    let bytes = self.selectedBytes
                    self.install = InstallProgress(stage: .done,
                                                   fileCount: picked.count,
                                                   writtenBytes: bytes,
                                                   totalBytes: bytes,
                                                   fraction: 1,
                                                   message: "Jeu lu sur le disque externe. Shaders non recompilés.",
                                                   error: error.localizedDescription,
                                                   duration: elapsed,
                                                   shaderReport: self.shaderReport)
                    self.lastCheck = Date()
                }
            }
        }
        return true
    }

    /// Relance l'import de la sélection mémorisée. Retourne `false` si la
    /// source n'est plus résoluble.
    @discardableResult
    func resumeImport() -> Bool {
        guard !install.isBusy else { return true }
        if source == nil { restoreSourceIfNeeded() }
        guard source != nil else {
            if lastError == nil {
                lastError = "Source introuvable — choisissez à nouveau le dossier ou le ZIP dans Fichiers."
            }
            return false
        }
        return beginSelectedImport()
    }

    func cancelImport() {
        importTask?.cancel()
    }

    /// Abandonne la source en attente (sans toucher aux fichiers installés).
    func cancelSource() {
        guard !install.isBusy else { return }
        deactivateExternalScope()
        source = nil
        install = InstallProgress()
        lastError = nil
        refresh()
    }

    private func failImport(_ message: String, elapsed: Double) async {
        await MainActor.run { [weak self] in
            guard let self else { return }
            self.refresh()
            self.lastError = message
            var p = self.install
            p.stage = .failed
            p.error = message
            p.duration = elapsed
            p.message = ""
            self.install = p
        }
    }

    /// Supprime toutes les données extraites + le cache de shaders. En lecture
    /// directe, le disque externe n'est jamais modifié : seuls le cache de
    /// shaders et l'état affiché sont réinitialisés.
    func wipeInstalledData() {
        guard !install.isBusy else { return }
        verifyTask?.cancel()
        verifyTask = nil
        if !isExternalMode {
            try? FileManager.default.removeItem(at: gameDataURL)
            createFolders()
        }
        ShaderForge.removeArtifacts()
        shaderReport = nil
        install = InstallProgress()
        lastError = nil
        refresh()
    }

    /// Remet l'état d'import à zéro (affichage), sans toucher aux fichiers.
    func acknowledgeImportResult() {
        guard !install.isBusy else { return }
        if install.isFinished { install = InstallProgress() }
    }

    @MainActor
    private func updateInstall(_ mutate: (inout InstallProgress) -> Void) {
        var copy = install
        mutate(&copy)
        install = copy
    }

    // MARK: Copie en flux (source dossier)

    static func copyFile(from source: URL,
                         to destination: URL,
                         expected: Int64?,
                         isCancelled: () -> Bool,
                         progress: (Int64) -> Void) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        guard fm.createFile(atPath: destination.path, contents: nil, attributes: nil) else {
            throw ZipError.io("Impossible de créer \(destination.lastPathComponent) (espace disque ?)")
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: destination)
        var written: Int64 = 0
        do {
            while true {
                if isCancelled() { throw ZipError.cancelled }
                let chunk = try input.read(upToCount: 8 * 1024 * 1024) ?? Data()
                if chunk.isEmpty { break }
                try output.write(contentsOf: chunk)
                written += Int64(chunk.count)
                progress(written)
            }
            try output.close()
        } catch {
            try? output.close()
            try? fm.removeItem(at: destination)
            throw error
        }
        if let expected, written != expected {
            try? fm.removeItem(at: destination)
            throw ZipError.io("Copie incomplète de \(source.lastPathComponent) (\(written) / \(expected) octets).")
        }
    }

    // MARK: Aide import / tailles

    static func additionalBytes(for matches: [SourceMatch], base: URL) -> Int64 {
        matches.reduce(Int64(0)) { partial, match in
            let dest = base.appendingPathComponent(match.installPath)
            if Self.fileSize(dest) == match.size { return partial }
            return partial + match.size
        }
    }

    static func completedBytes(of matches: [SourceMatch], base: URL) -> Int64 {
        matches.reduce(Int64(0)) { partial, match in
            let dest = base.appendingPathComponent(match.installPath)
            if Self.fileSize(dest) == match.size { return partial + match.size }
            return partial
        }
    }

    // MARK: Aide

    static func fileSize(_ url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func formattedBytes(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useGB, .useMB]
        return f.string(fromByteCount: bytes)
    }
}
