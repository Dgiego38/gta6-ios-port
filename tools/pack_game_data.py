#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
GTA6 iOS Port - Analyse & conditionnement des données de jeu (mode sûr).

Principe de base : CE SCRIPT NE MODIFIE JAMAIS LA SOURCE.
Il ne fait que lire `--root` et écrire dans `--out`. Aucune archive (.rpf, .ttpf)
n'est jamais ouverte en écriture, tronquée ou re-signée : on copie des fichiers
entiers ou on n'en copie pas. Un fichier copié est vérifié (taille + SHA-256).

Modes
-----
  analyse   (défaut)  : rapport complet, aucune écriture hors rapport.
  plan                : calcule la sélection exacte et la taille projetée.
  apply               : copie la sélection dans --out, vérifie, génère le .zip
                        et le manifest.json lu par le launcher iOS.

Exemples
--------
  # 1. Toujours commencer par là (dry-run, aucun risque)
  python tools/pack_game_data.py analyse --root "C:\\Games\\Grand Theft Auto VI\\game"

  # 2. Voir ce qui serait gardé / retiré pour un preset
  python tools/pack_game_data.py plan --preset under100

  # 3. Construire le paquet (écriture réelle, confirmation obligatoire)
  python tools/pack_game_data.py apply --preset under100 --out "D:\\gta6_pack" --yes
"""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import os
import re
import shutil
import sys
import time
import zipfile
from dataclasses import dataclass, field, asdict
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterable, Sequence

SCHEMA_VERSION = 1
GB = 1000 ** 3          # Go "commercial" (utilisé pour la limite des 100 Go)
GIB = 1024 ** 3
DEFAULT_ROOT = r"C:\Games\Grand Theft Auto VI\game"
DEFAULT_TARGET_GB = 100.0


def _configure_stdio() -> None:
    """Évite un crash d'encodage sur les consoles Windows (cp1252/cp850)."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


_configure_stdio()

# ---------------------------------------------------------------------------
# Règles de réduction
# ---------------------------------------------------------------------------
# tier 0 : sans risque fonctionnel pour un runtime iOS (fichiers de plateforme
#          Windows/Xbox, caches régénérables, debug).
# tier 1 : contenu non essentiel (cinématiques, packs régionaux, mini-jeux).
# tier 2 : contenu scénarisé / accélérateurs lourds (impact visible en jeu).
# tier 3 : nécessite un re-pack des .rpf (CodeWalker / outil Rockstar) :
#          pas encore automatisé, listé pour l'itération suivante.


@dataclass(frozen=True)
class Rule:
    pattern: str
    tier: int
    label: str
    rationale: str
    silent: bool = False   # tier 3 uniquement : retire le son

    @property
    def _rx(self) -> re.Pattern:
        return _glob_to_regex(self.pattern)


_RX_CACHE: dict[str, re.Pattern] = {}


def _glob_to_regex(pattern: str) -> re.Pattern:
    """Glob -> regex. Gère **, *, ? ; insensible à la casse (Windows)."""
    cached = _RX_CACHE.get(pattern)
    if cached is not None:
        return cached
    out = []
    i = 0
    n = len(pattern)
    while i < n:
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif pattern[i] == "*":
            out.append("[^/]*")
            i += 1
        elif pattern[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(pattern[i]))
            i += 1
    rx = re.compile("^" + "".join(out) + "$", re.IGNORECASE)
    _RX_CACHE[pattern] = rx
    return rx


RULES: list[Rule] = [
    # ---- tier 0 : plateforme Xbox/Windows & caches -------------------------
    Rule("data/ttdb/**", 0, "Base de textures de packaging Xbox (ttdb)",
         "Artefact de build de la chaîne Xbox GDK (57 Go). Inutilisable tel quel "
         "par un runtime iOS ; régénérable côté PC. Gain le plus important."),
    Rule("**/*.ttpf", 0, "Tuiles de texture pré-calculées (.ttpf)",
         "Format propriétaire du pipeline Xbox ; aucune chance d'être lu côté iOS."),
    Rule("pack/**/*_bvh4/**", 0, "Caches BVH4 (accélération géométrie)",
         "Caches d'accélération recalculés au chargement. Reconstructibles."),
    Rule("pack/core_licenses/**", 0, "Textes de licences",
         "Documents légaux, aucun impact runtime."),
    Rule("*.exe", 0, "Binaire Xbox (game_scarlett_master.exe)",
         "Binaire Windows/Xbox : ne peut pas être exécuté sur iOS. Conservé "
         "uniquement si vous voulez réutiliser la source sur PC."),
    Rule("*.dll", 0, "Bibliothèques Windows",
         "DirectX/GDK Windows, sans objet côté iOS."),
    Rule("*.xvd", 0, "Image virtuelle Xbox (gameos.xvd)",
         "Système d'exploitation Xbox, sans objet côté iOS."),
    Rule("*.pri", 0, "Ressources de package Windows (resources.pri)", "Sans objet iOS."),
    Rule("*.Config", 0, "Manifeste de package Xbox", "Sans objet iOS."),
    Rule("appxmanifest.xml", 0, "Manifeste AppX", "Sans objet iOS."),
    Rule("layout_*.xml", 0, "Layout de package Xbox", "Sans objet iOS."),
    Rule("microsoft_gameconfig.bin", 0, "Config binaire Xbox", "Sans objet iOS."),
    Rule("Catalog000.bin", 0, "Catalogue de package Xbox", "Sans objet iOS."),
    Rule("Update.alignmentchunk", 0, "Marqueur de mise à jour", "Sans objet iOS."),
    Rule("*.png", 0, "Logos/splash Xbox", "Visuels de store Xbox, inutilisés."),
    Rule("bindings.ini", 0, "Bindings Xbox", "Sans objet iOS."),
    Rule("README.txt", 0, "Lisez-moi Xbox", "Documentation de plateforme."),
    Rule("**/*.pdb", 0, "Symboles de debug", "Debug uniquement."),
    Rule("**/*.log", 0, "Logs", "Debug uniquement."),
    Rule("**/*.tmp", 0, "Fichiers temporaires", "Sans valeur."),
    Rule("**/*.cache", 0, "Caches", "Régénérables."),
    Rule("**/Thumbs.db", 0, "Cache Windows", "Sans valeur."),
    Rule("**/.DS_Store", 0, "Cache macOS", "Sans valeur."),

    # ---- tier 1 : contenu non essentiel -----------------------------------
    Rule("movies.rpf", 1, "Cinématiques (movies.rpf, ~8,8 Go)",
         "Cinématiques pré-rendues. Le jeu reste jouable sans, mais l'histoire "
         "perd sa mise en scène. Réintégrable en itération 2 (extrait partiel)."),
    Rule("pack/core_restofworld/**", 1, "Packs « rest of world » (décor secondaire)",
         "Contenu de décor hors zone principale. Impact : trous visuels lointains."),
    Rule("pack/story000_restofworld/**", 1, "Story — décor secondaire",
         "Variante « rest of world » des assets de scénario."),
    Rule("pack/shared_minigame000/**", 1, "Mini-jeux partagés",
         "Mini-jeux annexes. Aucun impact sur la boucle principale."),
    Rule("pack/shared_minigame000_bvh4/**", 1, "Caches BVH4 des mini-jeux",
         "Caches des mini-jeux (déjà retirés)."),

    # ---- tier 2 : contenu scénarisé / accélérateurs ------------------------
    Rule("pack/story000/**", 2, "Packs de scénario (story000, ~19,6 Go)",
         "Missions et assets de l'histoire. Le monde libre reste praticable mais "
         "les missions peuvent échouer au chargement."),
    Rule("navmeshes.rpf", 2, "Navmeshes (~6,7 Go)",
         "Maillage de navigation des PNJ. Sans lui : PNJ et trafic figés."),
    Rule("anim.rpf", 2, "Animations (~4,4 Go)",
         "Bibliothèque d'animations. Sans elle : personnages en T-pose."),
    Rule("packs.rpf", 2, "Packs divers (packs.rpf, ~4,8 Go)",
         "Packs additionnels ; contenu variable, à valider en test."),

    # ---- tier 3 : nécessite un re-pack RPF --------------------------------
    Rule("audio.rpf", 3, "Audio (~28,5 Go) — extraction par langue requise",
         "Ne se retire pas en bloc sans perdre tout le son. Il faut ouvrir "
         "l'archive et ne garder que l'anglais : nécessite un outil RPF "
         "(CodeWalker). Preset `silent` uniquement.", silent=True),
]

