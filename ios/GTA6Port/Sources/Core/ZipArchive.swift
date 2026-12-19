import Foundation
import Compression

/// Entrée du répertoire central d'une archive ZIP (ou ZIP64).
struct ZipEntry {
    let name: String
    let method: UInt16
    let crc32: UInt32
    let compressedSize: UInt64
    let uncompressedSize: UInt64
    let localHeaderOffset: UInt64
    let isDirectory: Bool
}

/// Entrée « validée » prête à être extraite dans `Documents/GameData`.
struct PlannedEntry {
    let entry: ZipEntry
    let relativePath: String
    var size: Int64 { Int64(entry.uncompressedSize) }
}

enum ZipError: LocalizedError {
    case invalid(String)
    case unsupported(String)
    case io(String)
    case crcMismatch(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalid(let m):    return "ZIP invalide : \(m)"
        case .unsupported(let m): return "ZIP non pris en charge : \(m)"
        case .io(let m):         return m
        case .crcMismatch(let m): return "Fichier corrompu dans le ZIP : \(m)"
        case .cancelled:         return "Extraction interrompue."
        }
    }
}

/// Lecteur ZIP en lecture seule et en flux (méthodes 0 « stored » et 8
/// « deflate »), avec support ZIP64 (fichiers > 4 Go), suffisant pour le paquet
/// `GTA6iOSPort-GameData.zip` (manifest.json + 9 archives .rpf).
/// Aucune bibliothèque externe : Foundation + Compression (zlib brut).
final class ZipArchive {

    let url: URL
    let fileSize: UInt64
    /// Rempli à la fin de l'init (valeur par défaut pour pouvoir lire via `read`
    /// une fois `handle` et `fileSize` en place).
    private(set) var entries: [ZipEntry] = []

    private let handle: FileHandle

    // MARK: Ouverture

