# Architecture & chemin technique

## 1. Où on en est (V2 — itération 2)

```
iPhone (paysage verrouillé, même avec le verrou de rotation activé)
┌──────────────────────────────────────────────────────────────────────┐
│ GTA6Port.app (SwiftUI)                                                │
│                                                                      │
│  AppDelegate ──► .landscape forcé + requestGeometryUpdate             │
│                                                                      │
│  Launcher paysage 2 panneaux (tactile + GameController)               │
│    ├─ JOUER ──► vérifie Documents/GameData/manifest.json              │
│    │              ├─ OK        ──► GameView                           │
│    │              └─ manquant  ──► écran « Fichiers du jeu requis »   │
│    ├─ FICHIERS DU JEU ── état, vérification, SHA-256, import locale   │
│    │                     (Finder / Apple Devices / Fichiers/AirDrop)  │
│    ├─ RÉGLAGES ── barre latérale : Graphismes / Tactile / Manette /  │
│    │              HUD & retours ; presets iphone_graphics.json (auto) │
│    └─ À PROPOS ── puce, GPU Metal, thermie, mémoire, sonde manettes   │
│                                                                      │
│  GameView                                                             │
│    ├─ TunedMTKView ──► SceneRenderer (Metal)                          │
│    │     ▲ réglage : preset + puce + thermie + économie d'énergie     │
│    ├─ TouchControlsView (sticks, croix, gâchettes)                    │
│    ├─ GameInput ◄── GameController (GCExtendedGamepad)                │
│    └─ HUD / Pause / réglages à chaud                                  │
└──────────────────────────────────────────────────────────────────────┘
```

### Paysage forcé & ergonomie iPhone

- `ios/project.yml` : `UISupportedInterfaceOrientations` = `LandscapeLeft` + `LandscapeRight` uniquement, `UIRequiresFullScreen: true`, `CADisableMinimumFrameDurationOnPhone: true` (débloque 120 Hz ProMotion), `UIRequiredDeviceCapabilities: [arm64, metal]`.
- `AppDelegate` (`@UIApplicationDelegateAdaptor`) répond `.landscape` à `application(_:supportedInterfaceOrientationsFor:)` : iOS l'honore même si le verrou de rotation de l'iPhone est activé.
- `LandscapeEnforcer` complète par `UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)` + `requestGeometryUpdate` au lancement et à chaque apparition de la vue racine.
- Tous les écrans (Launcher, Réglages, Fichiers, À propos, Pause) sont construits en **deux panneaux paysage** sans aucun `ScrollView` : ils tiennent dans la hauteur utile d'un iPhone tenu horizontalement (≈ 300 pt sous la barre de titre). Inspirés du panneau « gear » de `uxsmr/gta5-ios-port` (barre latérale de catégories + panneau détaillé).
- **Plus aucun transfert PC** : le serveur HTTP Wi-Fi (`NWListener`), sa page d'upload et `tools/send_to_device.py` ont été retirés. L'import se fait par USB (Finder / Apple Devices), AirDrop ou l'app Fichiers dans `Documents/GameData` (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`).

### Chaîne d'entrées

`GameController.framework` → `ControllerManager` (détection famille via `productCategory` + `vendorName`) → `GameInput` (sticks + boutons, fusion tactile/manette) → `SceneRenderer` et `TouchControlsView` (surlignage) + `MenuCommand` pour la navigation.

Les glyphes sont portés par `PadFamily.glyphs` : un seul point de vérité, utilisé par le launcher, les hints en jeu, l'overlay tactile et la légende manette (PlayStation ✕○□△, Xbox/Green A/B/X/Y, Nintendo, MFi).

### Puce iPhone, GPU Metal et thermie (`DeviceCapabilities`)

