# GTA6 iOS Port

Portage iOS non officiel (SwiftUI + Metal) de GTA VI, construit et empaqueté automatiquement en `.ipa` par GitHub Actions (`macos-latest`).

> Projet de fan, non affilié à Rockstar Games / Take-Two. Aucun fichier du jeu n'est distribué dans le dépôt : tu fournis tes propres données.

---

## Ce que fait la V2 (itération 2 — testable sur ton iPhone)

| Bloc | État V2 |
|---|---|
| **Paysage forcé** | L'app est **verrouillée en paysage dès le lancement**, même si le verrou de rotation de l'iPhone est activé (`Info.plist` paysage uniquement + `AppDelegate` + `requestGeometryUpdate`). Tous les écrans tiennent dans la largeur/hauteur, **sans aucun défilement**. |
| **Launcher SwiftUI** | Deux panneaux façon panneau « gear » de GTA V iOS : héros + **JOUER** à gauche, menu (Fichiers, Réglages, À propos + engrenage) et manette à droite |
| **Optimisé puces iPhone / Metal** | Détection de la puce (A11 → A18/A18 Pro, famille GPU Metal 6→9, Metal 3, ProMotion 120 Hz, RAM, budget mémoire), preset **Auto** choisi selon la puce, résolution adaptative, MSAA 1×/2×/4×, 120 FPS ProMotion en thermie nominale, baisse automatique (30 FPS, rendu réduit, MSAA off) si l'iPhone chauffe, en mode économie d'énergie ou sur alerte mémoire |
| **Manettes (`GameController.framework`)** | Détection auto **PlayStation (DualSense/DualShock) / Xbox / Nintendo / MFi**, glyphes dynamiques (✕ ○ □ △ / A B X Y / …) dans le launcher, l'overlay tactile et les hints en jeu |
| **Contrôles tactiles** | 2 sticks virtuels, croix de boutons, gâchettes, opacité réglable, affichables/masquables (bouton ou pause) |
| **« Jouer »** | Vérifie les fichiers dans `Documents/GameData` ; s'ils manquent, ouvre l'écran **« Fichiers du jeu requis »** avec les étapes d'import |
| **Import des fichiers** | **Plus de transfert PC/Wi-Fi** : plus de serveur d'upload ni de script d'envoi. Copie locale uniquement : USB via **Finder** (macOS) ou **Apple Devices** (Windows), **AirDrop** ou app **Fichiers** → `GTA6 Port/Documents/GameData` |
| **Intégrité** | `manifest.json` (présence + taille instantanées, SHA-256 complet à la demande) |
| **Moteur** | Bootstrap **Metal** : scène 3D « Vice City au crépuscule » pilotée par les sticks/boutons, réglage à chaud (preset, résolution, MSAA, cadence, thermie) |
| **Réglages** | 5 presets graphiques iPhone + mode **Auto par puce** (`iphone_graphics.json`), HUD, haptique, sensibilité, inversion Y — barre latérale + panneau détaillé |
| **Données de jeu** | `tools/pack_game_data.py` + `tools/rebuild_audio_rpf.py` : preset **`iphone`** **86,91 Go Windows / 93,32 Go décimaux une fois décompressé**, avec son réduit (dialogues, véhicules, ambiances, SFX ; sans radios, musique ni dispatch) |
| **CI** | `.github/workflows/build-ios.yml` → artifact **`GTA6iOSPort-ipa`** à chaque push |

### Ce que ce portage n'est pas (encore)

Le paquet de données que tu as sur PC est une build **Xbox Series** : `game_scarlett_master.exe`, `gameos.xvd`, DLL DirectX, archives `.rpf` propriétaires (RAGE). Ce binaire ne peut pas s'exécuter sur iOS tel quel. Les itérations livrent donc toute la plateforme autour (launcher, entrées, fichiers, vérification, rendu Metal réglé pour les puces Apple, réduction des données) et itèrent ensuite sur le runtime lui-même. Le plan détaillé, étape par étape avec un livrable testable à chaque fois, est dans [`docs/ROADMAP.md`](docs/ROADMAP.md) et [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## Récupérer le `.ipa`

