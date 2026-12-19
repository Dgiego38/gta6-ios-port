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
        case .noManifest:              return "FICHIERS ABSENTS"
        case .incomplete:              return "INCOMPLET"
        case .ready:                   return "PRÊT"
        case .verifying:               return "VÉRIFICATION"
        case .corrupt:                 return "CORROMPU"
        }
    }
}

// MARK: - Store

/// Gère `Documents/GameData` : lecture du manifeste, contrôle de présence et
/// de taille de chaque archive, vérification SHA-256 optionnelle.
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

    private var verifyTask: Task<Void, Never>?

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var gameDataURL: URL {
        documentsURL.appendingPathComponent(Self.folderName, isDirectory: true)
    }

    var manifestURL: URL {
        gameDataURL.appendingPathComponent(Self.manifestName)
    }

    init() {
        createFolders()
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
    /// Ne hache rien : instantané même sur 100 Go.
    func refresh() {
        lastCheck = Date()
        lastError = nil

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

    // MARK: Import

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

    /// Supprime uniquement le manifeste (les données restent en place).
    func removeManifest() {
        try? FileManager.default.removeItem(at: manifestURL)
        refresh()
    }

    // MARK: Aide

    private static func fileSize(_ url: URL) -> Int64? {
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
