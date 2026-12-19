#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
GTA6 iOS Port - Reconstruction d'un `audio.rpf` allégé (RPF9 Xbox Series).

But : retirer les radios (Core.RadioStation.*), la musique (Core.Score*), la
radio dispatch/police (Core.Dispatch.*) et les dialogues des piétons
(Core.Speech.Ped, ~13,2 GiB) pour que le paquet `iphone` (monde + audio + base)
tienne largement SOUS 100 Go décimaux (~79 Go), tout en gardant les dialogues
du joueur (Speech.Player/VOFX), les ambiances, les véhicules et les SFX.
`--keep-ped-speech` conserve Core.Speech.Ped (archive ~16 Go au lieu de ~1,8 Go).

Ce script NE MODIFIE JAMAIS le dossier du jeu (`--game-root`) : il lit les
archives sources, travaille dans `--work`, écrit l'archive reconstruite dans
`--out`, puis nettoie `--work`.

Dépendance : l'outil open-source `vicerpf` (https://github.com/0x000NULL/vicerpf)
et une liste de noms (`vicerpf names build` ou l'export `names.tsv.gz` aplati
en un nom par ligne). Les clés sont lues par vicerpf dans VOTRE
`game_scarlett_master.exe` ; rien du jeu n'est inclus dans ce dépôt.

Exemple :
  python tools/rebuild_audio_rpf.py ^
      --vicerpf C:\\tools\\vicerpf.exe ^
      --names C:\\tools\\names.txt ^
      --game-root "D:\\Games\\Grand Theft Auto VI\\game" ^
      --work "D:\\gta6-ios\\work" ^
      --out "D:\\gta6-ios\\modified\\audio.rpf"

Notes honnêtes :
- `vicerpf repack --only` écrit une table des matières en clair et une
  signature qui ne correspond plus : l'archive se charge avec le mod loader
  (ou un runtime qui ignore la signature, comme notre portage iOS).
- Les packs retirés sont nommés explicitement dans le rapport JSON produit
  à côté de l'archive (`<out>.report.json`).
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path


def _configure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


_configure_stdio()

GB = 1000 ** 3
GIB = 1024 ** 3
# adressé par le hash name64("core.metadata") = 224809cfb0444ed7 (les noms
# « à points » de la table de noms ne se résolvent pas en chemin par vicerpf).
PACKLIST_ENTRY = "224809cfb0444ed7/config/packlist_rel.txt"
REMOVE_PREFIXES_DEFAULT = ("Core.RadioStation.", "Core.Score", "Core.Dispatch.", "Core.Speech.Ped")


def now() -> str:
    return time.strftime("%H:%M:%S")


def log(msg: str) -> None:
    print(f"[{now()}] {msg}", flush=True)


def run(cmd: list[str], capture: bool = False) -> subprocess.CompletedProcess:
    log("$ " + " ".join(f'"{c}"' if " " in c else c for c in cmd[:6])
        + (" ..." if len(cmd) > 6 else ""))
    if capture:
        proc = subprocess.run(cmd, capture_output=True)
        if proc.returncode != 0:
            sys.stderr.write(proc.stderr.decode("utf-8", "replace"))
            raise SystemExit(f"Échec ({proc.returncode}) : {cmd[0]}")
        return proc
    proc = subprocess.run(cmd)
    if proc.returncode != 0:
        raise SystemExit(f"Échec ({proc.returncode}) : {cmd[0]}")
    return proc


def vp_json_lines(text: str) -> list[dict]:
    rows = []
    for line in text.splitlines():
        line = line.strip().lstrip("\ufeff")
        if line.startswith("{"):
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    return rows