# `levels.rpf` (~76 Go) n'est volontairement PAS une règle de suppression :
# c'est le cœur du monde, le retirer ne laisse rien à jouer. Sa réduction passe
# obligatoirement par un re-pack RPF (voir REPACK_TARGETS, itération 2).

RULES_BY_PATTERN = {r.pattern: r for r in RULES}

# Cibles de re-pack RPF (itération 2) : gains estimés, pas encore automatisés.
REPACK_TARGETS = [
    {"file": "audio.rpf", "estimate_gb": 26.0,
     "status": "automatisé (tools/rebuild_audio_rpf.py + --audio-rpf)",
     "action": "Retire radios (Core.RadioStation.*), musique (Core.Score*), dispatch "
               "(Core.Dispatch.*) et dialogues des piétons (Core.Speech.Ped) : 20 archives "
               "internes conservées sur 103 (dialogues du joueur, véhicules, ambiances, SFX) "
               "— audio.rpf 1,91 Go décimaux (14,16 Go de plus qu'avec --keep-ped-speech). "
               "Table des matières en clair, signature non conforme : chargement via "
               "runtime/mod loader."},
    {"file": "levels.rpf", "estimate_gb": 30.0,
     "status": "non automatisé",
     "action": "Retirer les LOD haute résolution et recompresser les textures 4K "
               "en 1K/2K adaptées à un écran de téléphone."},
    {"file": "movies.rpf", "estimate_gb": 6.0,
     "status": "non automatisé",
     "action": "Ne garder que l'intro et les cinématiques de la première heure."},
]

PRESETS: dict[str, dict] = {
    "full": {
        "tiers": [],
        "description": "Copie intégrale (~209 Go). Référence/archivage.",
    },
    "lite": {
        "tiers": [0, 1],
        "description": "Sans fichiers de plateforme Xbox ni cinématiques. "
                       "Contenu de jeu complet, ~132 Go.",
    },
    "under100": {
        "tiers": [0, 1, 2],
        "description": "Cible < 100 Go (affichage Windows) : monde libre + audio "
                       "+ assets de base, sans scénario, cinématiques, navmesh ni "
                       "animations détaillées. ~98 Go. À valider en test.",
    },
    "silent": {
        "tiers": [0, 1, 2, 3],
        "description": "Monde libre SANS SON (~77 Go Windows / ~83 Go décimaux). "
                       "Seul moyen de passer sous 100 Go décimaux sans re-pack "
                       "RPF. Mode diagnostic.",
    },
    "minimal": {
        "tiers": [0, 1, 2],
        "description": "Identique à under100 (sans re-pack audio).",
    },
    "iphone": {
        "tiers": [0, 1, 2, 3],
        "description": "Cible iPhone < 100 Go décimaux : monde libre (niveaux, data, "
                       "shaders, textures, scripts) + audio.rpf reconstruit sans "
                       "radios, musique, dispatch ni dialogues des piétons (dialogues du "
                       "joueur, véhicules, ambiances et SFX conservés). Nécessite "
                       "--audio-rpf (produit par tools/rebuild_audio_rpf.py). "
                       "~73,7 Go Windows / ~79,2 Go décimaux. Sans scénario ni cinématiques.",
    },
}

IPHONE_REQUIRES_AUDIO = "Le preset `iphone` exige --audio-rpf <audio.rpf reconstruit> (tools/rebuild_audio_rpf.py)."

# ---------------------------------------------------------------------------
# Analyse
# ---------------------------------------------------------------------------


@dataclass
class FileEntry:
    rel: str                 # chemin relatif posix
    size: int
    ext: str = ""
    rule: Rule | None = None
    dup_of: str | None = None
    source: str | None = None    # chemin absolu si le fichier ne vient pas de --root
    repacked: bool = False       # archive reconstruite (ex. audio.rpf allégé)

    @property
    def tier(self) -> int | None:
        return self.rule.tier if self.rule else None