    init(url: URL) throws {
        self.url = url
        let h = try FileHandle(forReadingFrom: url)
        self.handle = h
        let size = try h.seekToEnd()
        self.fileSize = size
        guard size >= 22 else { throw ZipError.invalid("fichier trop petit") }

        // 1) Fin du répertoire central (EOCD), commentaire max 65535 octets.
        let tailLen = Int(min(size, 65_557))
        let tailStart = size - UInt64(tailLen)
        try h.seek(toOffset: tailStart)
        guard let tail = try h.read(upToCount: tailLen) else { throw ZipError.invalid("lecture impossible") }
        let t = [UInt8](tail)
        var eocd = -1
        var i = t.count - 22
        while i >= 0 {
            if t[i] == 0x50, t[i + 1] == 0x4b, t[i + 2] == 0x05, t[i + 3] == 0x06 {
                let commentLen = Int(ZipArchive.le16(t, i + 20))
                if i + 22 + commentLen <= t.count {
                    eocd = i
                    break
                }
            }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.invalid("fin de répertoire central introuvable") }

        let diskNumber = ZipArchive.le16(t, eocd + 4)
        let cdStartDisk = ZipArchive.le16(t, eocd + 6)
        var totalEntries = UInt64(ZipArchive.le16(t, eocd + 10))
        var cdSize = UInt64(ZipArchive.le32(t, eocd + 12))
        var cdOffset = UInt64(ZipArchive.le32(t, eocd + 16))

        // 2) ZIP64 : localisateur (20 octets) juste avant l'EOCD.
        let needZip64 = totalEntries == 0xFFFF || cdSize == 0xFFFFFFFF || cdOffset == 0xFFFFFFFF
            || diskNumber == 0xFFFF || cdStartDisk == 0xFFFF
        if needZip64 {
            let eocdAbs = tailStart + UInt64(eocd)
            guard eocdAbs >= 20 else { throw ZipError.invalid("localisateur ZIP64 absent") }
            let loc = try read(at: eocdAbs - 20, count: 20)
            let l = [UInt8](loc)
            guard ZipArchive.le32(l, 0) == 0x07064b50 else { throw ZipError.invalid("localisateur ZIP64 absent") }
            let diskWithEocd = ZipArchive.le32(l, 4)
            guard diskWithEocd == 0 else { throw ZipError.unsupported("archives multi-disques") }
            let eocd64Offset = ZipArchive.le64(l, 8)
            let rec = try read(at: eocd64Offset, count: 56)
            let r = [UInt8](rec)
            guard ZipArchive.le32(r, 0) == 0x06064b50 else { throw ZipError.invalid("en-tête ZIP64 invalide") }
            totalEntries = ZipArchive.le64(r, 32)
            cdSize = ZipArchive.le64(r, 40)
            cdOffset = ZipArchive.le64(r, 48)
        } else if diskNumber != 0 || cdStartDisk != 0 {
            throw ZipError.unsupported("archives multi-disques")
        }

        guard cdOffset >= 0, cdSize > 0, cdOffset + cdSize <= size, cdSize <= 64 * 1024 * 1024 else {
            throw ZipError.invalid("répertoire central hors limites")
        }

        // 3) Répertoire central.
        let cdData = try read(at: cdOffset, count: Int(cdSize))
        let cd = [UInt8](cdData)
        var parsed: [ZipEntry] = []
        var p = 0
        while p + 46 <= cd.count && UInt64(parsed.count) < totalEntries {
            guard ZipArchive.le32(cd, p) == 0x02014b50 else { throw ZipError.invalid("entrée de répertoire central invalide") }
            let flags = ZipArchive.le16(cd, p + 8)
            let method = ZipArchive.le16(cd, p + 10)
            let crc = ZipArchive.le32(cd, p + 16)
            var comp = UInt64(ZipArchive.le32(cd, p + 20))
            var uncomp = UInt64(ZipArchive.le32(cd, p + 24))
            let nameLen = Int(ZipArchive.le16(cd, p + 28))
            let extraLen = Int(ZipArchive.le16(cd, p + 30))
            let commentLen = Int(ZipArchive.le16(cd, p + 32))
            var diskStart = UInt64(ZipArchive.le16(cd, p + 34))
            var localOffset = UInt64(ZipArchive.le32(cd, p + 42))
            let nameStart = p + 46
            let extraStart = nameStart + nameLen
            let commentStart = extraStart + extraLen
            guard commentStart + commentLen <= cd.count else { throw ZipError.invalid("entrée tronquée") }

            let nameData = Data(cd[nameStart..<(nameStart + nameLen)])
            let name = String(data: nameData, encoding: .utf8)
                ?? String(data: nameData, encoding: .isoLatin1)
                ?? ""

            // Champ supplémentaire ZIP64 (id 0x0001) : seuls les champs saturés y figurent, dans l'ordre.
            var q = extraStart
            let extraEnd = extraStart + extraLen
            while q + 4 <= extraEnd {
                let eid = ZipArchive.le16(cd, q)
                let esz = Int(ZipArchive.le16(cd, q + 2))
                let ebody = q + 4
                if eid == 0x0001 && ebody + esz <= extraEnd {
                    var r = ebody
                    let rend = ebody + esz
                    if uncomp == 0xFFFFFFFF && r + 8 <= rend { uncomp = ZipArchive.le64(cd, r); r += 8 }
                    if comp == 0xFFFFFFFF && r + 8 <= rend { comp = ZipArchive.le64(cd, r); r += 8 }
                    if localOffset == 0xFFFFFFFF && r + 8 <= rend { localOffset = ZipArchive.le64(cd, r); r += 8 }
                    if diskStart == 0xFFFF && r + 4 <= rend { diskStart = UInt64(ZipArchive.le32(cd, r)); r += 4 }
                }
                q = ebody + esz
            }
            if flags & 0x0001 != 0 {
                throw ZipError.unsupported("archive chiffrée par mot de passe")
            }
            if diskStart != 0 {
                throw ZipError.unsupported("archives multi-disques")
            }
            parsed.append(ZipEntry(name: name,
                                   method: method,
                                   crc32: crc,
                                   compressedSize: comp,
                                   uncompressedSize: uncomp,
                                   localHeaderOffset: localOffset,
                                   isDirectory: name.hasSuffix("/")))
            p = commentStart + commentLen
        }
        guard !parsed.isEmpty else { throw ZipError.invalid("archive vide") }
        self.entries = parsed
    }

    deinit {
        try? handle.close()
    }

    // MARK: Plan d'extraction

