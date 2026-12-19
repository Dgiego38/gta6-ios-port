# Architecture & chemin technique

## 1. Où on en est (V1.2 — itération 3)

```
iPhone (paysage verrouillé, même avec le verrou de rotation activé)
┌──────────────────────────────────────────────────────────────────────┐
│ GTA6Port.app (SwiftUI)                                                │
│                                                                      │
│  AppDelegate ──► .landscape forcé + requestGeometryUpdate            │
│                                                                      │
│  RootView ──► .fileImporter(.zip) unique dans l'app                   │
│    │            (Résultat → AppModel.handlePickedZip → import)        │
│    │                                                                  │
│    ├─ Launcher paysage 2 panneaux (tactile + GameController)          │
│    │    ├─ JOUER / INSTALLER LE JEU ──► vérifie manifest.json         │
│    │    │      ├─ PRÊT             ──► GameView                       │
│    │    │      └─ non installé     ──► sélecteur Fichiers (ZIP)       │
│    │    ├─ ZIP & FICHIERS DU JEU ── source mémorisée, progression,   │
│    │    │      décompression, shaders iPhone, Vérifier, SHA-256,      │
│    │    │      Reprendre, Réimporter, Retirer                         │
│    │    ├─ RÉGLAGES ── barre latérale : Graphismes / Tactile /       │
│    │    │      Manette / HUD & retours ; iphone_graphics.json (auto) │
│    │    └─ À PROPOS ── puce, GPU Metal, thermie, mémoire, sonde       │
│    │                                                                  │
│  Premier lancement : autoPromptZipIfNeeded() ouvre Fichiers           │
│                                                                      │
│  GameDataStore                                                        │
│    ├─ ZipArchive (flux, stored/deflate, ZIP64, CRC32, reprise)        │
│    │     ZIP choisi ──► Documents/GameData (manifest.json en dernier) │
│    ├─ InstallProgress : scanning → extracting → validating → shaders  │
│    │     → done / failed / cancelled (annulation + reprise)           │
│    ├─ ShaderForge : makeLibrary(source:) + pipelines MSAA 1×/2×/4×    │
│    │     → MTLBinaryArchive shaders_ios.metallib + rapport JSON       │
│    └─ Marque-page security-scoped du ZIP (UserDefaults gta6.zipSource)│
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
- **`MenuScaffold` borne la hauteur du contenu** (`GeometryReader` : largeur − 36, hauteur − 56 pt d'en-tête) : un écran trop haut ne peut plus repousser l'en-tête hors de l'écran ni déborder en bas. Tous les écrans (Launcher, Réglages, ZIP & fichiers, À propos, Pause) sont en **deux panneaux paysage sans `ScrollView`**, avec largeurs responsives et `minimumScaleFactor` sur titres, pastilles, tuiles et boutons pour éviter toute troncature à la largeur utile (≈ 750 pt sur iPhone 16 Pro, zones sûres Dynamic Island 62 pt de chaque côté).
- **Import classique de portage** : au premier lancement, l'app demande le **ZIP du jeu** et ouvre le **sélecteur Fichiers** iOS (`fileImporter` `.zip`). Le chemin est mémorisé par **marque-page security-scoped** ; l'import est en flux, sans copie du ZIP, et reprend au prochain lancement. Aucun serveur Wi-Fi ni transfert PC.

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

### Import du ZIP et « recompilation des shaders pour iPhone »

- **`ZipArchive`** (`Sources/Core/ZipArchive.swift`) : lecteur ZIP en lecture seule et en flux (Foundation + Compression), méthodes *stored* et *deflate*, **ZIP64**, vérification **CRC32** + taille décompressée, filtrage `__MACOSX`/`.DS_Store`, refus des chemins dangereux (`..`, absolus), retrait d'un dossier englobant `GameData/`, contrôle d'espace libre avant écriture. Le **manifeste est extrait en dernier** pour que `GameData` ne soit « prêt » qu'à la fin.
- **`GameDataStore.startImport(from:)`** : mémorise le marque-page, puis décompresse dans `Documents/GameData` sur une tâche détachée. Les fichiers déjà présents avec la **bonne taille** sont sautés (reprise après annulation/relance). `InstallProgress` publie l'étape (`scanning`, `extracting`, `validating`, `shaders`, `done`, `failed`, `cancelled`), le fichier courant, les octets écrits/total et le message. `cancelImport()` annule proprement.
- **`ShaderForge`** (`Sources/Core/ShaderForge.swift`) : après extraction, compile **sur l'iPhone** la bibliothèque Metal du runtime (`makeLibrary(source:)`), précompile les pipelines `scene_vertex`/`scene_fragment` pour **MSAA 1×, 2× et 4×** en `bgra8Unorm` (blending alpha), sérialise un **cache binaire Metal** (`MTLBinaryArchive` → `shaders_ios.metallib`) et écrit `shaders_ios_report.json` (puce, famille GPU, date, durée, pipelines, taille du cache) dans `Application Support/GTA6Port/ShaderCache`. Le rapport n'est considéré « à jour » que si la **source, la puce et la famille GPU** correspondent.
- **Honnêteté** : cette étape précompile les équivalents Metal du runtime pour la puce de l'iPhone ; elle **ne convertit pas** les shaders Xbox (bytecode DXIL/SC) stockés dans `shaders.rpf`, qui ne sont pas exécutables sur Metal.

### Chaîne de données

```
D:\Games\Grand Theft Auto VI\game   (source, jamais modifiée)
        │
        ├─ tools/rebuild_audio_rpf.py (vicerpf, RPF9)
        │     audio.rpf d'origine ──► audio_lite.rpf + audio_lite.rpf.report.json
        │        radios, musique, dispatch et dialogues des piétons (Core.Speech.Ped)
        │        retirés ; 20 archives internes sur 103 conservées (dialogues du
        │        joueur, véhicules, ambiances, SFX) ; TOC en clair, signature non conforme
        │
        │  tools/pack_game_data.py
        ├─ analyse : tailles par dossier/extension, règles candidates, doublons
        ├─ plan    : ce qui est gardé/retiré, taille projetée (preset iphone = 73,72 Go Windows / 79,16 Go décimaux)
        └─ apply   : staging/GameData + manifest.json (+ zip optionnel)
                     copie vérifiée SHA-256 ou --hardlink (même volume), --hash-cache
                                        │
                                        ▼
                        D:\gta6-ios\pack\GameData   ── zippé (stocké) → app Fichiers de l'iPhone
                                        │
                                        ▼
                  ZIP choisi dans GTA6 Port ──► ZipArchive en flux
                                        │
                                        ▼
                        Documents/GameData      ──► GameDataStore : présence + taille
                                                    (+ SHA-256 complet à la demande)
                                        │
                                        ▼
                        ShaderForge : shaders Metal iPhone + cache binaire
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