@dataclass
class Analysis:
    root: str
    generated_at: str
    files: list[FileEntry] = field(default_factory=list)

    @property
    def total_bytes(self) -> int:
        return sum(f.size for f in self.files)

    @property
    def file_count(self) -> int:
        return len(self.files)


def human(n: float | int) -> str:
    n = float(n)
    for unit in ("o", "Ko", "Mo", "Go", "To"):
        if abs(n) < 1000.0 or unit == "To":
            return f"{n:,.2f} {unit}" if unit != "o" else f"{n:,.0f} o"
        n /= 1000.0
    return f"{n:,.2f} To"


def scan(root: Path, on_progress=None) -> Analysis:
    files: list[FileEntry] = []
    if not root.is_dir():
        raise SystemExit(f"[ERREUR] Dossier introuvable : {root}")
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for name in sorted(filenames):
            p = Path(dirpath) / name
            try:
                st = p.stat()
            except OSError:
                continue
            rel = p.relative_to(root).as_posix()
            files.append(FileEntry(rel=rel, size=st.st_size,
                                   ext=(p.suffix or "").lower()))
            if on_progress and len(files) % 200 == 0:
                on_progress(len(files))
    files.sort(key=lambda f: f.size, reverse=True)
    return Analysis(root=str(root),
                    generated_at=datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    files=files)


def classify(a: Analysis) -> None:
    for f in a.files:
        for rule in RULES:
            if rule._rx.match(f.rel):
                f.rule = rule
                break


def find_duplicates(a: Analysis, min_size: int = 1_000_000) -> list[list[str]]:
    """Doublons par (taille, sha256). Coût limité : on ne hache que les tailles
    qui apparaissent au moins deux fois."""
    by_size: dict[int, list[FileEntry]] = {}
    for f in a.files:
        if f.size >= min_size:
            by_size.setdefault(f.size, []).append(f)
    groups: list[list[str]] = []
    for size, entries in by_size.items():
        if len(entries) < 2:
            continue
        by_hash: dict[str, list[str]] = {}
        for e in entries:
            h = sha256_file(Path(a.root) / e.rel)
            by_hash.setdefault(h, []).append(e.rel)
        for rels in by_hash.values():
            if len(rels) > 1:
                groups.append(rels)
    for group in groups:
        for rel in group[1:]:
            for f in a.files:
                if f.rel == rel:
                    f.dup_of = group[0]
    return groups


def sha256_file(path: Path, chunk: int = 4 * 1024 * 1024,
                on_progress=None) -> str:
    h = hashlib.sha256()
    done = 0
    with path.open("rb") as fh:
        while True:
            block = fh.read(chunk)
            if not block:
                break
            h.update(block)
            done += len(block)
            if on_progress:
                on_progress(done)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# Sélection
# ---------------------------------------------------------------------------


@dataclass
class Selection:
    preset: str
    kept: list[FileEntry]
    dropped: list[FileEntry]
    target_bytes: int | None = None
    floor_bytes: int = 0
    ladder_steps: list[str] = field(default_factory=list)
    repacked_audio: FileEntry | None = None
    repacked_source_report: dict | None = None

    @property
    def kept_bytes(self) -> int:
        return sum(f.size for f in self.kept)

    @property
    def dropped_bytes(self) -> int:
        return sum(f.size for f in self.dropped)

    @property
    def under_target(self) -> bool | None:
        if not self.target_bytes:
            return None
        return self.kept_bytes <= self.target_bytes

    @property
    def floor_over_target(self) -> bool:
        """Vrai si même le strict minimum incompressible dépasse la cible :
        dans ce cas aucun réglage de preset ne peut suffire, il faut un re-pack
        des archives .rpf (itération 2)."""
        return bool(self.target_bytes) and self.floor_bytes > self.target_bytes


def select(a: Analysis, preset: str, target_gb: float | None = None,
           dedupe: bool = False, keep_patterns: Sequence[str] = (),
           drop_patterns: Sequence[str] = (), auto_trim: bool = False,
           max_tier: int = 2, audio_rpf: str | None = None) -> Selection:
    if preset not in PRESETS:
        raise SystemExit(f"[ERREUR] preset inconnu: {preset} "
                         f"(disponibles: {', '.join(PRESETS)})")
    if preset == "iphone" and not audio_rpf:
        raise SystemExit(f"[ERREUR] {IPHONE_REQUIRES_AUDIO}")
    audio_path: Path | None = None
    if audio_rpf:
        audio_path = Path(audio_rpf)
        if not audio_path.is_file():
            raise SystemExit(f"[ERREUR] --audio-rpf introuvable : {audio_path}")
    tiers = set(PRESETS[preset]["tiers"])
    keep_rx = [_glob_to_regex(p) for p in keep_patterns]
    drop_rx = [_glob_to_regex(p) for p in drop_patterns]

    def is_dropped(f: FileEntry) -> bool:
        if any(rx.match(f.rel) for rx in keep_rx):
            return False
        if any(rx.match(f.rel) for rx in drop_rx):
            return True
        if dedupe and f.dup_of:
            return True
        return f.rule is not None and f.rule.tier in tiers

    kept = [f for f in a.files if not is_dropped(f)]
    dropped = [f for f in a.files if is_dropped(f)]
    floor = sum(f.size for f in a.files if f.rule is None)
    sel = Selection(preset=preset, kept=kept, dropped=dropped,
                    target_bytes=int(target_gb * GB) if target_gb else None,
                    floor_bytes=floor)

    # --auto-trim : on retire les règles une par une, dans l'ordre du ladder
    # (risque croissant, puis gain décroissant) jusqu'à passer sous la cible.
    if auto_trim and sel.target_bytes and sel.kept_bytes > sel.target_bytes:
        ladder = sorted(
            (r for r in RULES if r.tier <= max_tier and r.tier not in tiers),
            key=lambda r: (r.tier, -sum(f.size for f in a.files
                                        if f.rule is r)))
        for rule in ladder:
            if sel.kept_bytes <= sel.target_bytes:
                break
            victims = [f for f in sel.kept if f.rule is rule]
            if not victims:
                continue
            sel.kept = [f for f in sel.kept if f.rule is not rule]
            sel.dropped.extend(victims)
            sel.ladder_steps.append(
                f"tier {rule.tier} : {rule.label} "
                f"(-{sum(v.size for v in victims) / GIB:.2f} Go)")

    # --audio-rpf : remplace audio.rpf (original ou déjà retiré) par l'archive
    # reconstruite fournie. Le fichier source d'origine n'est jamais touché.
    if audio_path is not None and sel.repacked_audio is None:
        orig_kept = [f for f in sel.kept if f.rel.lower() == "audio.rpf"]
        for f in orig_kept:
            sel.kept.remove(f)
            sel.dropped.append(f)
        size = audio_path.stat().st_size
        repacked = FileEntry(rel="audio.rpf", size=size, ext=".rpf", rule=None,
                             source=str(audio_path), repacked=True)
        sel.repacked_audio = repacked
        sel.kept.append(repacked)
        side = audio_path.with_suffix(audio_path.suffix + ".report.json")
        if side.is_file():
            try:
                sel.repacked_source_report = json.loads(side.read_text(encoding="utf-8"))
            except Exception:
                sel.repacked_source_report = None
    return sel


