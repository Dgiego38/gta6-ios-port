import Foundation
import Combine
import CryptoKit

// MARK: - Modèles du manifeste (produit par tools/pack_game_data.py)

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

// MARK: - Import du ZIP du jeu

/// Source ZIP choisie dans l'app Fichiers, mémorisée par marque-page
/// security-scoped (survit aux relances) + nom/taille pour l'affichage.
struct ZipSource: Codable, Equatable {
    var name: String
    var byteSize: Int64
    var path: String
    var bookmark: Data
    var savedAt: String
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
        case .scanning:   return "Analyse du ZIP…"
        case .extracting: return "Décompression \(fileIndex)/\(max(1, fileCount))"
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
/// direct d'un ZIP choisi dans Fichiers (décompression en flux + recompilation
/// des shaders Metal pour l'iPhone).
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

    /// ZIP source mémorisé (marque-page security-scoped).
    @Published private(set) var zipSource: ZipSource?
    /// Avancement de l'import en cours / dernier import.
    @Published private(set) var install = InstallProgress()
    /// Dernier rapport de recompilation des shaders (relu du cache disque).
    @Published private(set) var shaderReport: ShaderCompileReport?

    private var verifyTask: Task<Void, Never>?
    private var importTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let zipSource = "gta6.zipSource"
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

