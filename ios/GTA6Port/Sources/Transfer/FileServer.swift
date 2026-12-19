import Foundation
import Network
import Combine

/// Serveur HTTP local (Wi-Fi) permettant de pousser les fichiers du jeu depuis
/// le PC vers `Documents/GameData` sans passer par iTunes/Finder.
///
///   GET  /              → page d'upload (glisser-déposer / sélection de dossier)
///   GET  /status        → JSON { ok, files, bytes }
///   PUT  /upload/<rel>  → écrit le corps brut (Content-Length obligatoire)
///
/// Seuls les chemins sous `GameData/` sont acceptés (et `manifest.json`, qui
/// est redirigé vers `GameData/manifest.json`). Aucun `..`, aucun chemin absolu.
final class FileServer: ObservableObject {

    static let shared = FileServer()

    @Published private(set) var running = false
    @Published private(set) var port: UInt16 = 8080
    @Published private(set) var address: String?
    @Published private(set) var uploadsCompleted = 0
    @Published private(set) var bytesUploaded: Int64 = 0
    @Published private(set) var currentUpload: String?
    @Published private(set) var currentProgress: Double = 0
    @Published private(set) var lastError: String?
    @Published private(set) var recentLog: [String] = []

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.dgiego.gta6.fileserver")
    private var activeSessions: [ObjectIdentifier: UploadSession] = [:]

    private var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var gameDataURL: URL {
        documentsURL.appendingPathComponent(GameDataStore.folderName, isDirectory: true)
    }

    var baseURL: String? {
        guard let address else { return nil }
        return "http://\(address):\(port)"
    }

    // MARK: Démarrage / arrêt

    func start(preferredPort: UInt16 = 8080) {
        guard !running else { return }
        lastError = nil
        port = preferredPort

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let listener = try NWListener(using: params,
                                          on: NWEndpoint.Port(rawValue: preferredPort) ?? 8080)
            listener.service = NWListener.Service(name: "GTA6Port", type: "_http._tcp")
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    DispatchQueue.main.async {
                        self.running = true
                        self.address = Self.localIPv4()
                        self.appendLog("Serveur prêt sur le port \(self.port)")
                    }
                case .failed(let error):
                    DispatchQueue.main.async {
                        self.running = false
                        self.lastError = "Impossible d'ouvrir le port \(self.port) : \(error.localizedDescription)"
                    }
                    self.listener?.cancel()
                    self.listener = nil
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            lastError = "Erreur réseau : \(error.localizedDescription)"
            running = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        queue.async { [weak self] in
            self?.activeSessions.values.forEach { $0.cancel() }
            self?.activeSessions.removeAll()
        }
        running = false
        address = nil
        currentUpload = nil
    }

    // MARK: Connexions

    private func accept(_ connection: NWConnection) {
        let session = UploadSession(connection: connection,
                                    documentsRoot: documentsURL,
                                    queue: queue)
        session.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }
        let key = ObjectIdentifier(session)
        queue.async { [weak self] in
            self?.activeSessions[key] = session
        }
        session.start()
    }

    private func handle(_ event: UploadSession.Event) {
        switch event {
        case .finished(let key):
            queue.async { [weak self] in self?.activeSessions.removeValue(forKey: key) }
        case .log(let message):
            appendLog(message)
        case .error(let message):
            lastError = message
            appendLog("⚠︎ \(message)")
            objectWillChange.send()
        case .uploadStarted(let path, let total):
            currentUpload = path
            currentProgress = 0
            _ = total
        case .uploadProgress(let fraction):
            currentProgress = fraction
        case .uploadCompleted(let path, let bytes):
            uploadsCompleted += 1
            bytesUploaded += bytes
            currentUpload = nil
            currentProgress = 1
            appendLog("✓ \(path) (\(Self.format(bytes)))")
        }
    }

    private func appendLog(_ line: String) {
        recentLog.insert(line, at: 0)
        if recentLog.count > 40 { recentLog.removeLast(recentLog.count - 40) }
    }

    // MARK: Utilitaires

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// Adresse IPv4 locale (Wi-Fi), pour construire l'URL affichée à l'utilisateur.
    static func localIPv4() -> String? {
        var result: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let sa = ptr.pointee.ifa_addr else { continue }
            let family = sa.pointee.sa_family
            guard family == UInt8(AF_INET) else { continue }
            let flags = Int32(ptr.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let len = socklen_t(sa.pointee.sa_len)
            let rc = getnameinfo(sa, len, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            if rc == 0 {
                let name = ptr.pointee.ifa_name.map { String(cString: $0) } ?? ""
                let ip = String(cString: host)
                if name.hasPrefix("en") { return ip }   // Wi-Fi en priorité
                if result == nil { result = ip }
            }
        }
        return result
    }
}