    /// Fichiers à extraire (hors dossiers et métadonnées macOS), préfixe
    /// `GameData/` ou dossier englobant unique retiré, chemins relatifs sûrs.
    /// `requireGamePackage` exige `manifest.json` + au moins une archive .rpf
    /// (paquet GameData) ; sinon n'importe quel dossier zippé est accepté
    /// (ex. dossier `game` d'origine : l'app choisit ensuite les fichiers).
    func makePlan(requireGamePackage: Bool = true) throws -> [PlannedEntry] {
        let files = entries.filter { !$0.isDirectory }
            .filter { !$0.name.hasPrefix("__MACOSX/") && !$0.name.hasSuffix(".DS_Store") }
        guard !files.isEmpty else { throw ZipError.invalid("aucun fichier dans l'archive") }

        var normalized = files.map { ZipArchive.normalize($0.name) }

        // Si le manifeste n'est pas à la racine, retirer un dossier englobant
        // unique (ex. GameData/, game/, « Grand Theft Auto VI/ »).
        if !normalized.contains("manifest.json") {
            let prefixes = Set(normalized.compactMap { name -> String? in
                guard let slash = name.firstIndex(of: "/") else { return nil }
                return String(name[..<slash]) + "/"
            })
            if prefixes.count == 1, let prefix = prefixes.first {
                let lower = prefix.lowercased()
                if normalized.allSatisfy({ $0.lowercased().hasPrefix(lower) }) {
                    normalized = normalized.map { String($0.dropFirst(prefix.count)) }
                }
            }
        }

        var seen = Set<String>()
        var plan: [PlannedEntry] = []
        for (idx, entry) in files.enumerated() {
            let rel = normalized[idx]
            guard !rel.isEmpty, !rel.hasPrefix("/"), !rel.contains(":") else {
                throw ZipError.invalid("chemin refusé : \(entry.name)")
            }
            let parts = rel.split(separator: "/", omittingEmptySubsequences: false)
            guard !parts.contains(".."), !parts.contains(""), !parts.contains(".") else {
                throw ZipError.invalid("chemin refusé : \(entry.name)")
            }
            guard entry.method == 0 || entry.method == 8 else {
                throw ZipError.unsupported("méthode de compression \(entry.method) pour \(rel) (stored/deflate requis)")
            }
            guard entry.compressedSize != 0 || entry.uncompressedSize == 0 else {
                throw ZipError.invalid("taille incohérente pour \(rel)")
            }
            guard entry.localHeaderOffset < fileSize else {
                throw ZipError.invalid("décalage hors limites pour \(rel)")
            }
            guard seen.insert(rel).inserted else {
                throw ZipError.invalid("entrée en double : \(rel)")
            }
            plan.append(PlannedEntry(entry: entry, relativePath: rel))
        }
        if requireGamePackage {
            guard plan.contains(where: { $0.relativePath == "manifest.json" }) else {
                throw ZipError.invalid("Ce ZIP ne contient pas le paquet GTA VI (manifest.json absent).")
            }
            guard plan.contains(where: { $0.relativePath.hasSuffix(".rpf") }) else {
                throw ZipError.invalid("Ce ZIP ne contient aucune archive .rpf du jeu.")
            }
        }
        // Le manifeste est extrait en dernier : GameData n'est « prêt » qu'à la fin.
        return plan.sorted { a, b in
            if a.relativePath == "manifest.json" { return false }
            if b.relativePath == "manifest.json" { return true }
            return a.relativePath < b.relativePath
        }
    }

    static func normalize(_ name: String) -> String {
        var s = name.replacingOccurrences(of: "\\", with: "/")
        while s.hasPrefix("./") { s.removeFirst(2) }
        return s
    }

    // MARK: Extraction en flux