    init() {
        createFolders()
        loadZipSource()
        shaderReport = ShaderForge.loadReport()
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

    // MARK: Contrôle

    /// Relit le manifeste et vérifie présence + taille de chaque fichier.
    /// Ne hache rien : instantané même sur 80 Go.
    func refresh() {
        lastCheck = Date()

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

    /// Vérification profonde : recalcule le SHA-256 de chaque archive.
    /// Opération lente (lecture intégrale) → à lancer manuellement.
    func deepVerify() {
        verifyTask?.cancel()
        guard let manifest, !manifest.files.isEmpty else {
            status = .noManifest
            return
        }
        status = .verifying(progress: 0)
        let base = gameDataURL
        let entries = manifest.files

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

    // MARK: Marque-page du ZIP source

    private func loadZipSource() {
        guard let data = defaults.data(forKey: Keys.zipSource),
              let source = try? JSONDecoder().decode(ZipSource.self, from: data) else {
            zipSource = nil
            return
        }
        zipSource = source
    }

    /// Résout le marque-page mémorisé en URL utilisable (security-scoped).
    func resolveZipSourceURL() -> URL? {
        guard let source = zipSource else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: source.bookmark,
                        options: [.withoutUI],
                        relativeTo: nil,
                        bookmarkDataIsStale: &stale)
    }

    /// Oublie le ZIP source mémorisé (les fichiers déjà extraits restent).
    func forgetZipSource() {
        defaults.removeObject(forKey: Keys.zipSource)
        zipSource = nil
    }

    // MARK: Import direct du ZIP (Fichiers → GameData + shaders iPhone)

    /// Démarre (ou reprend) l'installation depuis un ZIP choisi dans Fichiers.
    /// Le ZIP n'est pas copié : il est lu en flux (stored/deflate, ZIP64),
    /// décompressé directement dans `Documents/GameData` (manifeste en
    /// dernier), vérifié, puis les shaders Metal sont recompilés pour l'iPhone.
    func startImport(from url: URL) {
        guard !install.isBusy else { return }
        verifyTask?.cancel()
        verifyTask = nil
        lastError = nil

        let scoped = url.startAccessingSecurityScopedResource()

        // Mémorise le chemin (marque-page security-scoped) dès la sélection.
        if let bookmark = try? url.bookmarkData(options: .minimalBookmark,
                                                includingResourceValuesForKeys: nil,
                                                relativeTo: nil) {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            let source = ZipSource(name: url.lastPathComponent,
                                   byteSize: size,
                                   path: url.path,
                                   bookmark: bookmark,
                                   savedAt: ISO8601DateFormatter().string(from: Date()))
            zipSource = source
            if let data = try? JSONEncoder().encode(source) {
                defaults.set(data, forKey: Keys.zipSource)
            }
        }

        install = InstallProgress(stage: .scanning, message: "Lecture du ZIP : \(url.lastPathComponent)…")
        let base = gameDataURL
        let started = Date()

        importTask = Task.detached(priority: .userInitiated) { [weak self] in
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let archive = try ZipArchive(url: url)
                let plan = try archive.makePlan()
                let total = plan.reduce(Int64(0)) { $0 + $1.size }

                // Reprise : les fichiers déjà complets (même taille) sont sautés.
                var alreadyComplete: Int64 = 0
                for item in plan {
                    let dest = base.appendingPathComponent(item.relativePath)
                    if Self.fileSize(dest) == item.size {
                        alreadyComplete += item.size
                    }
                }
                let remaining = max(0, total - alreadyComplete)
                let margin: Int64 = 256 * 1024 * 1024
                let free = ZipArchive.availableCapacity(at: base)
                if free > 0 && free < remaining + margin {
                    throw ZipError.io("Espace insuffisant : il faut \(Format.bytes(remaining + margin)) libres sur l'iPhone, \(Format.bytes(free)) disponibles.")
                }

                await self?.updateInstall { p in
                    p.stage = .extracting
                    p.fileCount = plan.count
                    p.totalBytes = total
                    p.writtenBytes = alreadyComplete
                    p.fraction = total > 0 ? Double(alreadyComplete) / Double(total) : 0
                    p.message = "Décompression directe vers Documents/GameData…"
                }

                var writtenBase = alreadyComplete
                for (index, item) in plan.enumerated() {
                    if Task.isCancelled { throw ZipError.cancelled }
                    let dest = base.appendingPathComponent(item.relativePath)
                    await self?.updateInstall { p in
                        p.fileIndex = index + 1
                        p.currentName = item.relativePath
                    }
                    if Self.fileSize(dest) == item.size {
                        // Déjà extrait lors d'un import précédent (reprise).
                        await self?.updateInstall { p in
                            p.writtenBytes = writtenBase
                            p.fraction = total > 0 ? min(1, Double(writtenBase) / Double(total)) : 0
                        }
                        continue
                    }
                    var lastTick = Date.distantPast
                    try archive.extract(item.entry,
                                        to: dest,
                                        isCancelled: { Task.isCancelled },
                                        progress: { written in
                        let now = Date()
                        if now.timeIntervalSince(lastTick) >= 0.2 || written >= item.size {
                            lastTick = now
                            let done = writtenBase + written
                            let fraction = total > 0 ? min(1, Double(done) / Double(total)) : 0
                            Task { @MainActor [weak self] in
                                self?.updateInstall { p in
                                    p.writtenBytes = done
                                    p.fraction = fraction
                                }
                            }
                        }
                    })
                    writtenBase += item.size
                }

                await self?.updateInstall { p in
                    p.stage = .validating
                    p.fraction = 1
                    p.writtenBytes = total
                    p.currentName = ""
                    p.message = "Contrôle du manifeste et des tailles…"
                }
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
                                                   fileCount: plan.count,
                                                   writtenBytes: total,
                                                   totalBytes: total,
                                                   fraction: 1,
                                                   message: report.binaryArchiveWritten
                                                       ? "ZIP extrait + shaders Metal précompilés (cache binaire écrit)."
                                                       : "ZIP extrait + shaders Metal précompilés.",
                                                   duration: elapsed,
                                                   shaderReport: report)
                        if !filesReady {
                            done.stage = .failed
                            done.error = "Fichiers extraits mais manifeste incomplet : relancez l'import."
                        }
                        self.install = done
                        self.install.fraction = 1
                        self.lastCheck = Date()
                    }
                case .failure(let error):
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.install = InstallProgress(stage: filesReady ? .done : .failed,
                                                       fileCount: plan.count,
                                                       writtenBytes: total,
                                                       totalBytes: total,
                                                       fraction: 1,
                                                       message: "Fichiers extraits. Shaders non recompilés.",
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
                                                message: "Import interrompu. Relancez-le : les archives déjà extraites sont réutilisées.")
                        self.install = p
                    }
                } else {
                    await self?.failImport(zipError.localizedDescription, elapsed: Date().timeIntervalSince(started))
                }
            } catch {
                await self?.failImport("Lecture du ZIP impossible : \(error.localizedDescription)",
                                       elapsed: Date().timeIntervalSince(started))
            }
        }
    }

    /// Relance l'import depuis le ZIP mémorisé (marque-page). Retourne `false`
    /// si aucun ZIP n'est mémorisé ou s'il n'est plus résoluble.
    @discardableResult
    func resumeImport() -> Bool {
        guard !install.isBusy else { return true }
        guard let url = resolveZipSourceURL() else {
            lastError = "ZIP mémorisé introuvable — choisissez-le à nouveau dans Fichiers."
            return false
        }
        startImport(from: url)
        return true
    }

    func cancelImport() {
        importTask?.cancel()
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

    /// Supprime toutes les données extraites + le cache de shaders.
    func wipeInstalledData() {
        guard !install.isBusy else { return }
        verifyTask?.cancel()
        verifyTask = nil
        try? FileManager.default.removeItem(at: gameDataURL)
        createFolders()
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

    // MARK: Import d'un manifeste seul (secours)

    /// Copie un manifeste choisi via le sélecteur de fichiers (iCloud, AirDrop…).
    func importManifest(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            createFolders()
            let data = try Data(contentsOf: url)
            _ = try JSONDecoder().decode(GameManifest.self, from: data)
            if FileManager.default.fileExists(atPath: manifestURL.path) {
                try FileManager.default.removeItem(at: manifestURL)
            }
            try data.write(to: manifestURL, options: .atomic)
            refresh()
        } catch {
            lastError = "Import impossible : \(error.localizedDescription)"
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