// MARK: - Session HTTP (une connexion)

final class UploadSession {

    enum Event {
        case finished(ObjectIdentifier)
        case log(String)
        case error(String)
        case uploadStarted(String, Int64)
        case uploadProgress(Double)
        case uploadCompleted(String, Int64)
    }

    var onEvent: ((Event) -> Void)?

    private let connection: NWConnection
    private let documentsRoot: URL
    private let queue: DispatchQueue

    private var buffer = Data()
    private var headersParsed = false
    private var method = ""
    private var target = ""
    private var contentLength: Int64 = -1

    private var fileHandle: FileHandle?
    private var destination: URL?
    private var relativePath = ""
    private var received: Int64 = 0
    private var finished = false
    private var cleanedUp = false
    private var key: ObjectIdentifier { ObjectIdentifier(self) }

    init(connection: NWConnection, documentsRoot: URL, queue: DispatchQueue) {
        self.connection = connection
        self.documentsRoot = documentsRoot
        self.queue = queue
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                self?.receiveLoop()
            case .failed:
                self?.finish()
            case .cancelled:
                self?.cleanup()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    func cancel() {
        connection.cancel()
        cleanup()
    }

    // MARK: Réception

    private func receiveLoop() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.consume(data)
            }
            if let error {
                self.fail("Connexion interrompue : \(error.localizedDescription)")
                return
            }
            if self.finished { return }
            if isComplete {
                self.finishPendingUploadIfNeeded()
            } else {
                self.receiveLoop()
            }
        }
    }

    private func consume(_ data: Data) {
        if !headersParsed {
            buffer.append(data)
            guard let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) else {
                if buffer.count > 64 * 1024 {
                    respond(status: "431 Request Header Fields Too Large", body: "{}")
                }
                return
            }
            let headerData = buffer.subdata(in: 0..<headerEnd.lowerBound)
            buffer.removeSubrange(0..<headerEnd.upperBound)
            guard parseHeaders(headerData) else { return }
            headersParsed = true

            if method == "GET" {
                handleGET()
                return
            }
            if method != "PUT" {
                respond(status: "405 Method Not Allowed", body: "{\"ok\":false,\"error\":\"PUT only\"}")
                return
            }
            guard prepareDestination() else { return }
        }

        if headersParsed, fileHandle != nil, !buffer.isEmpty {
            let chunk = buffer
            buffer.removeAll(keepingCapacity: true)
            writeBody(chunk)
        }
    }

    private func parseHeaders(_ data: Data) -> Bool {
        guard let text = String(data: data, encoding: .utf8) else {
            respond(status: "400 Bad Request", body: "{}")
            return false
        }
        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            respond(status: "400 Bad Request", body: "{}")
            return false
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            respond(status: "400 Bad Request", body: "{}")
            return false
        }
        method = String(parts[0]).uppercased()
        target = String(parts[1])

        for line in lines.dropFirst() {
            let kv = line.split(separator: ":", maxSplits: 1)
            guard kv.count == 2 else { continue }
            let key = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = kv[1].trimmingCharacters(in: .whitespaces)
            if key == "content-length" {
                contentLength = Int64(value) ?? -1
            }
        }
        return true
    }

    // MARK: GET

    private func handleGET() {
        let path = target.split(separator: "?").first.map(String.init) ?? target
        switch path {
        case "/", "/index.html":
            let html = UploadPage.html
            respond(status: "200 OK", contentType: "text/html; charset=utf-8",
                    body: html)
        case "/status":
            let gameData = documentsRoot.appendingPathComponent(GameDataStore.folderName)
            let count = (try? FileManager.default.contentsOfDirectory(atPath: gameData.path).count) ?? 0
            respond(status: "200 OK", contentType: "application/json",
                    body: "{\"ok\":true,\"files\":\(count)}")
        default:
            respond(status: "404 Not Found", body: "{\"ok\":false}")
        }
    }

    // MARK: PUT

    private func prepareDestination() -> Bool {
        guard contentLength >= 0 else {
            respond(status: "411 Length Required",
                    body: "{\"ok\":false,\"error\":\"Content-Length requis\"}")
            return false
        }

        let prefix = "/upload/"
        guard target.hasPrefix(prefix) else {
            respond(status: "404 Not Found", body: "{\"ok\":false}")
            return false
        }

        var rel = String(target.dropFirst(prefix.count))
        if let q = rel.firstIndex(of: "?") { rel = String(rel[..<q]) }
        let decoded = (rel.removingPercentEncoding ?? rel)
            .replacingOccurrences(of: "\\", with: "/")

        let components = decoded.split(separator: "/").map(String.init)
        let hasBadComponents = components.isEmpty
            || components.contains("..") || components.contains(".")
            || decoded.hasPrefix("/") || decoded.contains(":")

        guard !hasBadComponents else {
            respond(status: "400 Bad Request",
                    body: "{\"ok\":false,\"error\":\"chemin invalide\"}")
            return false
        }

        // Tout arrive sous Documents/GameData/.
        var finalComponents = components
        if finalComponents.first == "manifest.json" {
            finalComponents = [GameDataStore.folderName, "manifest.json"]
        }
        guard finalComponents.first == GameDataStore.folderName else {
            respond(status: "403 Forbidden",
                    body: "{\"ok\":false,\"error\":\"les fichiers doivent être sous GameData/\"}")
            return false
        }

        let dest = finalComponents.reduce(documentsRoot) {
            $0.appendingPathComponent($1)
        }

        do {
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            _ = FileManager.default.createFile(atPath: dest.path, contents: nil)
            let handle = try FileHandle(forWritingTo: dest)
            fileHandle = handle
            destination = dest
            relativePath = finalComponents.joined(separator: "/")
            received = 0

            if let existing = try? FileManager.default.attributesOfItem(atPath: dest.path),
               let size = existing[.size] as? NSNumber, size.int64Value > 0 {
                try? handle.truncate(atOffset: 0)
            }
            onEvent?(.uploadStarted(relativePath, contentLength))
            if contentLength == 0 {
                finishPendingUploadIfNeeded()
            }
            return true
        } catch {
            respond(status: "500 Internal Server Error",
                    body: "{\"ok\":false,\"error\":\"écriture impossible\"}")
            return false
        }
    }

    private func writeBody(_ chunk: Data) {
        guard let handle = fileHandle else { return }
        // Ne jamais dépasser Content-Length (le reste est ignoré).
        let remaining = contentLength - received
        guard remaining > 0 else { return }
        let toWrite = chunk.count > Int(remaining) ? chunk.prefix(Int(remaining)) : chunk
        do {
            try handle.write(contentsOf: Data(toWrite))
            received += Int64(toWrite.count)
            if contentLength > 0 {
                onEvent?(.uploadProgress(Double(received) / Double(contentLength)))
            }
            if received >= contentLength {
                finishPendingUploadIfNeeded()
            }
        } catch {
            fail("Écriture disque impossible : \(error.localizedDescription)")
        }
    }

    private func finishPendingUploadIfNeeded() {
        guard let dest = destination, let handle = fileHandle, !finished else { return }
        try? handle.close()
        fileHandle = nil
        let bytes = received
        let needsBytes = contentLength
        if bytes < needsBytes {
            // Flux interrompu : fichier incomplet, on le signale et on le retire.
            try? FileManager.default.removeItem(at: dest)
            respond(status: "400 Bad Request",
                    body: "{\"ok\":false,\"error\":\"flux incomplet\"}")
            return
        }
        let name = relativePath
        onEvent?(.uploadCompleted(name, bytes))
        respond(status: "200 OK", body: "{\"ok\":true,\"path\":\"\(escapeJSON(name))\",\"bytes\":\(bytes)}")
    }

    // MARK: Réponses

    private func respond(status: String, contentType: String = "application/json",
                         body: String) {
        guard !finished else { return }
        finished = true
        let bodyData = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\n"
            + "Content-Type: \(contentType)\r\n"
            + "Content-Length: \(bodyData.count)\r\n"
            + "Cache-Control: no-store\r\n"
            + "Connection: close\r\n\r\n"
        var response = Data(head.utf8)
        response.append(bodyData)
        connection.send(content: response, completion: .contentProcessed { [weak self] _ in
            self?.connection.cancel()
            self?.cleanup()
        })
    }

    private func fail(_ message: String) {
        guard !finished else { return }
        onEvent?(.error(message))
        respond(status: "500 Internal Server Error",
                body: "{\"ok\":false,\"error\":\"\(escapeJSON(message))\"}")
    }

    private func finish() {
        connection.cancel()
        cleanup()
    }

    private func cleanup() {
        if let handle = fileHandle {
            try? handle.close()
            fileHandle = nil
        }
        guard !cleanedUp else { return }
        cleanedUp = true
        onEvent?(.finished(key))
    }

    private func escapeJSON(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}

