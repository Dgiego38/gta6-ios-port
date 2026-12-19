# Architecture & chemin technique

## 1. Où on en est (V1.4 — itération 5)

```
iPhone (paysage verrouillé, même avec le verrou de rotation activé)
┌──────────────────────────────────────────────────────────────────────┐
│ GTA6Port.app (SwiftUI)                                                │
│                                                                      │
│  AppDelegate ──► .landscape forcé + requestGeometryUpdate            │
│                                                                      │
│  RootView ──► navigation par pile (AppModel.routeStack)              │
│    │            launcher → importer / settings / about / game        │
│    │            (bouton ‹ RETOUR sur chaque écran, jamais bloqué)    │
│    │                                                                  │
│    ├─ Launcher paysage (tactile + GameController)                    │
│    │    ├─ JOUER / IMPORTER LE JEU ──► vérifie manifest.json         │
│    │    │      ├─ PRÊT             ──► GameView                      │
│    │    │      └─ sinon            ──► Jeu & fichiers                 │
│    │    ├─ JEU & FICHIERS ── source (ZIP/dossier), catalogue,        │
│    │    │      sélection, espace libre, import, reprise, shaders     │
│    │    ├─ RÉGLAGES ── Graphismes / Tactile / Manette / HUD          │
│    │    └─ À PROPOS ── puce, GPU Metal, thermie, mémoire, sonde       │
│    │                                                                  │
│    ├─ GameFilesView (Jeu & fichiers)                                  │
│    │    1. Source : .fileImporter racine (ZIP ou dossier)            │
│    │    2. Ce que vous voulez garder : 11 groupes du catalogue        │
│    │    3. Place libre iPhone + jauge + marge                         │
│    │    4. Import → progression → résultat (Jouer / Reprendre)       │
│    │                                                                  │
│    ├─ GameView (session Metal) ── Pause → Réglages (pile),           │
│    │     Quitter vers le menu principal (sans quitter l'app)         │
│    │                                                                  │
│    └─ Premier lancement : autoPromptSourceIfNeeded() ouvre Jeu &      │
│         fichiers + sélecteur Fichiers (une fois par installation)    │
│                                                                      │
│  GameDataStore                                                        │
│    ├─ GameCatalog (game_catalog.json embarqué, 111 fichiers, 11 grp)  │
│    ├─ stageSource(url:) : dossier ou ZIP (répertoire central)         │
│    │     → fichiers reconnus + marque-page security-scoped            │
│    ├─ sélection par groupes + autoSelect selon l'espace libre         │
│    ├─ beginSelectedImport() : copie flux (dossier) ou extraction flux │
│    │     (ZipArchive : stored/deflate, ZIP64, CRC32) des seuls fichiers│
│    │     cochés → manifeste → shaders → done / failed / cancelled     │
│    ├─ InstallProgress : extracting → validating → shaders → done      │
│    ├─ ShaderForge : makeLibrary(source:) + pipelines MSAA 1×/2×/4×    │
│    │     → MTLBinaryArchive shaders_ios.metallib + rapport JSON       │
│    └─ Repli sur place : fichiers déjà complets sautés (reprise)       │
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
- `LandscapeEnforcer` complète par `UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)` + `requestGeometryUpdate` au lancement.
- **`MenuScaffold` borne la hauteur du contenu** (`GeometryReader` : largeur − 32, hauteur − 62 pt d'en-tête + bouton retour) : un écran trop haut ne peut plus repousser l'en-tête hors de l'écran ni déborder en bas. Tous les écrans sont en **panneaux paysage sans `ScrollView`**, avec largeurs responsives et `minimumScaleFactor` pour éviter toute troncature à la largeur utile (≈ 750 pt sur iPhone 16 Pro).
- **Navigation par pile** (`AppModel.routeStack`) : `launcher`, `importer`, `settings`, `about`, `game`. Aucune feuille modale `.fullScreenCover` pour les menus (l'ancien flux pouvait bloquer le retour) ; chaque écran a un bouton **‹ MENU PRINCIPAL / ‹ RETOUR** en haut à gauche ; depuis la pause, **Quitter vers le menu principal** remplace la route par `[.launcher]` sans quitter l'app. Les réglages ouverts depuis la pause s'empilent au-dessus du jeu (`[.launcher, .game, .settings]`) : le retour ramène sur la pause, la session reste montée.

### Chaîne d'entrées

`GameController.framework` → `ControllerManager` (détection famille via `productCategory` + `vendorName`) → `GameInput` (sticks + boutons, fusion tactile/manette) → `SceneRenderer` et `TouchControlsView` (surlignage) + `MenuCommand` pour la navigation.

Les glyphes sont portés par `PadFamily.glyphs` : un seul point de vérité, utilisé par le launcher, les hints en jeu, l'overlay tactile et la légende manette (PlayStation ✕○□△, Xbox/Green A/B/X/Y, Nintendo, MFi). La croix/stick haut-bas parcourt les entrées du launcher, la validation ouvre l'entrée, **B / Échap** déclenche `goBack()` sur les écrans et la reprise en pause.

### Puce iPhone, GPU Metal et thermie (`DeviceCapabilities`)

- **Puce** : identifiant matériel (`uname` → `iPhone16,2`…) → table A11 → A18/A18 Pro + repli par génération, RAM, écran 60/120 Hz (ProMotion), `tier` 0 (A11–A13) / 1 (A14–A15) / 2 (A15 Pro–A16) / 3 (A17 Pro–A18).
- **GPU Metal** : famille Apple6 → Apple9 (`supportsFamily`), support Metal 3, `hasUnifiedMemory`, `recommendedMaxWorkingSetSize`, `maxBufferLength`.
- **Thermie** : `ProcessInfo.thermalStateDidChangeNotification` → `ThermalLevel` ; `NSProcessInfoPowerStateDidChange` (économie d'énergie) ; `UIApplication.didReceiveMemoryWarningNotification`.
- **Mémoire libre du processus** : `task_info(TASK_VM_INFO)` (`limit - phys_footprint`).

### Réglage Metal par puce (`SettingsStore` + `SceneRenderer`)

- `iphone_graphics.json` v2 : 5 presets (`ultra_low`, `low`, `balanced`, `pro`, `max`) avec `tier`, `proMotionFPS`, `memoryBudgetMB` ; défaut **`auto`** = preset dont le `tier` correspond à la puce détectée (A17 Pro–A18 → Maximum, A15 Pro–A16 → Qualité, A14–A15 → Équilibré, A12–A13 → Performance).
- `SceneRenderer.currentTuning()` calcule à chaud :
  - **cadence** : `targetFPS` du preset, portée à `proMotionFPS` (120) sur écran 120 Hz **si** thermie nominale et pas d'économie d'énergie ; plafonnée à 30 FPS en économie d'énergie ou thermie sérieuse/critique ;
  - **résolution** : `resolutionScale` du preset × facteur thermique (×0,8 très chaud, ×0,62 critique) ×0,75 si alerte mémoire, bornée [0,25 ; 1] ; appliquée par `TunedMTKView` (`autoResizeDrawable = false`, `drawableSize` recalculé dans `layoutSubviews`) ;
  - **MSAA** : 1×/2×/4× selon le preset, désactivé si thermie sérieuse/alerte mémoire, validé par `supportsTextureSampleCount`, pipeline recréé (`rasterSampleCount`).
- Le renderer s'abonne à `settings.$selectedPresetID` (Combine) et aux notifications système pour réaccorder le rendu sans relancer le jeu.

### Lecture directe sur disque externe (V1.4)

- **Source externe** : l'utilisateur branche un disque USB-C à l'iPhone, ouvre **Jeu & fichiers** → **Choisir le dossier du jeu**, et sélectionne le dossier `game` dans **Fichiers** (ou son parent contenant `game/`). `GameDataStore.stageSource(url:)` garde un **jeton security-scoped** (`activateExternalScope`) pendant toute la session : les archives restent sur le disque, **rien n'est copié** dans `Documents/GameData`.
- **Contrôle de compatibilité** : `refreshExternal()` vérifie pour chaque fichier du catalogue trouvé la présence + la taille sur le disque, et exige le groupe **Monde & moteur** complet pour passer à **PRÊT**. Les groupes absents sont affichés grisés. Le manifeste affiché est synthétisé (`preset: "external"`), aucun fichier de manifeste n'est écrit.
- **VÉRIFIER & SHADERS** : `startExternalRun(state:picked:)` contrôle les fichiers sélectionnés puis lance `ShaderForge.compile` avec le `shaders.rpf` du disque (lecture directe). Échec clair si le disque est débranché ou si un fichier a changé de taille.
- **Honnêteté** : cette étape identifie et vérifie le jeu Xbox complet, précompile les shaders Metal du runtime et donne les menus, mais n'exécute pas `game_scarlett_master.exe` (Xbox/Windows/D3D12). Le mode ZIP (import sélectif) reste disponible.

### Catalogue, import sélectif et « recompilation des shaders pour iPhone »

- **`tools/make_catalog.py`** scanne tout le dossier `game` (règles de `pack_game_data.py`) et écrit `ios/GTA6Port/Resources/game_catalog.json` (embarqué dans l'app) : 111 fichiers de base, 224 Go décimaux, répartis en 11 groupes — `core` (Monde & moteur, verrouillé), `audio`, `story`, `movies`, `navmeshes`, `anim`, `packs`, `restofworld`, `minigames`, `bvh`, `platform` (fichiers Xbox/PC). Chaque fichier porte son chemin d'installation, sa taille d'origine et d'éventuels alias (ex. `audio_lite.rpf` préféré pour `audio.rpf`).
- **`GameDataStore.stageSource(url:)`** accepte un **ZIP** ou un **dossier** choisi dans Fichiers (`fileImporter` racine, `[.zip, .folder]`). Pour un dossier, il cherche les chemins du catalogue (racine ou sous-dossier `game/`) ; pour un ZIP, il lit uniquement le **répertoire central** (`ZipArchive(url:)`) et applique `makePlan(requireGamePackage: false)`. Il enregistre le **marque-page security-scoped** et la dernière sélection dans `UserDefaults` (`gta6.zipSource`, `gta6.selection`), puis prépare la sélection par défaut (`autoSelect`) selon l'espace libre.
- **Sélection** : `toggleGroup`, `selectEssentials`, `selectAllAvailable` ; `selectedMatches` / `selectedBytes` / `requiredAdditionalBytes` (déduit les fichiers déjà complets) ; `fitsStorage` compare l'espace libre (`volumeAvailableCapacityForImportantUsage`) + marge de 300 Mo. Le groupe `core` est toujours inclus ; un fichier absent de la source est affiché grisé « absent ».
- **`beginSelectedImport()`** (tâche détachée) : n'écrit que les fichiers cochés dans `Documents/GameData` — copie en flux (blocs de 8 Mio) depuis un dossier, ou extraction en flux depuis le ZIP (`ZipArchive.extract` : stored/deflate, ZIP64, CRC32, taille vérifiée, suppression du fichier partiel en cas d'annulation/erreur). Les fichiers déjà présents avec la bonne taille sont sautés (reprise). `manifest.json` (preset `custom`, fichiers + tailles) est écrit en dernier, puis `ShaderForge.compile` s'exécute. `InstallProgress` publie l'étape (`extracting`, `validating`, `shaders`, `done`, `failed`, `cancelled`), le fichier courant, les octets écrits/total et le message.
- **`ShaderForge`** (`Sources/Core/ShaderForge.swift`) : compile **sur l'iPhone** la bibliothèque Metal du runtime (`makeLibrary(source:)`), précompile les pipelines `scene_vertex`/`scene_fragment` pour **MSAA 1×, 2× et 4×** en `bgra8Unorm`, sérialise un **cache binaire Metal** (`MTLBinaryArchive` → `shaders_ios.metallib`) et écrit `shaders_ios_report.json` dans `Application Support/GTA6Port/ShaderCache`. Le rapport n'est « à jour » que si la source, la puce et la famille GPU correspondent.
- **Honnêteté** : cette étape précompile les équivalents Metal du runtime pour la puce de l'iPhone ; elle **ne convertit pas** les shaders Xbox (bytecode DXIL/SC) stockés dans `shaders.rpf`, qui ne sont pas exécutables sur Metal.

### Chaîne de données

```
D:\Games\Grand Theft Auto VI\game   (source, jamais modifiée)
        │
        ├─ tools/rebuild_audio_rpf.py (vicerpf, RPF9)
        │     audio.rpf d'origine ──► audio_lite.rpf + audio_lite.rpf.report.json
        │        radios, musique, dispatch et dialogues des piétons (Core.Speech.Ped)
        │        retirés ; 20 archives internes sur 103 conservées ; TOC en clair,
        │        signature non conforme
        │
        │  tools/pack_game_data.py
        ├─ analyse : tailles par dossier/extension, règles candidates, doublons
        ├─ plan    : ce qui est gardé/retiré (preset iphone = 73,72 Go Windows / 79,16 Go décimaux)
        └─ apply   : pack/GameData + manifest.json (--hardlink, --hash-cache)
                     │                     │
                     │                     └─ tools/make_zip.py ──► GTA6iOSPort-GameData.zip
                     │                          (ZIP stocké ZIP64, manifest.json en dernier)
                     ▼
        tools/make_catalog.py ──► ios/GTA6Port/Resources/game_catalog.json
                     │
                     ▼
   ZIP ou dossier choisi dans Fichiers (GTA6 Port)
                     │
                     ▼
   GameDataStore : catalogue → groupes cochés → espace libre → import sélectif
                     │
                     ▼
   Documents/GameData (manifest.json en dernier)
   ──► présence + taille (instantané) / SHA-256 complet à la demande
   ──► ShaderForge : shaders Metal iPhone + cache binaire
