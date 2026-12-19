#!/usr/bin/env python3
"""Génère `game_catalog.json` : inventaire complet et identifié des fichiers
du jeu (tous les fichiers de --root, gardés par groupe) embarqué dans l'app.

L'app s'en sert pour demander à l'utilisateur ce qu'il veut garder, calculer
la taille de la sélection, vérifier l'espace libre de l'iPhone, puis
n'importer que les fichiers choisis depuis la source sélectionnée
(dossier ou ZIP).

Exemple :
    python tools/make_catalog.py --root "D:\\Games\\Grand Theft Auto VI\\game" `
        --out ios/GTA6Port/Resources/game_catalog.json
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pack_game_data as pg  # noqa: E402

# (id, titre, sous-titre, icône SF Symbol, obligatoire, motifs de règles)
# Les fichiers sans règle (hors tier 0) forment le groupe « core ».
GROUPS = [
    ("story", "Scénario & missions", "pack/story000 — assets de l'histoire", "book.fill",
     False, {"pack/story000/**"}),
    ("movies", "Cinématiques", "movies.rpf — cinématiques pré-rendues", "film.fill",
     False, {"movies.rpf"}),
    ("navmeshes", "Navigation des PNJ", "navmeshes.rpf — déplacements PNJ/trafic", "map.fill",
     False, {"navmeshes.rpf"}),
    ("anim", "Animations", "anim.rpf — animations des personnages", "figure.walk",
     False, {"anim.rpf"}),
    ("packs", "Packs divers", "packs.rpf — packs additionnels", "shippingbox.fill",
     False, {"packs.rpf"}),
    ("restofworld", "Décor secondaire", "Rest of world — décors hors zone principale", "globe.europe.africa.fill",
     False, {"pack/core_restofworld/**", "pack/story000_restofworld/**"}),
    ("minigames", "Mini-jeux", "Mini-jeux partagés", "gamecontroller.fill",
     False, {"pack/shared_minigame000/**"}),
    ("bvh", "Caches BVH4", "Caches d'accélération géométrie (recalculés au chargement)", "cube.transparent.fill",
     False, {"pack/**/*_bvh4/**"}),
    ("platform", "Fichiers Xbox / plateforme", "ttdb, .ttpf, exe, dll, xvd, licences — inutilisables sur iOS",
     "xmark.bin.fill", False, None),
]

PATTERN_TO_GROUP = {p: gid for gid, _, _, _, _, pats in GROUPS if pats for p in pats}


def group_of(rule) -> str:
    if rule is None:
        return "core"
    return PATTERN_TO_GROUP.get(rule.pattern, "platform")


def build(root: Path, out: Path) -> int:
    a = pg.scan(root)
    pg.classify(a)
    buckets: dict[str, list[dict]] = {g[0]: [] for g in GROUPS}
    buckets["core"] = []
    for f in a.files:
        gid = group_of(f.rule)
        item = {"path": f.rel, "size": f.size}
        if f.rel == "audio.rpf":
            # Le dossier source peut fournir l'audio réduit (audio_lite.rpf) :
            # l'app le préfère et l'installe sous le nom audio.rpf.
            item["aliases"] = ["audio_lite.rpf"]
        buckets[gid].append(item)

    def total(items):
        return sum(i["size"] for i in items)

    groups = [{
        "id": "core",
        "title": "Monde & moteur",
        "subtitle": "Niveaux, data, shaders, textures, scripts — indispensables",
        "icon": "cpu.fill",
        "required": True,
        "defaultOn": True,
        "files": sorted(buckets["core"], key=lambda i: -i["size"]),
    }]
    # Audio juste après le cœur (extrait du paquet « platform »).
    audio_items = [i for i in buckets["platform"] if i["path"] == "audio.rpf"]
    if audio_items:
        buckets["platform"] = [i for i in buckets["platform"] if i["path"] != "audio.rpf"]
        groups.append({
            "id": "audio",
            "title": "Audio",
            "subtitle": "Voix, véhicules, ambiances, SFX (audio_lite.rpf préféré s'il est fourni)",
            "icon": "speaker.wave.2.fill",
            "required": False,
            "defaultOn": True,
            "files": audio_items,
        })
    for gid, title, subtitle, icon, required, _ in GROUPS:
        items = sorted(buckets.get(gid, []), key=lambda i: -i["size"])
        if not items:
            continue
        groups.append({
            "id": gid,
            "title": title,
            "subtitle": subtitle,
            "icon": icon,
            "required": required,
            "defaultOn": False,
            "files": items,
        })

    catalog = {
        "schemaVersion": 2,
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sourceRoot": str(root),
        "totalFiles": len(a.files),
        "totalBytes": sum(f.size for f in a.files),
        "audioReduced": {
            "path": "audio.rpf",
            "reducedAlias": "audio_lite.rpf",
            "note": "Audio réduit (tools/rebuild_audio_rpf.py) : sans radios, musique, dispatch ni dialogues des piétons.",
        },
        "groups": groups,
    }
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(catalog, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Catalog : {out} — {len(a.files)} fichiers, {catalog['totalBytes'] / 1e9:.2f} Go décimaux, {len(groups)} groupes")
    for grp in groups:
        t = total(grp["files"])
        print(f"  {grp['id']:12} n={len(grp['files']):3} {t / 1e9:8.2f} Go déc ({t / 1024**3:7.2f} GiB)  {grp['title']}")
    covered = sum(len(g["files"]) for g in groups)
    if covered != len(a.files):
        raise SystemExit(f"[ERREUR] {len(a.files) - covered} fichiers non classés")
    return 0


def main() -> int:
    try:
        sys.stdout.reconfigure(errors="replace")
    except Exception:
        pass
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root", required=True, type=Path)
    p.add_argument("--out", default=Path("ios/GTA6Port/Resources/game_catalog.json"), type=Path)
    a = p.parse_args()
    return build(a.root, a.out)


if __name__ == "__main__":
    sys.exit(main())
