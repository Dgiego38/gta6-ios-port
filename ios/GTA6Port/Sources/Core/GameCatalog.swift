import Foundation

/// Inventaire complet des fichiers du jeu (généré par tools/make_catalog.py,
/// embarqué dans l'app sous `game_catalog.json`). L'app demande quoi garder,
/// vérifie l'espace libre de l'iPhone puis n'importe que la sélection depuis le
/// dossier ou le ZIP choisi dans Fichiers.
struct CatalogFile: Codable, Hashable {
    /// Chemin installé dans Documents/GameData (ex. "levels.rpf").
    var path: String
    /// Taille dans la source d'origine (indicative ; la taille réelle de la
    /// source choisie prime, ex. audio.rpf réduit à 1,91 Go).
    var size: Int64
    /// Autres noms acceptés dans la source, par ordre de préférence
    /// (ex. audio_lite.rpf pour audio.rpf).
    var aliases: [String]?
}

struct CatalogGroup: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var icon: String
    var required: Bool
    var defaultOn: Bool
    var files: [CatalogFile]

    var catalogBytes: Int64 { files.reduce(0) { $0 + $1.size } }

    /// Libellé court pour la grille de sélection.
    var shortTitle: String {
        switch id {
        case "core":       return "Monde"
        case "audio":      return "Audio"
        case "story":      return "Scénario"
        case "movies":     return "Cinéma"
        case "navmeshes":  return "Navigation"
        case "anim":       return "Animations"
        case "packs":      return "Packs"
        case "restofworld": return "Décor"
        case "minigames":  return "Mini-jeux"
        case "bvh":        return "BVH4"
        case "platform":   return "Xbox / PC"
        default:           return title
        }
    }
}

struct GameCatalog: Codable {
    var schemaVersion: Int?
    var generatedAt: String?
    var sourceRoot: String?
    var totalFiles: Int?
    var totalBytes: Int64?
    var groups: [CatalogGroup]

    static let shared: GameCatalog = {
        guard let url = Bundle.main.url(forResource: "game_catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(GameCatalog.self, from: data),
              !decoded.groups.isEmpty else {
            return GameCatalog(groups: [])
        }
        return decoded
    }()

    func group(_ id: String) -> CatalogGroup? {
        groups.first { $0.id == id }
    }

    var coreGroup: CatalogGroup? { group("core") }

    /// Groupes dans l'ordre d'affichage (cœur, audio, puis optionnels).
    var orderedGroups: [CatalogGroup] { groups }
}