```

`manifest.json` du packer (schéma v1) : `files[{path,size,sha256,tier,repacked?,source?}]`, `preset`, `presetDescription`, `extractedBytes`, `target{maxExtractedBytes,underTarget}`, `repackedArchives[...]`, `notes`, `generatedAt`. Le manifeste réécrit par l'app lors d'un import sélectif contient : `preset: "custom"`, `presetDescription` (groupes choisis), `sourceRoot` (nom de la source), `fileCount`, `extractedBytes`, `files[{path,size}]` (sans SHA-256), `notes` (dont les limites shaders Xbox).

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
- **Paysage forcé** au lancement, menus inspirés de `uxsmr/gta5-ios-port`.
- **Suppression complète du transfert PC** (serveur Wi-Fi, script d'envoi, UI d'upload).
- **Réglages pensés pour les puces Apple et Metal** : détection puce/GPU/ProMotion/thermie/mémoire, preset Auto par puce, résolution adaptative, MSAA, 120 FPS ProMotion, baisse automatique en cas de chauffe.
- **Re-pack `audio.rpf`** : radios, musique et dispatch retirées (21 archives internes sur 103 conservées). Preset **`iphone`** : 86,91 Go Windows / 93,32 Go décimaux.

### Itération 3 — Import classique par ZIP + shaders iPhone + UI compacte (livrée, V1.2, `e38a830` → `aa5fbf2`)
- **Premier lancement** : l'app demande le **ZIP du jeu** et ouvre le **sélecteur Fichiers** ; chemin mémorisé, reprise.
- **`ZipArchive` en flux** (stored/deflate, ZIP64, CRC32, reprise) : décompression directe dans `Documents/GameData`, manifeste en dernier.
- **« Recompiler les shaders pour iPhone »** : `ShaderForge` compile la bibliothèque Metal sur l'appareil, pipelines MSAA 1×/2×/4×, `MTLBinaryArchive` + rapport.
- **Audio encore réduit** : dialogues des piétons retirés → `audio_lite.rpf` = **1 906 539 008 octets (1,78 Go Windows / 1,91 Go décimaux)** ; preset **`iphone`** = **73,72 Go Windows / 79,16 Go décimaux**.

### Itération 4 — Catalogue complet, import sélectif, ZIP fourni, menus refaits (livrée, V1.3)
- **`game_catalog.json` embarqué** : les 111 fichiers de base du dossier `game` identifiés et groupés (Monde & moteur, Audio, Scénario, Cinématiques, Navigation, Animations, Packs, Décor, Mini-jeux, BVH4, Xbox/PC).
- **Import sélectif depuis un ZIP ou un dossier** : source choisie dans Fichiers, groupes cochés, taille réelle depuis la source, **espace libre de l'iPhone vérifié** (+ marge), import en flux de la seule sélection, reprise, annulation, manifeste puis shaders iPhone.
- **ZIP tout prêt fourni** : `tools/make_zip.py` produit `D:\gta6-ios\GTA6iOSPort-GameData.zip` (stocké ZIP64) — plus besoin de zipper `pack\GameData` soi-même.
- **Navigation & menus refaits** : pile de routes au lieu de feuilles modales, bouton **‹ RETOUR** partout, **B / Échap** = retour, **Quitter vers le menu principal** depuis la pause sans quitter l'app, thème vitré et accents par section (Launcher, Jeu & fichiers, Réglages, À propos).

### Itération 5 — Jeu lu sur disque externe (cette version, V1.4)
- **Lecture directe** : le dossier `game` complet est choisi dans Fichiers sur un disque USB-C ; l'app garde le marque-page security-scoped et lit le jeu **sur place** (aucune copie, 0 octet dans `Documents/GameData`).
- **Compatibilité** : `refreshExternal()` vérifie les 111 fichiers du catalogue (présence + taille) et exige Monde & moteur pour PRÊT ; groupes absents affichés grisés.
- **VÉRIFIER & SHADERS** : contrôle des fichiers sélectionnés puis `ShaderForge` sur le `shaders.rpf` du disque ; message clair si le disque est retiré.
- **Menus conservés** : launcher, Jeu & fichiers, Réglages, À propos, pause et retour fiable ; le mode ZIP (import sélectif) reste disponible.

### Itération 6 — Premiers assets réels dans Metal
- Convertisseur des premiers formats RAGE rencontrés (mesh + textures) vers un format intermédiaire (glTF/GLB ou binaire maison + KTX2/PNG).
- `SceneRenderer` charge un quartier (géométrie + textures + matériaux) à la place de la ville procédurale, avec caméra libre.
- Streaming depuis le dossier `GameData` : on ne lit que ce qui est devant la caméra.

### Itération 7 — Monde & gameplay
- Streaming de cellules, collisions, véhicules (physique simple), PNJ/trafic avec densité pilotée par le preset.
- HUD, missions, sauvegardes locales.

### Itération 8 — Réduction plus profonde (optionnelle)
- `levels.rpf` (~71 Go) : LOD/textures adaptées au téléphone, cinématiques `movies.rpf` partielles — pour gagner encore de l'espace.
- `under100` avec scénario/animations (actuellement 98,53 Go Windows / 105,80 Go décimaux).

### En parallèle (option rapide « jouer pour de vrai »)
- **Mode Streaming PC** : un hôte PC exécute le jeu sur ton GPU et streame la vidéo (H.264/HEVC, VideoToolbox) vers l'app, qui renvoie stick/boutons. L'app dispose déjà des contrôles ; brique autonome testable dès qu'un PC est disponible, sans attendre le runtime natif.

---

## 4. Décisions techniques

- **XcodeGen** : le `.xcodeproj` est généré en CI à partir de `ios/project.yml` → pas de fichier de projet binaire dans le dépôt, zéro conflit.
- **Zéro dépendance externe côté app** : uniquement SwiftUI, Metal, MetalKit, GameController, Combine, CryptoKit, Compression, UniformTypeIdentifiers.
- **Cible iOS 16.0**, iPhone uniquement (`TARGETED_DEVICE_FAMILY=1`), `arm64`, `UIRequiredDeviceCapabilities: [arm64, metal]`.
- **Signature** : `CODE_SIGNING_ALLOWED=NO` → `.ipa` non signé, à re-signer côté utilisateur (Sideloadly/AltStore/TrollStore).
- **Source de données immuable** : le packer refuse un `--out` dans le dossier source, vérifie l'espace disque, copie (ou lie) puis recalcule les SHA-256, n'ouvre jamais une archive du jeu en écriture. Le re-pack audio travaille exclusivement dans `--work` et écrit dans `--out`. `tools/make_zip.py` refuse un `--out` dans `--src`.
- **`fileImporter` unique** : porté par `RootView` (`[.zip, .folder]`), ouvert par `AppModel.showSourceImporter` ; aucun sélecteur concurrent, aucune temporisation de fermeture de feuille.
- **Honnêteté sur les limites** : `audio.rpf` reconstruit = TOC en clair + signature non conforme ; les shaders Xbox de `shaders.rpf` ne sont pas exécutables sur Metal (l'étape « shaders » précompile les équivalents Metal du runtime pour la puce) ; les données restent au format Xbox/RAGE, le runtime iOS actuel est un bootstrap Metal.