1. GitHub → onglet **Actions** → dernier workflow **Build iOS IPA** (vert).
2. Section **Artifacts** → télécharger **`GTA6iOSPort-ipa`** (contient `GTA6iOSPort.ipa` + `build-info.txt`).
3. L'`.ipa` est **non signé** (`CODE_SIGNING_ALLOWED=NO`) : installe-le avec **Sideloadly**, **AltStore**, **SideStore** ou **TrollStore** (qui re-signent avec ton compte Apple).
4. Au premier lancement, touche **JOUER** : l'écran « Fichiers du jeu requis » s'ouvre, c'est normal (voir ci-dessous).

---

## Mettre les fichiers du jeu sur l'iPhone

### 1. Analyser (dry-run, ne touche à rien)

```powershell
python tools/pack_game_data.py analyse --root "C:\Games\Grand Theft Auto VI\game"
```

Rapport écrit dans `reports/game_data_analysis.md` + `.json`.
Le rapport déjà généré sur ta machine est dans [`reports/game_data_analysis.md`](reports/game_data_analysis.md).

### 2. Choisir un preset

| Preset | Taille conservée | Contenu |
|---|---|---|
| `full` | ~209 Go (Windows) | tout |
| `lite` | ~132 Go | sans artefacts Xbox ni cinématiques |
| `under100` | 98,5 Go Windows (105,8 Go décimaux) | monde libre + audio d'origine + base, sans scénario/cinématiques/navmesh/animations |
| `silent` | 72 Go Windows (77,3 Go décimaux) | monde + base, **sans son** |
| **`iphone`** | **86,91 Go Windows / 93,32 Go décimaux** | monde + base + **audio réduit** (dialogues, véhicules, ambiances, SFX ; radios, musique et dispatch retirés) — **cible iPhone, < 100 Go décimaux une fois décompressé** |

### 3. Construire l'audio réduit (`audio.rpf`)