### Itération 2 — iPhone/Metal + paysage + audio réduit < 100 Go (livrée, commits `db6968d` → `5adce7e`)
- **Paysage forcé** au lancement (même verrou de rotation activé), tous les écrans sans défilement, menus inspirés de `uxsmr/gta5-ios-port`.
- **Suppression complète du transfert PC** (serveur Wi-Fi, script d'envoi, UI d'upload).
- **Réglages pensés pour les puces Apple et Metal** : détection puce/GPU/ProMotion/thermie/mémoire, preset Auto par puce, résolution adaptative, MSAA, 120 FPS ProMotion, baisse automatique en cas de chauffe.
- **Re-pack `audio.rpf`** : radios, musique et dispatch retirées (21 archives internes sur 103 conservées, 16,07 Go décimaux). Preset **`iphone`** : 86,91 Go Windows / 93,32 Go décimaux.

### Itération 3 — Import classique par ZIP + shaders iPhone + UI compacte (cette version, V1.2)
- **Premier lancement** : l'app demande le **ZIP du jeu** et ouvre le **sélecteur Fichiers** ; le chemin est mémorisé (marque-page security-scoped) et l'import reprend après interruption.
- **`ZipArchive` en flux** (stored/deflate, ZIP64, CRC32, reprise) : décompression **directement dans `Documents/GameData`**, manifeste en dernier, contrôle d'espace libre.
- **« Recompiler les shaders pour iPhone »** : `ShaderForge` compile la bibliothèque Metal sur l'appareil, précompile les pipelines MSAA 1×/2×/4× et écrit un `MTLBinaryArchive` indexé par puce/GPU + rapport affiché dans l'app.
- **UI réparée** : `MenuScaffold` borne la hauteur utile, largeur responsive, `minimumScaleFactor`, libellés courts — plus de titre coupé, de tuile comprimée ni de bouton hors écran en paysage.
- **Audio encore réduit** : `tools/rebuild_audio_rpf.py` retire en plus les **dialogues des piétons** (`Core.Speech.Ped`, 13,19 GiB) → `audio_lite.rpf` = **1 906 539 008 octets (1,78 Go Windows / 1,91 Go décimaux)**, 20 archives internes conservées sur 103, `--audio` réutilise un RPF déjà extrait, `--keep-ped-speech` disponible. Preset **`iphone`** : **73,72 Go Windows / 79,16 Go décimaux une fois décompressé**.
- **Packer** : `--hash-cache` (réutilise les SHA-256 d'un manifeste précédent pour accélérer un repack `--hardlink`), journal `.pack_journal.json` supprimé une fois le manifeste écrit.

### Itération 4 — Premiers assets réels dans Metal
- Convertisseur des premiers formats RAGE rencontrés (mesh + textures) vers un format intermédiaire (glTF/GLB ou binaire maison + KTX2/PNG).
- `SceneRenderer` charge un quartier (géométrie + textures + matériaux) à la place de la ville procédurale, avec caméra libre.
- Streaming depuis le dossier `GameData` : on ne décompresse que ce qui est devant la caméra.

### Itération 5 — Monde & gameplay
- Streaming de cellules, collisions, véhicules (physique simple), PNJ/trafic avec densité pilotée par le preset.
- HUD, missions, sauvegardes locales.

### Itération 6 — Réduction plus profonde (optionnelle)
- `levels.rpf` (~71 Go) : LOD/textures adaptées au téléphone, cinématiques `movies.rpf` partielles — pour gagner encore de l'espace.
- `under100` avec scénario/animations (actuellement 98,53 Go Windows / 105,80 Go décimaux).

### En parallèle (option rapide « jouer pour de vrai »)
- **Mode Streaming PC** : un hôte PC exécute le jeu sur ton GPU et streame la vidéo (H.264/HEVC, VideoToolbox) vers l'app, qui renvoie stick/boutons. L'app dispose déjà des contrôles ; brique autonome testable dès qu'un PC est disponible, sans attendre le runtime natif.

---

## 4. Décisions techniques

- **XcodeGen** : le `.xcodeproj` est généré en CI à partir de `ios/project.yml` → pas de fichier de projet binaire dans le dépôt, zéro conflit.
- **Zéro dépendance externe côté app** : uniquement SwiftUI, Metal, MetalKit, GameController, Combine, CryptoKit, Compression, UniformTypeIdentifiers (le serveur Wi-Fi `Network` a été retiré).
- **Cible iOS 16.0**, iPhone uniquement (`TARGETED_DEVICE_FAMILY=1`), `arm64`, `UIRequiredDeviceCapabilities: [arm64, metal]`.
- **Signature** : `CODE_SIGNING_ALLOWED=NO` → `.ipa` non signé, à re-signer côté utilisateur (Sideloadly/AltStore/TrollStore).
- **Source de données immuable** : le packer refuse un `--out` dans le dossier source, vérifie l'espace disque, copie (ou lie) puis recalcule les SHA-256, n'ouvre jamais une archive du jeu en écriture. Le re-pack audio travaille exclusivement dans `--work` et écrit dans `--out`.
- **`fileImporter` unique** : porté par `RootView` (`.zip`), pour éviter deux sélecteurs concurrents entre le launcher et l'écran ZIP & fichiers ; celui-ci referme sa feuille puis rouvre Fichiers via `AppModel.chooseZipFromFilesSheet()`.
- **Honnêteté sur les limites** : `audio.rpf` reconstruit = TOC en clair + signature non conforme ; les shaders Xbox de `shaders.rpf` ne sont pas exécutables sur Metal (l'étape « shaders » précompile les équivalents Metal du runtime pour la puce) ; les données restent au format Xbox/RAGE, le runtime iOS actuel est un bootstrap Metal.
