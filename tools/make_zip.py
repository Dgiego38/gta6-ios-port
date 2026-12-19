#!/usr/bin/env python3
"""Crée un ZIP « stocké » (sans recompression) d'un dossier, rapide et ZIP64.

Exemple :
    python tools/make_zip.py --src "D:\\gta6-ios\\pack\\GameData" ^
        --out "D:\\gta6-ios\\GTA6iOSPort-GameData.zip"

Les fichiers sont écrits en flux par blocs de 8 Mio (CRC32 calculé par zlib),
avec ZIP64 dès que nécessaire (levels.rpf > 4 Gio). Le ZIP produit est relu
pour vérifier la liste des entrées et leurs tailles.
"""
from __future__ import annotations

import argparse
import os
import sys
import time
import zipfile
from pathlib import Path

CHUNK = 8 * 1024 * 1024


def log(msg: str) -> None:
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


def make_zip(src: Path, out: Path, keep: bool = False) -> int:
    if not src.is_dir():
        raise SystemExit(f"[ERREUR] dossier source introuvable : {src}")
    out = out.resolve()
    if out == src.resolve() or src.resolve() in out.parents:
        raise SystemExit("[ERREUR] --out ne doit pas être dans --src")
    if out.exists() and not keep:
        out.unlink()

    files = sorted(p for p in src.rglob("*") if p.is_file())
    if not files:
        raise SystemExit("[ERREUR] aucun fichier à zipper")
    # manifest.json en dernier (l'app le rend « prêt » seulement à la fin).
    files.sort(key=lambda p: (p.name == "manifest.json", p.relative_to(src).as_posix()))
    total = sum(p.stat().st_size for p in files)
    log(f"{len(files)} fichiers, {total:,} octets à écrire dans {out}")

    out.parent.mkdir(parents=True, exist_ok=True)
    started = time.time()
    written = 0
    last_log = started
    with zipfile.ZipFile(out, "w", compression=zipfile.ZIP_STORED, allowZip64=True) as zf:
        for idx, path in enumerate(files, 1):
            rel = path.relative_to(src).as_posix()
            size = path.stat().st_size
            st = path.stat()
            zi = zipfile.ZipInfo(rel, date_time=time.localtime(st.st_mtime)[:6])
            zi.compress_type = zipfile.ZIP_STORED
            zi.external_attr = (0o644 & 0xFFFF) << 16
            zi.file_size = size
            with zf.open(zi, "w", force_zip64=True) as dst, open(path, "rb") as fsrc:
                while True:
                    buf = fsrc.read(CHUNK)
                    if not buf:
                        break
                    dst.write(buf)
                    written += len(buf)
                    now = time.time()
                    if now - last_log >= 15:
                        last_log = now
                        mbs = written / max(0.001, now - started) / (1024 * 1024)
                        log(f"  {written / (1024 ** 3):6.2f} / {total / (1024 ** 3):.2f} GiB "
                            f"({written * 100 / max(1, total):5.1f} %) — {mbs:6.0f} Mio/s — {rel}")
            log(f"  [{idx}/{len(files)}] {rel} ({size:,} octets)")

    elapsed = time.time() - started
    log(f"Écrit : {out} — {out.stat().st_size:,} octets en {elapsed:.0f} s "
        f"({total / max(0.001, elapsed) / (1024 ** 2):.0f} Mio/s)")

    # Relecture du répertoire central : noms + tailles.
    expected = {p.relative_to(src).as_posix(): p.stat().st_size for p in files}
    with zipfile.ZipFile(out) as zf:
        infos = {zi.filename: zi.file_size for zi in zf.infolist()}
    missing = sorted(set(expected) - set(infos))
    extra = sorted(set(infos) - set(expected))
    bad = sorted(k for k in expected if k in infos and infos[k] != expected[k])
    if missing or extra or bad:
        raise SystemExit(f"[ERREUR] ZIP incohérent : missing={missing} extra={extra} bad={bad}")
    log(f"Vérifié : {len(infos)} entrées, tailles conformes (CRC32 revérifié par l'app à l'extraction).")
    return 0


def main() -> int:
    try:
        sys.stdout.reconfigure(errors="replace")
    except Exception:
        pass
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--src", required=True, type=Path)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--keep", action="store_true", help="ne pas supprimer un --out existant")
    a = p.parse_args()
    return make_zip(a.src, a.out, keep=a.keep)


if __name__ == "__main__":
    sys.exit(main())