- **Puce** : identifiant matériel (`uname` → `iPhone16,2`…) → table A11 → A18/A18 Pro + repli par génération, RAM, écran 60/120 Hz (ProMotion), `tier` 0 (A11–A13) / 1 (A14–A15) / 2 (A15 Pro–A16) / 3 (A17 Pro–A18).
- **GPU Metal** : famille Apple6 → Apple9 (`supportsFamily`), support Metal 3, `hasUnifiedMemory`, `recommendedMaxWorkingSetSize`, `maxBufferLength`.
- **Thermie** : `ProcessInfo.thermalStateDidChangeNotification` → `ThermalLevel` (Nominal / Chaud / Très chaud / Critique) ; `NSProcessInfoPowerStateDidChange` (économie d'énergie) ; `UIApplication.didReceiveMemoryWarningNotification`.
- **Mémoire libre du processus** : `task_info(TASK_VM_INFO)` (`limit - phys_footprint`).

### Réglage Metal par puce (`SettingsStore` + `SceneRenderer`)

- `iphone_graphics.json` v2 : 5 presets (`ultra_low`, `low`, `balanced`, `pro`, `max`) avec `tier`, `proMotionFPS`, `memoryBudgetMB` ; défaut **`auto`** = preset dont le `tier` correspond à la puce détectée (A17 Pro–A18 → Maximum, A15 Pro–A16 → Qualité, A14–A15 → Équilibré, A12–A13 → Performance ; Secours reste sélectionnable à la main).
- `SceneRenderer.currentTuning()` calcule à chaud :
  - **cadence** : `targetFPS` du preset, portée à `proMotionFPS` (120) sur écran 120 Hz **si** thermie nominale et pas d'économie d'énergie ; plafonnée à 30 FPS en économie d'énergie ou thermie sérieuse/critique ;
  - **résolution** : `resolutionScale` du preset × facteur thermique (×0,8 très chaud, ×0,62 critique) ×0,75 si alerte mémoire, bornée [0,25 ; 1] ; appliquée par `TunedMTKView` (`autoResizeDrawable = false`, `drawableSize` recalculé dans `layoutSubviews`) ;
  - **MSAA** : 1×/2×/4× selon le preset, désactivé si thermie sérieuse/alerte mémoire, validé par `supportsTextureSampleCount`, pipeline recréé (`rasterSampleCount`).
- Le renderer s'abonne à `settings.$selectedPresetID` (Combine) et aux notifications système pour réaccorder le rendu sans relancer le jeu. Le HUD affiche FPS, cible, rendu %, MSAA, thermie, mémoire libre, puce/preset.

### Chaîne de données

```
D:\Games\Grand Theft Auto VI\game   (source, jamais modifiée)
        │
        ├─ tools/rebuild_audio_rpf.py (vicerpf, RPF9)
        │     audio.rpf ──► audio.rpf reconstruit (~15 Go) + audio.rpf.report.json
        │        radios + musique + dispatch retirés ; dialogues, véhicules,
        │        ambiances et SFX conservés ; TOC en clair, signature non conforme
        │
        │  tools/pack_game_data.py
        ├─ analyse : tailles par dossier/extension, règles candidates, doublons
        ├─ plan    : ce qui est gardé/retiré, taille projetée (preset iphone = ~87 Go Windows / ~93 Go décimaux)
        └─ apply   : staging/GameData + manifest.json (+ zip optionnel)
                     copie vérifiée SHA-256 ou --hardlink (même volume)
                                        │
                                        ▼
                        D:\gta6-ios\pack\GameData   ── copie locale USB/AirDrop/Fichiers ──►
                        Documents/GameData sur l'iPhone
                                        │
                          GameDataStore : présence + taille (+ SHA-256 complet)
```

`manifest.json` (schéma v1) : `files[{path,size,sha256,tier,repacked?,source?}]`, `preset`, `presetDescription`, `extractedBytes`, `target{maxExtractedBytes,underTarget}`, `repackedArchives[{path,source,bytes,keptEntries,droppedEntries,removedPrefixes}]`, `notes`, `generatedAt`.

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

Le re-pack `audio.rpf` est lui aussi encadré : `vicerpf repack --only` produit une archive RPF9 avec table des matières en clair et signature non conforme ; elle n'est **pas** chargeable par le binaire Xbox d'origine sans mod loader / runtime adapté. C'est le cas de notre runtime iOS (qui ne vérifie pas cette signature).

---

## 3. Plan d'itérations

### Itération 1 — Plateforme (livrée, commit `953f19f`)
Launcher, manettes + glyphes, tactile, vérification des fichiers, bootstrap Metal, outillage de réduction des données, CI `.ipa`.

### Itération 2 — iPhone/Metal + paysage + audio réduit < 100 Go (cette version)
- **Paysage forcé** au lancement (même verrou de rotation activé), tous les écrans sans défilement, menus inspirés de `uxsmr/gta5-ios-port`.
- **Suppression complète du transfert PC** (serveur Wi-Fi, script d'envoi, UI d'upload) au profit de l'import locale Finder / Apple Devices / Fichiers.
- **Réglages pensés pour les puces Apple et Metal** : détection puce/GPU/ProMotion/thermie/mémoire, preset Auto par puce, résolution adaptative, MSAA, 120 FPS ProMotion, baisse automatique en cas de chauffe.
- **Re-pack `audio.rpf`** (`tools/rebuild_audio_rpf.py`, via `vicerpf` open source) : radios, musique et dispatch retirées (21 archives internes sur 103 conservées), `audio.rpf` = 16 066 034 176 octets (14,96 Go Windows / 16,07 Go décimaux). Preset **`iphone`** du packer : 86,91 Go Windows / **93,32 Go décimaux une fois décompressé** (< 100 Go), `--audio-rpf`, `--hardlink`.

### Itération 3 — Premiers assets réels dans Metal
- Convertisseur des premiers formats RAGE rencontrés (mesh + textures) vers un format intermédiaire (glTF/GLB ou binaire maison + KTX2/PNG).
- `SceneRenderer` charge un quartier (géométrie + textures + matériaux) à la place de la ville procédurale, avec caméra libre.
- Streaming depuis le dossier `GameData` : on ne décompresse que ce qui est devant la caméra.

### Itération 4 — Monde & gameplay
- Streaming de cellules, collisions, véhicules (physique simple), PNJ/trafic avec densité pilotée par le preset.
- HUD, missions, sauvegardes locales.

### Itération 5 — Réduction plus profonde (optionnelle)
- `levels.rpf` (~71 Go) : LOD/textures adaptées au téléphone, cinématiques `movies.rpf` partielles — pour gagner encore de l'espace.
- `under100` avec scénario/animations (actuellement 98,53 Go Windows / 105,80 Go décimaux).

### En parallèle (option rapide « jouer pour de vrai »)
- **Mode Streaming PC** : un hôte PC exécute le jeu sur ton GPU et streame la vidéo (H.264/HEVC, VideoToolbox) vers l'app, qui renvoie stick/boutons. L'app dispose déjà des contrôles ; brique autonome testable dès qu'un PC est disponible, sans attendre le runtime natif.

---

## 4. Décisions techniques

- **XcodeGen** : le `.xcodeproj` est généré en CI à partir de `ios/project.yml` → pas de fichier de projet binaire dans le dépôt, zéro conflit.
- **Zéro dépendance externe côté app** : uniquement SwiftUI, Metal, MetalKit, GameController, Combine, CryptoKit (le serveur Wi-Fi `Network` a été retiré).
- **Cible iOS 16.0**, iPhone uniquement (`TARGETED_DEVICE_FAMILY=1`), `arm64`, `UIRequiredDeviceCapabilities: [arm64, metal]`.
- **Signature** : `CODE_SIGNING_ALLOWED=NO` → `.ipa` non signé, à re-signer côté utilisateur (Sideloadly/AltStore/TrollStore).
- **Source de données immuable** : le packer refuse un `--out` dans le dossier source, vérifie l'espace disque, copie (ou lie) puis recalcule les SHA-256, n'ouvre jamais une archive du jeu en écriture. Le re-pack audio travaille exclusivement dans `--work` et écrit dans `--out`.
- **Honnêteté sur les limites** : `audio.rpf` reconstruit = TOC en clair + signature non conforme ; les données restent au format Xbox/RAGE, le runtime iOS actuel est un bootstrap Metal.