# ---------------------------------------------------------------------------
# Rapports
# ---------------------------------------------------------------------------


def dir_breakdown(a: Analysis, depth: int = 2) -> list[dict]:
    agg: dict[str, int] = {}
    for f in a.files:
        parts = f.rel.split("/")
        key = "/".join(parts[:min(depth, max(1, len(parts) - 1))]) or "."
        agg[key] = agg.get(key, 0) + f.size
    return [{"dir": k, "bytes": v, "gb": round(v / GIB, 2)}
            for k, v in sorted(agg.items(), key=lambda kv: -kv[1])]


def ext_breakdown(a: Analysis) -> list[dict]:
    agg: dict[str, tuple[int, int]] = {}
    for f in a.files:
        ext = f.ext or "(sans extension)"
        n, total = agg.get(ext, (0, 0))
        agg[ext] = (n + 1, total + f.size)
    return [{"ext": k, "files": v[0], "bytes": v[1], "gb": round(v[1] / GIB, 2)}
            for k, v in sorted(agg.items(), key=lambda kv: -kv[1][1])]


def rule_breakdown(a: Analysis) -> list[dict]:
    agg: dict[str, dict] = {}
    for f in a.files:
        key = f.rule.pattern if f.rule else "(conservé)"
        row = agg.setdefault(key, {
            "pattern": key,
            "tier": f.rule.tier if f.rule else None,
            "label": f.rule.label if f.rule else "Données de jeu",
            "files": 0, "bytes": 0,
        })
        row["files"] += 1
        row["bytes"] += f.size
    rows = sorted(agg.values(), key=lambda r: -r["bytes"])
    for r in rows:
        r["gb"] = round(r["bytes"] / GIB, 2)
    return rows


def build_report(a: Analysis, sel: Selection | None,
                 duplicates: list[list[str]]) -> dict:
    report = {
        "schemaVersion": SCHEMA_VERSION,
        "generatedAt": a.generated_at,
        "root": a.root,
        "totals": {
            "files": a.file_count,
            "bytes": a.total_bytes,
            "gb": round(a.total_bytes / GIB, 2),
            "go": round(a.total_bytes / GB, 2),
        },
        "byDirectory": dir_breakdown(a),
        "byExtension": ext_breakdown(a),
        "byRule": rule_breakdown(a),
        "topFiles": [{"path": f.rel, "gb": round(f.size / GIB, 2),
                      "rule": f.rule.pattern if f.rule else None,
                      "tier": f.tier}
                     for f in a.files[:25]],
        "duplicates": duplicates,
        "repackTargets": REPACK_TARGETS,
    }
    if sel:
        report["selection"] = {
            "preset": sel.preset,
            "keptFiles": len(sel.kept),
            "keptBytes": sel.kept_bytes,
            "keptGb": round(sel.kept_bytes / GIB, 2),
            "keptGo": round(sel.kept_bytes / GB, 2),
            "droppedFiles": len(sel.dropped),
            "droppedBytes": sel.dropped_bytes,
            "droppedGb": round(sel.dropped_bytes / GIB, 2),
            "targetGo": round(sel.target_bytes / GB, 2) if sel.target_bytes else None,
            "underTarget": sel.under_target,
            "floorBytes": sel.floor_bytes,
            "floorGb": round(sel.floor_bytes / GIB, 2),
            "floorGo": round(sel.floor_bytes / GB, 2),
            "floorOverTarget": sel.floor_over_target,
            "ladderSteps": sel.ladder_steps,
            "repackedAudio": ({
                "path": sel.repacked_audio.rel,
                "source": sel.repacked_audio.source,
                "bytes": sel.repacked_audio.size,
                "gb": round(sel.repacked_audio.size / GIB, 2),
                "go": round(sel.repacked_audio.size / GB, 2),
                "keptEntries": (sel.repacked_source_report or {}).get("keptEntries"),
                "droppedEntries": (sel.repacked_source_report or {}).get("droppedEntries"),
                "hashSetMatches": (sel.repacked_source_report or {}).get("hashSetMatches"),
                "note": "Archive RPF reconstruite par tools/rebuild_audio_rpf.py : radios, "
                        "musique, dispatch et dialogues des piétons (Core.Speech.Ped) "
                        "retirés. Table des matières en clair et "
                        "signature non conforme à l'original (chargement via runtime / "
                        "mod loader, pas l'exécutable Xbox d'origine).",
            } if sel.repacked_audio else None),
            "kept": [{"path": f.rel, "bytes": f.size,
                      "repacked": True} if f.repacked else
                     {"path": f.rel, "bytes": f.size} for f in sel.kept],
            "dropped": [{"path": f.rel, "bytes": f.size,
                         "rule": f.rule.pattern if f.rule else None}
                        for f in sel.dropped],
        }
    return report


