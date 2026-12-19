# Architecture & chemin technique

## 1. Où on en est (V1)

```
iPhone
┌──────────────────────────────────────────────────────────────┐
│ GTA6Port.app (SwiftUI)                                        │
│                                                              │
│  Launcher (tactile + GameController)                         │
│    ├─ JOUER ──► vérifie Documents/GameData/manifest.json     │
│    │              ├─ OK      ──► GameView                    │
│    │              └─ manquant ──► écran « Fichiers requis »  │
│    ├─ FICHIERS DU JEU ── serveur HTTP Wi-Fi (NWListener)     │
│    │                       upload PC ──► Documents/GameData  │
│    ├─ RÉGLAGES ── presets iphone_graphics.json               │
│    └─ À PROPOS ── diagnostic manettes / appareil             │
│                                                              │
│  GameView                                                     │
│    ├─ MTKView ──► SceneRenderer (Metal, pipeline unique)     │
│    ├─ TouchControlsView (sticks, croix, gâchettes)           │
│    ├─ GameInput ◄── GameController (GCExtendedGamepad)       │
│    └─ HUD / Pause / réglages à chaud                          │
└──────────────────────────────────────────────────────────────┘
```

### Chaîne d'entrées

`GameController.framework` → `ControllerManager` (détection famille via `productCategory` + `vendorName`) → `GameInput` (sticks + boutons, fusion tactile/manette) → `SceneRenderer` (60 Hz) et `TouchControlsView` (surlignage) + `MenuCommand` pour la navigation.

Les glyphes sont portés par `PadFamily.glyphs` : un seul point de vérité, utilisé par le launcher, les hints en jeu, l'overlay tactile et la légende manette.

### Chaîne de données

```
C:\Games\Grand Theft Auto VI\game   (source, jamais modifiée)
        │  tools/pack_game_data.py
        ├─ analyse : tailles par dossier/extension, règles candidates, doublons
        ├─ plan    : ce qui est gardé/retiré, taille projetée
        └─ apply   : copie vérifiée → staging/GameData + manifest.json + zip
                                        │
                         tools/send_to_device.py (HTTP PUT, reprise)
                                        ▼
                        Documents/GameData/  ◄── Finder/iTunes, page web Wi-Fi
                                        │
                          GameDataStore : présence + taille (+ SHA-256)
```

`manifest.json` (schéma v1) : `files[{path,size,sha256,tier}]`, `preset`, `extractedBytes`, `target{maxExtractedBytes,underTarget}`, `generatedAt`.

---

## 2. Pourquoi le runtime natif est une feuille de route, pas un flag

Les données fournies sont une build **Xbox Series X|S** (pipeline GDK) :

| Élément | Ce que c'est | Exécutable sur iOS ? |
|---|---|---|
| `game_scarlett_master.exe` | binaire ARM64 Windows/Xbox, appelle Win32 + DirectX 12 + GDK | non (OS, API, format PE) |
| `gameos.xvd` | OS virtuel Xbox | non |
| `*.dll` (Bink, FidelityFX, XCurl, XCrypto…) | bibliothèques Windows | non |
| `*.rpf` (150 Go) | archives du moteur RAGE (format propriétaire, non documenté) | lisibles seulement via un parseur RPF |
| `data/ttdb/*.ttpf` (56 Go) | base de textures du pipeline Xbox | spécifique Xbox |
| shaders | bytecode DXIL/console | à traduire en Metal |

Il n'y a donc pas de « bouton magique » : le jeu s'appuie sur un moteur (RAGE), des API graphiques (D3D12) et des formats d'archives propriétaires. Un portage iOS, c'est réécrire/réimplémenter le runtime au-dessus des mêmes données, morceau par morceau. C'est un projet long, mais chaque étape ci-dessous produit quelque chose de visible et testable sur ton iPhone.

---

## 3. Plan d'itérations

### Itération 1 — Plateforme (cette V1)
Launcher, manettes + glyphes, tactile, vérification/transfert des fichiers, bootstrap Metal, outillage de réduction des données, CI `.ipa`.

### Itération 2 — RPF + budget < 100 Go décimaux avec son
- **Analyseur RPF** (lecture seule, Python) : entête, table des entrées (noms hachés + tailles + offsets), extraction vérifiée. Livrable : `tools/rpf_tool.py info/list/extract` + tests sur `script.rpf` (4 Mo) et `common.rpf`.
- **Re-pack ciblé** : `audio.rpf` sans les langues non-EN, `movies.rpf` réduit, `levels.rpf` LOD/textures adaptées au téléphone. Objectif : passer sous **100 Go décimaux** avec le son, contrairement au plancher actuel de 105,8 Go.
- **Côté app** : afficher le détail des archives extraites et le budget.

### Itération 3 — Premiers assets réels dans Metal
- Convertisseur des premiers formats RAGE rencontrés (mesh + textures) vers un format intermédiaire (glTF/GLB ou binaire maison + KTX2/PNG).
- `SceneRenderer` charge un quartier (géométrie + textures + matériaux) à la place de la ville procédurale, avec caméra libre.
- Streaming depuis le dossier `GameData` : on ne décompresse que ce qui est devant la caméra.

### Itération 4 — Monde & gameplay
- Streaming de cellules, collisions, véhicules (physique simple), PNJ/trafic avec densité pilotée par le preset.
- HUD, missions, sauvegardes locales.

### En parallèle (option rapide « jouer pour de vrai »)
- **Mode Streaming PC** : un hôte PC exécute le jeu sur ton GPU et streame la vidéo (H.264/HEVC, VideoToolbox) vers l'app, qui renvoie stick/boutons. L'app dispose déjà des contrôles et du réseau (`Network.framework`) ; c'est une brique autonome qui peut être testée dès qu'un PC est disponible, sans attendre le runtime natif.

---

## 4. Décisions techniques

- **XcodeGen** : le `.xcodeproj` est généré en CI à partir de `ios/project.yml` → pas de fichier de projet binaire dans le dépôt, zéro conflit.
- **Zéro dépendance externe** : uniquement SwiftUI, Metal, MetalKit, GameController, Network, CryptoKit.
- **Cible iOS 16.0**, iPhone uniquement (`TARGETED_DEVICE_FAMILY=1`), `arm64`.
- **Signature** : `CODE_SIGNING_ALLOWED=NO` → `.ipa` non signé, à re-signer côté utilisateur (Sideloadly/AltStore/TrollStore).
- **Source de données immuable** : le packer refuse un `--out` dans le dossier source, vérifie l'espace disque, copie puis recalcule les SHA-256, n'ouvre jamais une archive en écriture.