`tools/rebuild_audio_rpf.py` utilise [`vicerpf`](https://github.com/0x000NULL/vicerpf) (open source, à installer à part), lit les clés dans **ton** `game_scarlett_master.exe`, extrait `audio.rpf` dans un dossier de travail, puis reconstruit une archive avec seulement **21 archives internes sur 103** (dialogues `Core.Speech.*`, véhicules, ambiances, SFX) :

```powershell
python tools/rebuild_audio_rpf.py `
  --vicerpf C:\tools\vicerpf.exe `
  --names C:\tools\names.txt `
  --game-root "D:\Games\Grand Theft Auto VI\game" `
  --work "D:\gta6-ios\work" `
  --out "D:\gta6-ios\modified\audio.rpf"
```

Le dossier source n'est jamais modifié. L'archive produite pèse **16 066 034 176 octets (14,96 Go Windows / 16,07 Go décimaux)** ; un rapport `audio.rpf.report.json` liste les 21 packs gardés et les 82 retirés, et vérifie que l'ensemble des entrées de l'archive reconstruite correspond exactement (`hashSetMatches: true`).

> **À savoir (honnête)** : l'archive reconstruite a une table des matières en clair et une **signature qui ne correspond plus** à celle attendue par le binaire Xbox d'origine. Elle se charge avec un **mod loader** ou un **runtime qui ignore la signature** (comme le runtime de ce portage) — pas par `game_scarlett_master.exe` seul. Les radios, la musique et la dispatch (police/hélico) ne sont plus dans le paquet ; le reste du son est conservé.

### 4. Construire le paquet `iphone` dans `D:\gta6-ios`

```powershell
# Simulation sans écriture : vérifie la taille finale < 100 Go décimaux
python tools/pack_game_data.py plan --preset iphone `
  --audio-rpf "D:\gta6-ios\modified\audio.rpf"

# Construction réelle : GameData (liens physiques, 0 octet dupliqué sur D:)
# + manifest.json ; --no-zip évite de doubler l'espace disque
python tools/pack_game_data.py apply --preset iphone --target-gb 100 `
  --audio-rpf "D:\gta6-ios\modified\audio.rpf" `
  --out "D:\gta6-ios\pack" --hardlink --no-zip --yes
```

Le dossier à copier sur l'iPhone est `D:\gta6-ios\pack\GameData` (`manifest.json` + les 9 archives : `levels.rpf` 76,16 Go décimaux / 70,92 Go affichés par Windows, `audio.rpf` réduit 16,07 Go décimaux / 14,96 Go Windows, `data.rpf`, `shaders.rpf`, `textures.rpf`, `common.rpf`, `script.rpf`, `appdata0.rpf`, `pack/core_restofworld001/...`), soit **86,91 Go Windows / 93,32 Go décimaux** au total. Le `--hardlink` exige que `--out` soit sur le même volume que les sources ; sinon retire-le (copie complète, ~87 Go).

### 5. Copier sur l'iPhone (sans Wi-Fi)

- **macOS** : Finder → iPhone → **Fichiers** → *GTA6 Port* → déposer le dossier **`GameData`** (ou AirDrop / app Fichiers → Sur mon iPhone → GTA6 Port).
- **Windows** : **Apple Devices** (Microsoft Store) ou iTunes → Fichiers → *GTA6 Port* → ajouter le dossier **`GameData`**.
- Le partage de fichiers est activé dans l'app (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`).
- Puis dans l'app : **FICHIERS DU JEU → Vérifier** → le statut passe à **PRÊT**. (SHA-256 complet disponible en option.)

---

## Contrôles

| Action | Tactile | Manette |
|---|---|---|
| Naviguer dans le launcher | toucher | croix / stick gauche (haut-bas) |
| Sélectionner | toucher | ✕ (PS) / A (Xbox, Switch) |
| Pause | bouton ⏸ | bouton **Menu** (≡ / ☰) |
| Diriger | stick gauche | stick gauche |
| Caméra | stick droit | stick droit |
| Accélérer / boost | bouton bas + gâchette gauche | ✕ / A / L2 |
| Freiner | bouton droit + gâchette droite | ○ / B / R2 |
| Changer la palette néon | bouton gauche | □ / X |
| Afficher/masquer les boutons tactiles | Pause → bouton dédié | via Pause |

Les glyphes affichés suivent la manette connectée : **✕ ○ □ △** (PlayStation), **A B X Y** (Xbox), **B A Y X / + −** (Nintendo), **A B X Y** (MFi).

---

## Structure du dépôt

```
.github/workflows/build-ios.yml   CI macOS : XcodeGen + xcodebuild + .ipa + artifact
ios/project.yml                   Définition du projet Xcode (XcodeGen), paysage uniquement
ios/GTA6Port/Sources/
  App/                            Point d'entrée SwiftUI, routage, verrou paysage (AppDelegate)
  Core/                           AppModel, GameDataStore (manifeste/SHA-256), SettingsStore, DeviceCapabilities (puce/GPU/thermie)
  Input/                          ControllerManager (GCController, familles, glyphes), GameInput
  UI/                             Theme, Launcher, Fichiers du jeu, Réglages, À propos, manette (paysage, sans défilement)
  Game/                           GameView, scène Metal (Shaders.metal, SceneRenderer, TunedMTKView), contrôles tactiles
ios/GTA6Port/Resources/           iphone_graphics.json (presets par puce), Assets.xcassets (icône)
tools/pack_game_data.py           Analyse / plan / apply sûr + manifest.json (+ --audio-rpf, --hardlink)
tools/rebuild_audio_rpf.py        Reconstruction d'audio.rpf allégé (RPF9 via vicerpf)
tools/make_icon.py                Génère l'icône 1024×1024
reports/                          Rapport d'analyse des données (généré)
docs/                             ARCHITECTURE.md, ROADMAP.md, TESTING.md
```

---

## Boucle d'itération

1. Tu installes l'artifact `GTA6iOSPort-ipa` sur ton iPhone.
2. Tu testes (voir la checklist [`docs/TESTING.md`](docs/TESTING.md)) et tu me remontes : bug, écran, comportement manette, perfs, taille.
3. Je corrige, je pousse sur `main`, GitHub Actions reconstruit, tu reprends le nouvel artifact.

Les fonctionnalités utiles sont conservées d'une itération à l'autre (seul le transfert Wi-Fi PC → iPhone a été retiré à ta demande en itération 2, remplacé par l'import locale Finder / Apple Devices / Fichiers).