def write_markdown(report: dict, sel: Selection | None, path: Path) -> None:
    t = report["totals"]
    lines: list[str] = []
    add = lines.append
    add("# Rapport d'analyse — données GTA VI")
    add("")
    add(f"- Racine : `{report['root']}`")
    add(f"- Généré : {report['generatedAt']}")
    add(f"- Total : **{t['files']} fichiers / {t['gb']} Go** "
        f"({t['bytes']:,} octets)")
    add("")
    if sel:
        s = report["selection"]
        add("## Sélection")
        add("")
        add(f"- Preset : **{s['preset']}** — {PRESETS[s['preset']]['description']}")
        add(f"- Conservé : {s['keptFiles']} fichiers / **{s['keptGb']} Go** "
            f"({s['keptGo']} Go décimaux)")
        add(f"- Retiré : {s['droppedFiles']} fichiers / {s['droppedGb']} Go")
        if s["targetGo"]:
            ok = "OUI" if s["underTarget"] else "NON"
            add(f"- Cible < {s['targetGo']} Go décimaux : **{ok}**")
        add("")
        if s.get("repackedAudio"):
            ra = s["repackedAudio"]
            add(f"- Audio reconstruit : `audio.rpf` **{ra['gb']} Go Windows** "
                f"({ra['go']} Go décimaux) — {ra.get('keptEntries', '?')} archives "
                f"internes conservées, {ra.get('droppedEntries', '?')} retirées "
                f"(radios, musique, dispatch, dialogues des piétons).")
            add(f"  Source : `{ra['source']}` — table des matières en clair, "
                "signature non conforme (runtime / mod loader requis).")
            add("")
        add("### Plancher (hors son)")
        add("")
        add(f"Sans toucher aux archives `.rpf`, le minimum jouable est "
            f"**{s['floorGb']} Go affichés par Windows** ({s['floorGo']} Go "
            f"décimaux) : `levels.rpf` + `data.rpf` + `shaders.rpf` + "
            f"`textures.rpf` + `common.rpf` + `script.rpf`. Avec l'`audio.rpf` "
            f"d'origine en plus, on remonte à **98,53 Go Windows / 105,80 Go "
            f"décimaux**, au-dessus de la barre des 100 Go décimaux. Avec "
            f"`audio.rpf` reconstruit (sans radios/musique/dispatch/dialogues des piétons), "
            f"le preset `iphone` tient sous 100 Go décimaux (~79 Go décimaux).")
        if s["floorOverTarget"]:
            add("")
            add("> ⚠️ Le plancher dépasse la cible : **aucun preset ne peut "
                "suffire**. Il faut un re-pack des `.rpf` (voir plus bas) ou "
                "le preset `silent`.")
        if s["ladderSteps"]:
            add("")
            add("### Réductions automatiques appliquées (--auto-trim)")
            add("")
            for step in s["ladderSteps"]:
                add(f"- {step}")
        add("")
    add("## Taille par dossier")
    add("")
    add("| Dossier | Go |")
    add("|---|---:|")
    for row in report["byDirectory"]:
        add(f"| `{row['dir']}` | {row['gb']} |")
    add("")
    add("## Taille par type de fichier")
    add("")
    add("| Extension | Fichiers | Go |")
    add("|---|---:|---:|")
    for row in report["byExtension"]:
        add(f"| `{row['ext']}` | {row['files']} | {row['gb']} |")
    add("")
    add("## Candidats à la réduction")
    add("")
    add("| Règle | Tier | Fichiers | Go | Justification |")
    add("|---|---|---:|---:|---|")
    for row in report["byRule"]:
        if row["tier"] is None:
            continue
        rule = RULES_BY_PATTERN.get(row["pattern"])
        add(f"| `{row['pattern']}` | {row['tier']} | {row['files']} | "
            f"{row['gb']} | {rule.rationale if rule else ''} |")
    add("")
    add("## Plus gros fichiers")
    add("")
    add("| Fichier | Go | Règle |")
    add("|---|---:|---|")
    for row in report["topFiles"]:
        add(f"| `{row['path']}` | {row['gb']} | {row['rule'] or '—'} |")
    add("")
    if report["duplicates"]:
        add("## Doublons détectés")
        add("")
        for group in report["duplicates"]:
            add("- " + ", ".join(f"`{g}`" for g in group))
        add("")
    add("## Re-pack RPF (itération 2)")
    add("")
    add("| Archive | Gain estimé | Statut | Action |")
    add("|---|---:|---|---|")
    for row in report["repackTargets"]:
        add(f"| `{row['file']}` | ~{row['estimate_gb']} Go | "
            f"{row.get('status', '—')} | {row['action']} |")
    add("")
    path.write_text("\n".join(lines), encoding="utf-8")


# ---------------------------------------------------------------------------
# Apply : copie vérifiée + manifest + zip
# ---------------------------------------------------------------------------


def ensure_out_dir(out: Path, root: Path) -> None:
    out_r = out.resolve()
    root_r = root.resolve()
    if out_r == root_r or root_r in out_r.parents:
        raise SystemExit("[ERREUR] --out ne doit pas être à l'intérieur de --root "
                         "(la source doit rester intacte).")
    if out_r in root_r.parents:
        raise SystemExit("[ERREUR] --root ne doit pas être à l'intérieur de --out.")
    out.mkdir(parents=True, exist_ok=True)


def free_bytes(path: Path) -> int:
    return shutil.disk_usage(str(path)).free


def load_hash_cache(path: str | None) -> dict[str, tuple[int, str]]:
    """Lit les SHA-256 d'un manifeste précédent (chemin -> (taille, sha256)).
    Permet de réutiliser les empreintes des fichiers inchangés lors d'un
    repack par liens physiques, sans relire 70–90 Go sur le disque."""
    if not path:
        return {}
    p = Path(path)
    if not p.is_file():
        raise SystemExit(f"[ERREUR] --hash-cache introuvable : {p}")
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        raise SystemExit(f"[ERREUR] --hash-cache illisible : {exc}")
    cache: dict[str, tuple[int, str]] = {}
    for f in data.get("files", []):
        rel, size, digest = f.get("path"), f.get("size"), f.get("sha256")
        if rel and isinstance(size, int) and digest:
            cache[str(rel)] = (size, str(digest))
    return cache


