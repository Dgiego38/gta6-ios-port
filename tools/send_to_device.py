#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Envoie un dossier de données de jeu vers l'iPhone (serveur Wi-Fi de l'app).

Côté iPhone : Launcher → « FICHIERS DU JEU » → « Démarrer le transfert Wi-Fi ».
Le serveur écoute sur http://<IP_IPHONE>:8080 et écrit dans Documents/GameData.

Exemple :
  python tools/send_to_device.py --host 192.168.1.42:8080 --dir D:\\gta6_pack\\GameData

Fonctionnement :
  - envoie chaque fichier par  PUT /upload/GameData/<chemin relatif>
  - flux en 4 Mo (ne charge jamais un gros .rpf en RAM)
  - mémorise les fichiers déjà envoyés dans .send_state.json (reprise après coupure)
  - réessaie automatiquement 3 fois en cas de coupure réseau
"""
from __future__ import annotations

import argparse
import hashlib
import http.client
import json
import os
import sys
import time
import urllib.parse
from pathlib import Path

CHUNK = 4 * 1024 * 1024  # 4 Mo


def _configure_stdio() -> None:
    """Évite un crash d'encodage sur les consoles Windows (cp1252/cp850)."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


_configure_stdio()


def human(n: float) -> str:
    for unit in ("o", "Ko", "Mo", "Go", "To"):
        if abs(n) < 1000.0 or unit == "To":
            return f"{n:.1f} {unit}" if unit != "o" else f"{n:.0f} o"
        n /= 1000.0
    return f"{n:.1f} To"


def upload_file(host: str, port: int, rel_path: str, local: Path,
                timeout: float = 60.0, on_progress=None) -> dict:
    """PUT brut. Retourne le JSON de réponse du serveur."""
    size = local.stat().st_size
    quoted = "/".join(urllib.parse.quote(part) for part in rel_path.split("/"))
    url = "/upload/" + quoted

    conn = http.client.HTTPConnection(host, port, timeout=timeout)
    try:
        conn.putrequest("PUT", url, skip_accept_encoding=True)
        conn.putheader("Content-Length", str(size))
        conn.putheader("Content-Type", "application/octet-stream")
        conn.endheaders()
        sent = 0
        with local.open("rb") as fh:
            while True:
                block = fh.read(CHUNK)
                if not block:
                    break
                conn.send(block)
                sent += len(block)
                if on_progress:
                    on_progress(sent, size)
        resp = conn.getresponse()
        body = resp.read()
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status}: {body[:200]!r}")
        try:
            return json.loads(body.decode("utf-8"))
        except Exception:
            return {"ok": True}
    finally:
        conn.close()


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--host", required=True, help="IP:port de l'iPhone (ex: 192.168.1.42:8080)")
    parser.add_argument("--dir", required=True, help="dossier local à envoyer (ex: D:\\gta6_pack\\GameData)")
    parser.add_argument("--state", default=".send_state.json",
                        help="fichier d'état pour la reprise (défaut: .send_state.json)")
    parser.add_argument("--dry-run", action="store_true", help="liste sans envoyer")
    parser.add_argument("--retries", type=int, default=3)
    parser.add_argument("--timeout", type=float, default=60.0)
    args = parser.parse_args(argv)

    host, _, port_s = args.host.partition(":")
    port = int(port_s or 8080)

    root = Path(args.dir).resolve()
    if not root.is_dir():
        print(f"[ERREUR] dossier introuvable : {root}")
        return 1

    files = sorted(p for p in root.rglob("*") if p.is_file() and not p.name.startswith("."))
    # Le manifeste en dernier : il n'est pris en compte que quand tout est là.
    files.sort(key=lambda p: (p.name == "manifest.json", str(p)))
    total = sum(p.stat().st_size for p in files)

    print(f"[SEND] {len(files)} fichiers — {human(total)} → http://{host}:{port}")
    if args.dry_run:
        for p in files:
            print(f"  PUT GameData/{p.relative_to(root).as_posix()}  ({human(p.stat().st_size)})")
        return 0

    state_path = Path(args.state)
    try:
        state = json.loads(state_path.read_text(encoding="utf-8"))
    except Exception:
        state = {}

    done_bytes = 0
    ok_count = 0
    started = time.time()

    for index, path in enumerate(files, 1):
        rel = path.relative_to(root).as_posix()
        dest = "GameData/" + rel
        stat = path.stat()
        sig = f"{stat.st_size}:{int(stat.st_mtime)}"
        if state.get(dest) == sig:
            done_bytes += stat.st_size
            ok_count += 1
            print(f"[{index}/{len(files)}] déjà envoyé : {rel}")
            continue

        print(f"[{index}/{len(files)}] {rel} ({human(stat.st_size)})", flush=True)
        attempt = 0
        while True:
            attempt += 1
            last = [0.0]

            def progress(sent: int, size: int) -> None:
                now = time.time()
                if now - last[0] >= 1.0 or sent == size:
                    last[0] = now
                    pct = 100.0 if size == 0 else sent / size * 100.0
                    print(f"    {pct:5.1f} %  {human(sent)} / {human(size)}", end="\r", flush=True)

            try:
                upload_file(host, port, dest, path, timeout=args.timeout,
                            on_progress=progress)
                print(" " * 60, end="\r")
                print(f"    ✓ envoyé ({human(stat.st_size)})")
                state[dest] = sig
                state_path.write_text(json.dumps(state, indent=2), encoding="utf-8")
                done_bytes += stat.st_size
                ok_count += 1
                break
            except Exception as exc:  # noqa: BLE001
                print()
                print(f"    ✗ tentative {attempt}/{args.retries} : {exc}")
                if attempt >= args.retries:
                    state_path.write_text(json.dumps(state, indent=2), encoding="utf-8")
                    print(f"[ERREUR] échec définitif sur {rel}. "
                          f"Relancez la même commande pour reprendre.")
                    return 2
                time.sleep(min(5 * attempt, 15))

    elapsed = max(time.time() - started, 0.001)
    print(f"\n[OK] {ok_count}/{len(files)} fichiers — {human(done_bytes)} en {elapsed:.0f} s "
          f"({human(done_bytes / elapsed)}/s)")
    print("Sur l'iPhone : « FICHIERS DU JEU » → « Vérifier ».")
    return 0


if __name__ == "__main__":
    sys.exit(main())