def decode_text(raw: bytes) -> str:
    if raw[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return raw.decode("utf-16", "replace")
    return raw.decode("utf-8", "replace")


def main() -> int:
    ap = argparse.ArgumentParser(description="Reconstruit un audio.rpf sans radios ni musique (RPF9).")
    ap.add_argument("--vicerpf", required=True, help="Chemin vers vicerpf.exe")
    ap.add_argument("--game-root", default=r"C:\Games\Grand Theft Auto VI\game",
                    help="Dossier contenant audio.rpf et game_scarlett_master.exe (lecture seule)")
    ap.add_argument("--audio", default=None,
                    help="Archive audio.rpf source (défaut : --game-root/audio.rpf). Permet de "
                         "repartir d'une archive déjà réduite pour retirer d'autres packs.")
    ap.add_argument("--keep-ped-speech", action="store_true",
                    help="Conserver Core.Speech.Ped (dialogues des piétons, ~13,2 GiB) : "
                         "archive ~16 Go au lieu de ~1,8 Go")
    ap.add_argument("--exe", default=None, help="game_scarlett_master.exe (défaut : --game-root/game_scarlett_master.exe)")
    ap.add_argument("--names", required=True, help="Liste de noms vicerpf (un nom par ligne)")
    ap.add_argument("--work", required=True, help="Dossier de travail temporaire (même volume que --out conseillé)")
    ap.add_argument("--out", required=True, help="Archive audio.rpf reconstruite")
    ap.add_argument("--keep-radio-score", action="store_true",
                    help="Ne retire rien (test de repack à l'identique)")
    ap.add_argument("--keep-work", action="store_true", help="Conserver le dossier de travail")
    ap.add_argument("--remove-prefix", action="append", default=None,
                    help="Préfixe de pack à retirer (répétable ; défaut : radio, score, dispatch)")
    ap.add_argument("--reuse-extract", default=None, metavar="DIR",
                    help="Réutiliser un dossier d'extraction déjà produit (extract/audio.rpf) "
                         "au lieu de relancer vicerpf extract (reprise après interruption)")
    args = ap.parse_args()
    remove_prefixes = tuple(args.remove_prefix) if args.remove_prefix else REMOVE_PREFIXES_DEFAULT

    v = str(Path(args.vicerpf).resolve())
    game = Path(args.game_root)
    exe = str(Path(args.exe).resolve()) if args.exe else str((game / "game_scarlett_master.exe").resolve())
    names = str(Path(args.names).resolve())
    audio = str((Path(args.audio).resolve() if args.audio else (game / "audio.rpf").resolve()))
    work = Path(args.work).resolve()
    out = Path(args.out).resolve()
    for p, label in ((v, "vicerpf"), (exe, "exécutable"), (names, "liste de noms"), (audio, "audio.rpf")):
        if not Path(p).is_file():
            raise SystemExit(f"{label} introuvable : {p}")
    if out == Path(audio):
        raise SystemExit("--out ne peut pas être la même archive que l'archive source lue.")
    out.parent.mkdir(parents=True, exist_ok=True)
    reuse_dir = Path(args.reuse_extract).resolve() if args.reuse_extract else None
    if reuse_dir is None and work.exists():
        raise SystemExit(f"Le dossier de travail existe déjà : {work} (supprimez-le ou changez --work)")
    work.mkdir(parents=True, exist_ok=True)
    if reuse_dir is not None and not reuse_dir.is_dir():
        raise SystemExit(f"Dossier d'extraction réutilisable introuvable : {reuse_dir}")

    base = [v, "--exe", exe, "--names", names]

    # 1) Cartographie archive -> nom de pack (name64("sfx/<pack>")).
    log("Lecture de la table des matières de audio.rpf ...")
    proc = run(base + ["--json", "ls", "-l", audio], capture=True)
    entries = vp_json_lines(proc.stdout.decode("utf-8", "replace"))
    by_hash = {str(e.get("hash", "")).lower(): e for e in entries if e.get("hash")}
    if not by_hash:
        raise SystemExit("Aucune entrée lue dans audio.rpf")
    proc = run(base + ["cat", os.path.join(audio, PACKLIST_ENTRY)], capture=True)
    packs = [ln.strip() for ln in decode_text(proc.stdout).splitlines() if ln.strip()]
    log(f"{len(by_hash)} archives internes, {len(packs)} packs dans packlist_rel.txt")

    variants = [("core.metadata", "core.metadata")] + [(p, "sfx/" + p) for p in packs]
    mapping: list[dict] = []
    for i in range(0, len(variants), 80):
        batch = variants[i:i + 80]
        hp = run(base + ["hash", "name64"] + [s for _, s in batch], capture=True)
        hashes = [h.strip().lower().replace("0x", "").rjust(16, "0") for h in hp.stdout.decode().split()]
        for (pack, _), hh in zip(batch, hashes):
            e = by_hash.get(hh)
            if e is None:
                continue
            mapping.append({"pack": pack, "hash": hh, "size": int(e.get("size", 0))})
    mapped_hashes = {m["hash"] for m in mapping}
    unmapped = sorted(set(by_hash) - mapped_hashes)
    if unmapped:
        log(f"ATTENTION : {len(unmapped)} archive(s) interne(s) non identifiée(s) : {unmapped[:5]}")
    log(f"Correspondances : {len(mapping)} / {len(by_hash)}")

    def removed(pack: str) -> bool:
        if args.keep_radio_score:
            return False
        if args.keep_ped_speech and pack == "Core.Speech.Ped":
            return False
        return pack.startswith(remove_prefixes)

    kept = [m for m in mapping if not removed(m["pack"])]
    dropped = [m for m in mapping if removed(m["pack"])]
    keep_hashes = {m["hash"] for m in kept} | set(unmapped)  # on ne perd jamais une archive non identifiée
    dropped_bytes = sum(m["size"] for m in dropped)
    kept_bytes = sum(int(by_hash[h].get("size", 0)) for h in keep_hashes)
    log(f"À retirer : {len(dropped)} packs / {dropped_bytes / GIB:.2f} GiB ({dropped_bytes / GB:.2f} Go)")
    log(f"À conserver : {len(keep_hashes)} archives / {kept_bytes / GIB:.2f} GiB ({kept_bytes / GB:.2f} Go)")

    # 2) Extraction NON récursive dans le dossier de travail (ou réutilisation
    #    d'une extraction complète déjà présente sur disque).
    if reuse_dir is not None:
        src_dir = reuse_dir
        log(f"Réutilisation de l'extraction existante : {src_dir}")
        files = {p.stem.lower(): p for p in src_dir.iterdir() if p.is_file()}
        bad = [h for h in sorted(keep_hashes)
               if h not in files
               or files[h].stat().st_size != int(by_hash[h].get("size", 0))]
        if bad:
            raise SystemExit(f"Extraction réutilisée incomplète (taille/absence) : {bad[:5]}")
    else:
        extract_dir = work / "extract"
        run(base + ["extract", audio, "-o", str(extract_dir)])
        src_dir = extract_dir / "audio.rpf"
        files = {p.stem.lower(): p for p in src_dir.iterdir() if p.is_file()}
        missing = sorted(h for h in keep_hashes if h not in files)
        if missing:
            raise SystemExit(f"Extraction incomplète, fichiers absents : {missing[:5]}")

    # 3) Dossier « kept » avec liens physiques (aucun espace disque supplémentaire).
    keep_root = work / "keep"
    if reuse_dir is not None and keep_root.exists():
        shutil.rmtree(keep_root, ignore_errors=True)
    keep_dir = keep_root / "audio.rpf"
    keep_dir.mkdir(parents=True, exist_ok=True)
    for h in sorted(keep_hashes):
        src = files[h]
        dst = keep_dir / src.name
        try:
            os.link(src, dst)
        except OSError:
            shutil.copy2(src, dst)

    # 4) Repack --only : nouvelle archive avec les seules archives conservées.
    log("Repack RPF9 (--only) ...")
    run(base + ["repack", "--only", audio, str(keep_dir), "-o", str(out)])

    # 5) Relecture de contrôle de l'archive produite.
    proc = run(base + ["--json", "info", str(out)], capture=True)
    info = vp_json_lines(proc.stdout.decode("utf-8", "replace"))
    proc = run(base + ["--json", "ls", "-l", str(out)], capture=True)
    new_entries = vp_json_lines(proc.stdout.decode("utf-8", "replace"))
    new_hashes = {str(e.get("hash", "")).lower() for e in new_entries}
    ok = new_hashes == keep_hashes
    size = out.stat().st_size
    report = {
        "schema": 1,
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sourceArchive": audio,
        "outputArchive": str(out),
        "outputBytes": size,
        "outputGiB": round(size / GIB, 3),
        "outputGB": round(size / GB, 3),
        "keptEntries": len(keep_hashes),
        "droppedEntries": len(dropped),
        "droppedBytes": dropped_bytes,
        "droppedGiB": round(dropped_bytes / GIB, 3),
        "droppedGB": round(dropped_bytes / GB, 3),
        "hashSetMatches": ok,
        "kept": sorted(kept, key=lambda m: -m["size"]),
        "dropped": sorted(dropped, key=lambda m: -m["size"]),
        "unidentifiedKept": unmapped,
        "vicerpfInfo": info[0] if info else None,
    }
    report_path = out.with_suffix(out.suffix + ".report.json")
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    log(f"Archive écrite : {out} ({size / GB:.2f} Go / {size / GIB:.2f} GiB)")
    log(f"Ensemble des entrées identique : {'OUI' if ok else 'NON'} — rapport : {report_path}")
    if not ok:
        raise SystemExit("Le repack ne contient pas exactement les entrées attendues ; sortie conservée pour analyse.")

    if not args.keep_work:
        log("Nettoyage du dossier de travail ...")
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