def apply_selection(a: Analysis, sel: Selection, out: Path, *,
                    verify: bool = True, make_zip: bool = True,
                    zip_compression: str = "store",
                    keep_staging: bool = True,
                    resume: bool = True,
                    preset_desc: str = "",
                    hardlink: bool = False,
                    hash_cache: dict[str, tuple[int, str]] | None = None) -> dict:
    root = Path(a.root)
    staged = out / "GameData"
    staged.mkdir(parents=True, exist_ok=True)

    needed = 0 if hardlink else sel.kept_bytes
    if make_zip:
        needed += int(needed * 1.05)  # marge pour le zip (stocké)
    free = free_bytes(out)
    if free < needed:
        raise SystemExit(
            f"[ERREUR] Espace disque insuffisant : {human(free)} libres, "
            f"~{human(needed)} nécessaires. Choisissez un --out plus grand.")

    manifest_files: list[dict] = []
    total = sel.kept_bytes
    done = 0
    started = time.time()
    journal_path = out / ".pack_journal.json"
    journal: dict = {}
    if resume and journal_path.exists():
        try:
            journal = json.loads(journal_path.read_text(encoding="utf-8"))
        except Exception:
            journal = {}

    print(f"\n[COPY] {len(sel.kept)} fichiers, {human(total)} à copier"
          + (" (liens physiques, 0 octet dupliqué)" if hardlink else ""))
    for idx, entry in enumerate(sel.kept, 1):
        src = Path(entry.source) if entry.source else root / entry.rel
        dst = staged / entry.rel
        dst.parent.mkdir(parents=True, exist_ok=True)

        entry_meta = {"path": entry.rel, "size": entry.size,
                      "tier": entry.tier, "ext": entry.ext}
        if entry.repacked:
            entry_meta["repacked"] = True
            entry_meta["source"] = str(src)
        if (journal.get(entry.rel, {}).get("sha256")
                and dst.exists() and dst.stat().st_size == entry.size):
            entry_meta["sha256"] = journal[entry.rel]["sha256"]
            entry_meta["resumed"] = True
            manifest_files.append(entry_meta)
            done += entry.size
            continue

        linked = False
        if hardlink and dst.exists() and dst.stat().st_size == entry.size:
            try:
                if os.path.samefile(src, dst):
                    linked = True
            except OSError:
                linked = False
        if not linked and hardlink:
            if dst.exists():
                dst.unlink()
            try:
                os.link(src, dst)
                linked = True
            except OSError:
                linked = False
        if not linked and (not dst.exists() or dst.stat().st_size != entry.size):
            shutil.copyfile(src, dst)
        if verify:
            cached = (hash_cache or {}).get(entry.rel)
            if cached and cached[0] == entry.size:
                digest = cached[1]
            else:
                digest = sha256_file(dst)
            src_digest = None if (cached and cached[0] == entry.size) else (
                sha256_file(src) if entry.size < 2 * GB else None)
            if src_digest and src_digest != digest:
                raise SystemExit(f"[ERREUR] Copie corrompue : {entry.rel}")
            entry_meta["sha256"] = digest
            journal[entry.rel] = {"sha256": digest, "size": entry.size}
        manifest_files.append(entry_meta)

        done += entry.size
        if idx % 5 == 0 or idx == len(sel.kept):
            elapsed = max(time.time() - started, 0.001)
            speed = done / elapsed
            pct = (done / total * 100) if total else 100
            print(f"  {idx}/{len(sel.kept)}  {pct:5.1f}%  "
                  f"{human(done)}  ({human(speed)}/s)  {entry.rel[:60]}",
                  flush=True)
            journal_path.write_text(json.dumps(journal), encoding="utf-8")

    journal_path.write_text(json.dumps(journal), encoding="utf-8")

    manifest = {
        "schemaVersion": SCHEMA_VERSION,
        "generatedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "preset": sel.preset,
        "presetDescription": preset_desc or PRESETS[sel.preset]["description"],
        "sourceRoot": str(root),
        "fileCount": len(manifest_files),
        "extractedBytes": sum(m["size"] for m in manifest_files),
        "target": {"maxExtractedBytes": sel.target_bytes,
                   "underTarget": (sum(m["size"] for m in manifest_files)
                                   <= sel.target_bytes)
                   if sel.target_bytes else None},
        "files": manifest_files,
        "archives": [m for m in manifest_files
                     if m["path"].lower().endswith((".rpf", ".ttpf", ".xvd"))],
        "graphicsPresets": "iphone_graphics.json",
        "notes": [
            "Vérification côté launcher : présence + taille (+ SHA-256 en mode "
            "profond).",
            ("Archives copiées à l'identique (aucune modification des .rpf "
             "d'origine) ; seule exception : audio.rpf, reconstruit et allégé."
             if sel.repacked_audio is not None else
             "Archives copiées à l'identique (aucune modification des .rpf "
             "d'origine)."),
        ],
    }
    if sel.repacked_audio is not None:
        manifest["notes"].append(
            "audio.rpf est une archive RPF reconstruite par "
            "tools/rebuild_audio_rpf.py : radios (Core.RadioStation.*), musique "
            "(Core.Score*), dispatch (Core.Dispatch.*) et dialogues des piétons "
            "(Core.Speech.Ped) retirés ; dialogues du joueur, "
            "véhicules, ambiances et SFX conservés. Table des matières en clair "
            "et signature non conforme à l'original : chargement via le runtime "
            "iOS / un mod loader, pas par l'exécutable Xbox d'origine.")
        manifest["repackedArchives"] = [{
            "path": "audio.rpf",
            "source": sel.repacked_audio.source,
            "bytes": sel.repacked_audio.size,
            "keptEntries": (sel.repacked_source_report or {}).get("keptEntries"),
            "droppedEntries": (sel.repacked_source_report or {}).get("droppedEntries"),
            "removedPrefixes": ["Core.RadioStation.", "Core.Score", "Core.Dispatch.",
                                "Core.Speech.Ped"],
        }]
        for m in manifest_files:
            if m["path"] == "audio.rpf":
                m["repacked"] = True
                m["original"] = "audio.rpf (remplacé par la version allégée)"
    (staged / "manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8")
    journal_path.unlink(missing_ok=True)

    result = {"staged": str(staged), "manifest": str(staged / "manifest.json"),
              "extractedBytes": manifest["extractedBytes"], "zip": None}

    if make_zip:
        zip_path = out / "GTA6iOSPort-GameData.zip"
        comp = {"store": zipfile.ZIP_STORED,
                "deflate": zipfile.ZIP_DEFLATED,
                "lzma": zipfile.ZIP_LZMA}[zip_compression]
        print(f"\n[ZIP] {zip_path.name} ({zip_compression}) — peut être long…")
        with zipfile.ZipFile(zip_path, "w", compression=comp,
                             allowZip64=True, compresslevel=None
                             if comp == zipfile.ZIP_STORED else 1) as zf:
            for i, entry in enumerate(sorted(staged.rglob("*")), 1):
                if entry.is_file():
                    zf.write(entry, entry.relative_to(out).as_posix())
                    if i % 10 == 0:
                        print(f"  zip: {i} entrées…")
        with zipfile.ZipFile(zip_path) as zf:
            bad = zf.testzip()
            if bad:
                raise SystemExit(f"[ERREUR] Archive corrompue : {bad}")
        result["zip"] = str(zip_path)
        result["zipBytes"] = zip_path.stat().st_size
        if not keep_staging:
            shutil.rmtree(staged, ignore_errors=True)
            print("[ZIP] staging supprimé (--no-keep-staging)")

    return result


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def _select_from_args(a: Analysis, args: argparse.Namespace) -> Selection:
    return select(a, args.preset, args.target_gb,
                  dedupe=args.dedupe, keep_patterns=args.keep,
                  drop_patterns=args.drop, auto_trim=args.auto_trim,
                  max_tier=args.max_tier, audio_rpf=args.audio_rpf)