    /// Extrait une entrée vers `outputURL` (écrase le fichier existant), en
    /// vérifiant taille et CRC32. `progress` reçoit le nombre d'octets écrits.
    func extract(_ entry: ZipEntry,
                 to outputURL: URL,
                 isCancelled: () -> Bool,
                 progress: (Int64) -> Void) throws {
        // En-tête local pour connaître la taille réelle du nom + champ extra.
        let header = try read(at: entry.localHeaderOffset, count: 30)
        let hb = [UInt8](header)
        guard ZipArchive.le32(hb, 0) == 0x04034b50 else {
            throw ZipError.invalid("en-tête local invalide pour \(entry.name)")
        }
        let localNameLen = UInt64(ZipArchive.le16(hb, 26))
        let localExtraLen = UInt64(ZipArchive.le16(hb, 28))
        let dataOffset = entry.localHeaderOffset + 30 + localNameLen + localExtraLen
        guard dataOffset + entry.compressedSize <= fileSize else {
            throw ZipError.invalid("données hors limites pour \(entry.name)")
        }

        let fm = FileManager.default
        let dir = outputURL.deletingLastPathComponent()
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: outputURL.path) {
            try fm.removeItem(at: outputURL)
        }
        guard fm.createFile(atPath: outputURL.path, contents: nil, attributes: nil) else {
            throw ZipError.io("Impossible de créer \(outputURL.lastPathComponent) (espace disque ?)")
        }
        let output = try FileHandle(forWritingTo: outputURL)
        var crc: UInt32 = 0
        var written: Int64 = 0
        do {
            if entry.method == 0 {
                written = try copyStored(offset: dataOffset, size: entry.compressedSize,
                                         output: output, crc: &crc,
                                         isCancelled: isCancelled, progress: progress)
            } else {
                written = try inflate(offset: dataOffset, size: entry.compressedSize,
                                      output: output, crc: &crc,
                                      isCancelled: isCancelled, progress: progress)
            }
            try output.close()
        } catch {
            try? output.close()
            try? fm.removeItem(at: outputURL)
            throw error
        }
        guard UInt64(written) == entry.uncompressedSize else {
            try? fm.removeItem(at: outputURL)
            throw ZipError.invalid("taille décompressée inattendue pour \(entry.relativeName)")
        }
        if entry.uncompressedSize > 0 && crc != entry.crc32 {
            try? fm.removeItem(at: outputURL)
            throw ZipError.crcMismatch(entry.name)
        }
    }

    private static let chunkSize = 4 * 1024 * 1024

    private func copyStored(offset: UInt64, size: UInt64, output: FileHandle, crc: inout UInt32,
                            isCancelled: () -> Bool, progress: (Int64) -> Void) throws -> Int64 {
        var remaining = size
        var offset = offset
        var written: Int64 = 0
        while remaining > 0 {
            if isCancelled() { throw ZipError.cancelled }
            let want = Int(min(UInt64(ZipArchive.chunkSize), remaining))
            let data = try read(at: offset, count: want)
            crc = ZipArchive.crc32(crc, data)
            try output.write(contentsOf: data)
            offset += UInt64(want)
            remaining -= UInt64(want)
            written += Int64(want)
            progress(written)
        }
        return written
    }

    private func inflate(offset: UInt64, size: UInt64, output: FileHandle, crc: inout UInt32,
                         isCancelled: () -> Bool, progress: (Int64) -> Void) throws -> Int64 {
        let chunk = ZipArchive.chunkSize
        let inBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        let outBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer {
            inBuf.deallocate()
            outBuf.deallocate()
        }
        var stream = compression_stream(dst_ptr: outBuf, dst_size: 0,
                                        src_ptr: UnsafePointer(inBuf), src_size: 0,
                                        state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw ZipError.io("Initialisation de la décompression impossible.")
        }
        defer { compression_stream_destroy(&stream) }

        var inputOffset = offset
        var remaining = size
        var written: Int64 = 0
        var finished = false
        stream.src_ptr = UnsafePointer(inBuf)
        stream.src_size = 0
        stream.dst_ptr = outBuf
        stream.dst_size = chunk

        while !finished {
            if isCancelled() { throw ZipError.cancelled }
            if stream.src_size == 0 && remaining > 0 {
                let want = Int(min(UInt64(chunk), remaining))
                let data = try read(at: inputOffset, count: want)
                data.copyBytes(to: inBuf, count: want)
                inputOffset += UInt64(want)
                remaining -= UInt64(want)
                stream.src_ptr = UnsafePointer(inBuf)
                stream.src_size = want
            }
            stream.dst_ptr = outBuf
            stream.dst_size = chunk
            let flags: Int32 = remaining == 0 ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
            let status = compression_stream_process(&stream, flags)
            let produced = chunk - stream.dst_size
            if produced > 0 {
                let data = Data(bytes: outBuf, count: produced)
                crc = ZipArchive.crc32(crc, data)
                try output.write(contentsOf: data)
                written += Int64(produced)
                progress(written)
            }
            if status == COMPRESSION_STATUS_END {
                finished = true
            } else if status == COMPRESSION_STATUS_ERROR {
                throw ZipError.invalid("flux deflate invalide")
            } else if remaining == 0 && stream.src_size == 0 && produced == 0 {
                throw ZipError.invalid("flux deflate tronqué")
            }
        }
        return written
    }

    // MARK: Lecture & utilitaires

    private func read(at offset: UInt64, count: Int) throws -> Data {
        guard count >= 0 else { throw ZipError.io("lecture invalide") }
        try handle.seek(toOffset: offset)
        guard let data = try handle.read(upToCount: count), data.count == count else {
            throw ZipError.io("Lecture incomplète de l'archive ZIP (fichier modifié ou tronqué ?).")
        }
        return data
    }

    /// Espace disque disponible (octets) pour le volume contenant `url`.
    static func availableCapacity(at url: URL) -> Int64 {
        var path = url.path
        if !FileManager.default.fileExists(atPath: path) {
            path = url.deletingLastPathComponent().path
        }
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? URL(fileURLWithPath: path).resourceValues(forKeys: keys) else { return 0 }
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 {
            return important
        }
        if let plain = values.volumeAvailableCapacity {
            return Int64(plain)
        }
        return 0
    }

    // MARK: CRC32 (IEEE, identique à zlib)

    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB8_8320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    static func crc32(_ crc: UInt32, _ data: Data) -> UInt32 {
        var c = crc ^ 0xFFFF_FFFF
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for b in raw {
                c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8)
            }
        }
        return c ^ 0xFFFF_FFFF
    }

    // MARK: Petits entiers little-endian

    static func le16(_ b: [UInt8], _ i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    static func le32(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }

    static func le64(_ b: [UInt8], _ i: Int) -> UInt64 {
        UInt64(le32(b, i)) | (UInt64(le32(b, i + 4)) << 32)
    }
}

private extension ZipEntry {
    var relativeName: String { (name as NSString).lastPathComponent }
}