// MARK: - Page web servie au PC

enum UploadPage {
    static let html: String = #"""
<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>GTA6 iOS Port — Transfert</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0; font-family: -apple-system, "Segoe UI", Roboto, sans-serif;
         background: #06070a; color: #fff; min-height: 100vh; display: flex;
         flex-direction: column; align-items: center; padding: 32px 16px; }
  h1 { font-size: 22px; letter-spacing: 2px; margin: 0 0 4px; }
  .sub { color: #9aa; font-size: 13px; margin-bottom: 24px; }
  .drop { width: min(720px, 92vw); border: 2px dashed #ff6b9e66; border-radius: 18px;
          padding: 42px 20px; text-align: center; background: #10121a;
          transition: .15s; cursor: pointer; }
  .drop.hot { border-color: #ff6b9e; background: #1b1220; }
  .drop b { color: #ff6b9e; }
  .hint { color: #889; font-size: 12px; margin-top: 10px; }
  input[type=file] { display: none; }
  .progress { width: min(720px, 92vw); margin-top: 22px; display: none; }
  .bar { height: 8px; background: #1d2230; border-radius: 99px; overflow: hidden; }
  .fill { height: 100%; width: 0%; background: linear-gradient(90deg, #ff6b9e, #5ad9fa); transition: width .1s; }
  .label { font-size: 12px; color: #aab; margin-top: 8px; display: flex; justify-content: space-between; }
  .log { width: min(720px, 92vw); margin-top: 18px; font-family: ui-monospace, Consolas, monospace;
         font-size: 12px; color: #9f9; max-height: 220px; overflow: auto; white-space: pre-wrap; }
  .err { color: #f88; }
</style>
</head>
<body>
  <h1>GTA6 iOS PORT</h1>
  <div class="sub">Transfert Wi-Fi vers l'iPhone — dépôt direct dans Documents/GameData</div>

  <div class="drop" id="drop">
    <div style="font-size:40px">⇪</div>
    <div><b>Glissez-déposez</b> ici les fichiers du jeu</div>
    <div class="hint">ou cliquez pour choisir <b>le dossier GameData</b> (ou ses archives .rpf)<br>
    Pour un dossier de 100 Go, préférez le script <code>tools/send_to_device.py</code> (reprise possible).</div>
  </div>
  <input id="pick" type="file" webkitdirectory directory multiple>
  <input id="pickFiles" type="file" multiple>

  <div class="progress" id="progress">
    <div class="bar"><div class="fill" id="fill"></div></div>
    <div class="label"><span id="name">—</span><span id="pct">0 %</span></div>
  </div>
  <div class="log" id="log"></div>

<script>
const drop = document.getElementById('drop');
const pick = document.getElementById('pick');
const pickFiles = document.getElementById('pickFiles');
const progress = document.getElementById('progress');
const fill = document.getElementById('fill');
const nameEl = document.getElementById('name');
const pctEl = document.getElementById('pct');
const logEl = document.getElementById('log');

function log(line, err) {
  const d = document.createElement('div');
  if (err) d.className = 'err';
  d.textContent = line;
  logEl.prepend(d);
}

function destPath(file) {
  let rel = file.webkitRelativePath || file.relPath || file.name;
  // Si l'utilisateur a choisi le dossier parent, on retire le préfixe éventuel.
  const parts = rel.split('/').filter(Boolean);
  if (parts[0] !== 'GameData' && parts[0] !== 'manifest.json') {
    parts.unshift('GameData');
  }
  return parts;
}

function uploadOne(file) {
  return new Promise((resolve, reject) => {
    const parts = destPath(file);
    const url = '/upload/' + parts.map(encodeURIComponent).join('/');
    const xhr = new XMLHttpRequest();
    xhr.open('PUT', url);
    xhr.upload.onprogress = (e) => {
      if (!e.lengthComputable) return;
      const p = e.loaded / e.total;
      fill.style.width = (p * 100).toFixed(1) + '%';
      pctEl.textContent = (p * 100).toFixed(1) + ' %';
    };
    xhr.onload = () => {
      if (xhr.status >= 200 && xhr.status < 300) resolve();
      else reject(new Error(parts.join('/') + ' → HTTP ' + xhr.status));
    };
    xhr.onerror = () => reject(new Error(parts.join('/') + ' → erreur réseau'));
    xhr.send(file);
  });
}

async function uploadAll(files) {
  const list = Array.from(files).filter(f => !f.name.startsWith('.'));
  if (!list.length) return;
  progress.style.display = 'block';
  let ok = 0;
  for (const f of list) {
    nameEl.textContent = (f.webkitRelativePath || f.name) + '  (' + (f.size / 1048576).toFixed(1) + ' Mo)';
    fill.style.width = '0%';
    try {
      await uploadOne(f);
      ok++;
      log('✓ ' + (f.webkitRelativePath || f.name));
    } catch (e) {
      log('✗ ' + e.message, true);
    }
  }
  log('Terminé : ' + ok + '/' + list.length + ' fichier(s). Relancez la vérification dans l\'app.');
}

drop.addEventListener('click', () => pick.click());
pick.addEventListener('change', () => uploadAll(pick.files));
pickFiles.addEventListener('change', () => uploadAll(pickFiles.files));
['dragenter', 'dragover'].forEach(ev => drop.addEventListener(ev, e => {
  e.preventDefault(); drop.classList.add('hot');
}));
['dragleave', 'drop'].forEach(ev => drop.addEventListener(ev, e => {
  e.preventDefault(); drop.classList.remove('hot');
}));
drop.addEventListener('drop', e => {
  if (e.dataTransfer && e.dataTransfer.files.length) uploadAll(e.dataTransfer.files);
});
</script>
</body>
</html>
"""#
}