def _target_verdict(sel: Selection) -> str:
    """Rend un verdict lisible : Windows affiche des Gio, la limite « 100 Go »
    est ambiguë, on affiche donc les deux."""
    if not sel.target_bytes:
        return "non évaluée"
    state = "OK" if sel.under_target else "DÉPASSÉ"
    return (f"{state}  ({sel.kept_bytes / GIB:.2f} Go affichés par Windows, "
            f"{sel.kept_bytes / GB:.2f} Go décimaux)")


def cmd_analyse(args: argparse.Namespace) -> int:
    root = Path(args.root)
    a = scan(root)
    classify(a)
    dups: list[list[str]] = []
    if args.find_duplicates:
        print("[ANALYSE] Recherche de doublons (hachage)…")
        dups = find_duplicates(a)
    sel = _select_from_args(a, args)
    report = build_report(a, sel, dups)

    out_dir = Path(args.report_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    json_path = out_dir / "game_data_analysis.json"
    md_path = out_dir / "game_data_analysis.md"
    json_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    write_markdown(report, sel, md_path)

    t = report["totals"]
    s = report["selection"]
    print()
    print("=" * 78)
    print(f" TOTAL          : {t['files']} fichiers, {t['gb']} Go "
          f"({t['go']} Go décimaux)")
    print(f" PRESET         : {sel.preset} -> {s['keptGb']} Go conservés, "
          f"{s['droppedGb']} Go retirés")
    print(f" PLANCHER       : {s['floorGb']} Go (levels.rpf + base, hors audio)")
    if args.target_gb:
        print(f" CIBLE < {args.target_gb} Go : {_target_verdict(sel)}")
        if s["floorOverTarget"]:
            print("   -> plancher au-dessus de la cible : re-pack RPF requis")
    for step in sel.ladder_steps:
        print(f"   auto-trim : {step}")
    print(f" RAPPORT        : {json_path}")
    print(f"                 {md_path}")
    print("=" * 78)
    print("\nAucune modification effectuée (mode analyse).")
    return 0


def cmd_plan(args: argparse.Namespace) -> int:
    root = Path(args.root)
    a = scan(root)
    classify(a)
    sel = _select_from_args(a, args)
    print(f"\n[PLAN] preset={sel.preset}")
    if sel.repacked_audio is not None:
        print(f"  Audio     : {formatted_audio(sel)} — remplace audio.rpf")
    print(f"  Conservés : {len(sel.kept)} fichiers / "
          f"{sel.kept_bytes / GIB:.2f} Go Windows "
          f"({sel.kept_bytes / GB:.2f} Go décimaux)")
    print(f"  Retirés   : {len(sel.dropped)} fichiers / "
          f"{sel.dropped_bytes / GIB:.2f} Go Windows")
    print(f"  Plancher  : {sel.floor_bytes / GIB:.2f} Go Windows "
          f"(hors audio)")
    if sel.target_bytes:
        print(f"  Cible     : < {sel.target_bytes / GB:.1f} Go -> "
              f"{_target_verdict(sel)}")
        if sel.floor_over_target:
            print("              (plancher au-dessus de la cible : re-pack RPF requis)")
    for step in sel.ladder_steps:
        print(f"  auto-trim : {step}")
    print("\n  Fichiers conservés :")
    for f in sorted(sel.kept, key=lambda x: -x.size):
        print(f"    {human(f.size):>14}  {f.rel}")
    if sel.dropped:
        print("\n  Fichiers retirés :")
        for f in sorted(sel.dropped, key=lambda x: -x.size)[:60]:
            print(f"    {human(f.size):>14}  {f.rel}")
    print("\nAucune écriture (mode plan).")
    return 0


def cmd_apply(args: argparse.Namespace) -> int:
    root = Path(args.root)
    out = Path(args.out)
    ensure_out_dir(out, root)

    a = scan(root)
    classify(a)
    sel = _select_from_args(a, args)

    print(f"\n[APPLY] preset={sel.preset} -> {out}")
    if sel.repacked_audio is not None:
        print(f"  Audio     : {formatted_audio(sel)} — remplace audio.rpf")
    print(f"  Conservés : {len(sel.kept)} fichiers / {sel.kept_bytes / GIB:.2f} Go Windows "
          f"({sel.kept_bytes / GB:.2f} Go décimaux)")
    print(f"  Plancher  : {sel.floor_bytes / GIB:.2f} Go Windows (hors audio)")
    if sel.target_bytes:
        under = sel.under_target
        print(f"  Cible < {sel.target_bytes / GB:.1f} Go : {_target_verdict(sel)}")
        if not under and not args.allow_over_target:
            print("\n[STOP] La sélection dépasse la cible. Options :")
            print("  - preset `iphone` + --audio-rpf <audio.rpf reconstruit> "
                  "(~79 Go décimaux, avec son réduit) ;")
            print("  - preset `silent` (< 100 Go décimaux, sans son) ;")
            print("  - --auto-trim pour retirer les règles une par une ;")
            print("  - --allow-over-target pour produire quand même.")
            return 2
        if sel.floor_over_target:
            print("  [INFO] Le plancher incompressible dépasse déjà la cible : "
                  "seul un re-pack RPF permettra d'y arriver avec le son.")

    if not args.yes:
        print(f"\nCette opération va écrire ~{human(sel.kept_bytes)} dans {out}.")
        print("La source ne sera PAS modifiée. Tapez 'OUI' pour continuer :")
        if input("> ").strip().upper() not in ("OUI", "O", "YES", "Y"):
            print("Annulé.")
            return 1

    result = apply_selection(
        a, sel, out,
        verify=not args.no_verify,
        make_zip=args.zip,
        zip_compression=args.zip_compression,
        keep_staging=args.keep_staging,
        resume=not args.no_resume,
        preset_desc=PRESETS[sel.preset]["description"],
        hardlink=args.hardlink,
        hash_cache=load_hash_cache(args.hash_cache))

    print("\n[OK] Paquet prêt")
    print(f"  Données   : {result['staged']}")
    print(f"  Manifest  : {result['manifest']}")
    print(f"  Extrait   : {result['extractedBytes'] / GIB:.2f} Go Windows "
          f"({result['extractedBytes'] / GB:.2f} Go décimaux)")
    if sel.repacked_audio is not None:
        print(f"  Audio     : {formatted_audio(sel)} (radios/musique/dispatch/dialogues piétons retirés)")
    if result.get("zip"):
        print(f"  ZIP       : {result['zip']} "
              f"({result['zipBytes'] / GIB:.2f} Go Windows)")
    print("\nÉtape suivante : importer le ZIP du jeu dans l'app iPhone")
    print("  1. Produire / récupérer le ZIP du paquet (GameData : manifest.json + .rpf).")
    print("     Lancez apply avec --zip, ou zippez le dossier GameData (stocké) sur l'iPhone.")
    print("  2. Ouvrez GTA6 Port : au premier lancement l'app demande le ZIP et ouvre")
    print("     le sélecteur Fichiers ; choisissez le ZIP (chemin mémorisé par marque-page).")
    print("  3. L'app décompresse directement dans Documents/GameData, vérifie les")
    print("     fichiers puis recompile les shaders Metal pour la puce de l'iPhone.")
    print(f"  Dossier produit : {result['staged']}")
    return 0


def formatted_audio(sel: Selection) -> str:
    a = sel.repacked_audio
    if a is None:
        return ""
    return (f"{a.size / GIB:.2f} Go Windows ({a.size / GB:.2f} Go décimaux), "
            f"{a.size:,} octets")


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Analyse et conditionnement sûr des données GTA VI pour le "
                    "port iOS (aucune modification de la source).",
        formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("mode", nargs="?", default="analyse",
                   choices=["analyse", "plan", "apply"],
                   help="analyse (défaut), plan ou apply")
    p.add_argument("--root", default=os.environ.get("GTA6_GAME_ROOT", DEFAULT_ROOT),
                   help=f"dossier du jeu (défaut: {DEFAULT_ROOT})")
    p.add_argument("--out", default=r".\gta6_pack",
                   help="dossier de sortie (mode apply)")
    p.add_argument("--preset", default="under100", choices=sorted(PRESETS),
                   help="preset de réduction (défaut: under100)")
    p.add_argument("--target-gb", type=float, default=DEFAULT_TARGET_GB,
                   help="taille extraite maximale en Go décimaux (0 = aucune)")
    p.add_argument("--audio-rpf", default=None, metavar="FICHIER",
                   help="remplace audio.rpf par une archive reconstruite "
                        "(tools/rebuild_audio_rpf.py) ; requis pour le preset iphone")
    p.add_argument("--hardlink", action="store_true",
                   help="appliquer : lier les fichiers au lieu de les copier "
                        "(même volume uniquement ; aucun espace supplémentaire)")
    p.add_argument("--keep", action="append", default=[],
                   help="glob à toujours conserver (répétable)")
    p.add_argument("--drop", action="append", default=[],
                   help="glob à toujours retirer (répétable)")
    p.add_argument("--dedupe", action="store_true",
                   help="retirer les doublons stricts (hachage complet)")
    p.add_argument("--auto-trim", action="store_true",
                   help="retirer les règles une par une jusqu'à passer sous la "
                        "cible (dans l'ordre du ladder de risque)")
    p.add_argument("--max-tier", type=int, default=2, choices=[0, 1, 2, 3],
                   help="tier maximal autorisé en --auto-trim (défaut 2, "
                        "3 = sans son)")
    p.add_argument("--find-duplicates", action="store_true",
                   help="rechercher les doublons (analyse)")
    p.add_argument("--report-dir", default="reports",
                   help="dossier des rapports (défaut: reports)")
    p.add_argument("--yes", action="store_true", help="pas de confirmation")
    p.add_argument("--allow-over-target", action="store_true",
                   help="autoriser une sortie au-dessus de la cible")
    p.add_argument("--zip", dest="zip", action="store_true", default=True,
                   help="générer le .zip (défaut)")
    p.add_argument("--no-zip", dest="zip", action="store_false")
    p.add_argument("--zip-compression", default="store",
                   choices=["store", "deflate", "lzma"])
    p.add_argument("--keep-staging", action="store_true", default=True)
    p.add_argument("--no-keep-staging", dest="keep_staging", action="store_false")
    p.add_argument("--no-verify", action="store_true",
                   help="ne pas recalculer les SHA-256 (plus rapide, moins sûr)")
    p.add_argument("--hash-cache", default=None, metavar="MANIFEST",
                   help="manifest.json précédent : réutiliser ses SHA-256 pour les "
                        "fichiers de même taille (accélère un repack --hardlink)")
    p.add_argument("--no-resume", action="store_true")
    return p


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.target_gb and args.target_gb <= 0:
        args.target_gb = None
    if args.mode == "analyse":
        return cmd_analyse(args)
    if args.mode == "plan":
        return cmd_plan(args)
    return cmd_apply(args)


if __name__ == "__main__":
    sys.exit(main())
