# GTA6 iOS Port

Portage iOS non officiel (SwiftUI + Metal) de GTA VI, construit et empaqueté automatiquement en `.ipa` par GitHub Actions (`macos-latest`).

> Projet de fan, non affilié à Rockstar Games / Take-Two. Aucun fichier du jeu n'est distribué dans le dépôt : tu fournis tes propres données.

---

## Ce que fait la V1.2 (itération 3 — testable sur ton iPhone)

| Bloc | État V1.2 |
|---|---|
| **Premier lancement** | L'app **demande le ZIP du jeu** et ouvre le **sélecteur Fichiers** iOS. Le chemin est **mémorisé** (marque-page security-scoped) et l'import reprend après une interruption. |
| **Import direct du ZIP** | Décompression **en flux** (stored/deflate + ZIP64) **directement dans `Documents/GameData`**, sans copie préalable du ZIP. Progression, fichier courant, annulation, reprise (archives déjà complètes sautées), contrôle d'espace libre, CRC32 + tailles. |
| **Recompilation des shaders** | Après extraction : compilation de la bibliothèque Metal **sur l'iPhone**, précompilation des pipelines MSAA 1×/2×/4× et écriture d'un **cache binaire Metal** (`MTLBinaryArchive`) pour la puce détectée. Rapport affiché dans l'app. |
| **Paysage forcé** | L'app est **verrouillée en paysage dès le lancement**, même si le verrou de rotation est activé. Tous les écrans tiennent dans la hauteur utile, **sans défilement ni texte tronqué**. |
| **Launcher SwiftUI** | Deux panneaux : héros + gros bouton **JOUER / INSTALLER LE JEU** à gauche, menu (ZIP & fichiers, Réglages, À propos + engrenage) et manette à droite. |
| **Optimisé puces iPhone / Metal** | Détection de la puce (A11 → A18/A18 Pro, GPU Metal 6→9, Metal 3, ProMotion 120 Hz, RAM, budget mémoire), preset **Auto** selon la puce, résolution adaptative, MSAA, baisse automatique si l'iPhone chauffe ou en économie d'énergie. |
| **Manettes (`GameController.framework`)** | Détection auto **PlayStation / Xbox / Nintendo / MFi**, glyphes dynamiques (✕ ○ □ △ / A B X Y / …), hints adaptés. |
| **Contrôles tactiles** | 2 sticks virtuels, croix de boutons, gâchettes, opacité réglable, affichables/masquables. |
| **Intégrité** | `manifest.json` (présence + taille instantanées, SHA-256 complet à la demande) ; import vérifié par CRC32/taille, puis `Vérifier`/`SHA-256` dans l'app. |
| **Données de jeu** | `tools/pack_game_data.py` + `tools/rebuild_audio_rpf.py` : preset **`iphone`** **73,72 Go Windows / 79,16 Go décimaux une fois décompressé**, avec son réduit (dialogues du joueur, véhicules, ambiances, SFX ; sans radios, musique, dispatch ni dialogues des piétons). |
| **CI** | `.github/workflows/build-ios.yml` → artifact **`GTA6iOSPort-ipa`** à chaque push. |

### Ce que ce portage n'est pas (encore)

Le paquet de données est une build **Xbox Series** : `game_scarlett_master.exe`, `gameos.xvd`, DLL DirectX, archives `.rpf` propriétaires (RAGE). Ce binaire ne peut pas s'exécuter sur iOS tel quel, et les shaders Xbox (DXIL/SC) de `shaders.rpf` **ne sont pas convertibles en Metal par cette app**. La « recompilation des shaders » précompile les **équivalents Metal du runtime** (pipelines + cache binaire propre à la puce) ; elle ne traduit pas le bytecode Xbox. Le plan détaillé est dans [`docs/ROADMAP.md`](docs/ROADMAP.md) et [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## Récupérer le `.ipa`

1. GitHub → onglet **Actions** → dernier workflow **Build iOS IPA** (vert).
2. Section **Artifacts** → télécharger **`GTA6iOSPort-ipa`** (contient `GTA6iOSPort.ipa` + `build-info.txt`).
3. L'`.ipa` est **non signé** (`CODE_SIGNING_ALLOWED=NO`) : installe-le avec **Sideloadly**, **AltStore**, **SideStore** ou **TrollStore** (qui re-signent avec ton compte Apple).
4. Au premier lancement, l'app **ouvre le sélecteur Fichiers** pour choisir le ZIP du jeu (une fois par installation).

---

## Mettre les fichiers du jeu sur l'iPhone

### 1. Analyser (dry-run, ne touche à rien)

```powershell
python tools/pack_game_data.py analyse --root "C:\Games\Grand Theft Auto VI\game"
```

Rapport écrit dans `reports/game_data_analysis.md` + `.json`. Le rapport déjà généré sur ta machine est dans [`reports/game_data_analysis.md`](reports/game_data_analysis.md).

### 2. Choisir un preset

| Preset | Taille conservée | Contenu |
|---|---|---|
| `full` | ~209 Go (Windows) | tout |
| `lite` | ~132 Go | sans artefacts Xbox ni cinématiques |
| `under100` | 98,5 Go Windows (105,8 Go décimaux) | monde libre + audio d'origine + base, sans scénario/cinématiques/navmesh/animations |
| `silent` | 71,95 Go Windows (77,25 Go décimaux) | monde + base, **sans son** |
| **`iphone`** | **73,72 Go Windows / 79,16 Go décimaux** | monde + base + **audio réduit** — **cible iPhone, < 100 Go décimaux une fois décompressé** |

### 3. Construire l'audio réduit (`audio.rpf`)

`tools/rebuild_audio_rpf.py` utilise [`vicerpf`](https://github.com/0x000NULL/vicerpf) (open source, à installer à part), lit les clés dans **ton** `game_scarlett_master.exe`, extrait `audio.rpf` dans un dossier de travail, puis reconstruit une archive avec seulement **20 archives internes sur 103** (dialogues du joueur `Speech.Player/VOFX`, véhicules, ambiances, SFX) :

```powershell
python tools/rebuild_audio_rpf.py `
  --vicerpf C:\tools\vicerpf.exe `
  --names C:\tools\names.txt `
  --game-root "D:\Games\Grand Theft Auto VI\game" `
  --work "D:\gta6-ios\work" `
  --out "D:\gta6-ios\modified\audio_lite.rpf"
```

Le dossier source n'est jamais modifié. L'archive produite pèse **1 906 539 008 octets (1,78 Go Windows / 1,91 Go décimaux)** ; un rapport `audio_lite.rpf.report.json` liste les 20 packs gardés et celui retiré (`Core.Speech.Ped`, 13,19 GiB), et vérifie que l'ensemble des entrées correspond exactement (`hashSetMatches: true`). `--keep-ped-speech` conserve les dialogues des piétons (archive ~16 Go).

> **À savoir (honnête)** : l'archive reconstruite a une table des matières en clair et une **signature qui ne correspond plus** à celle attendue par le binaire Xbox d'origine. Elle se charge avec un **mod loader** ou un **runtime qui ignore la signature** (comme le runtime de ce portage) — pas par `game_scarlett_master.exe` seul. Radios, musique, dispatch et dialogues des piétons ne sont plus dans le paquet ; le reste du son est conservé.

### 4. Construire le paquet `iphone` dans `D:\gta6-ios`

```powershell
# Simulation sans écriture : vérifie la taille finale < 100 Go décimaux
python tools/pack_game_data.py plan --preset iphone `
  --audio-rpf "D:\gta6-ios\modified\audio_lite.rpf"

# Construction réelle : GameData (liens physiques, 0 octet dupliqué sur D:)
# + manifest.json ; --no-zip évite de doubler l'espace disque.
# --hash-cache réutilise les SHA-256 du manifeste précédent (repack rapide).
python tools/pack_game_data.py apply --preset iphone --target-gb 100 `
  --audio-rpf "D:\gta6-ios\modified\audio_lite.rpf" `
  --out "D:\gta6-ios\pack" --hardlink --no-zip --yes `
  --hash-cache "D:\gta6-ios\pack\GameData\manifest.json"
```

Le dossier livré est `D:\gta6-ios\pack\GameData` (`manifest.json` + 9 archives : `levels.rpf` 76,16 Go décimaux / 70,92 Go Windows, `audio.rpf` réduit 1,91 Go décimaux / 1,78 Go Windows, `data.rpf`, `shaders.rpf`, `textures.rpf`, `common.rpf`, `script.rpf`, `appdata0.rpf`, `pack/core_restofworld001/...`), soit **73,72 Go Windows / 79,16 Go décimaux** au total. Le `--hardlink` exige que `--out` soit sur le même volume que les sources ; sinon retire-le (copie complète, ~74 Go).

### 5. Importer sur l'iPhone (sans Wi-Fi)

1. Mettre le paquet dans un **ZIP** accessible à l'app Fichiers : soit `apply ... --zip` (produit `GTA6iOSPort-GameData.zip`), soit compresser le dossier `GameData` (compression « stocké » recommandée). Copie locale USB (Finder / Apple Devices), AirDrop ou iCloud Drive — **pas de transfert Wi-Fi intégré à l'app**.
2. Ouvrir **GTA6 Port** : au premier lancement, l'app demande le ZIP et ouvre le **sélecteur Fichiers** ; choisir le ZIP. Le chemin est mémorisé.
3. L'app **décompresse directement** dans `Documents/GameData` (le ZIP n'est pas copié), affiche la progression, annule/reprend si besoin, puis **recompile les shaders Metal** pour la puce.
4. À la fin : **JOUER MAINTENANT**. L'écran **ZIP & fichiers du jeu** permet ensuite de vérifier, relancer un SHA-256, réimporter ou retirer les données.

> Prévoir la place pour le **ZIP (~79 Go) + les fichiers extraits (~79 Go)** pendant l'import. Une fois l'installation terminée, le ZIP peut être supprimé de Fichiers pour récupérer la place. L'app ne le modifie jamais.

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
  Core/                           AppModel, GameDataStore (manifeste/ZIP/SHA-256), ZipArchive (flux ZIP64),
                                  ShaderForge (compilation Metal + cache binaire), SettingsStore, DeviceCapabilities
  Input/                          ControllerManager (GCController, familles, glyphes), GameInput
  UI/                             Theme, Launcher, ZIP & fichiers du jeu, Réglages, À propos, manette (paysage, sans défilement)
  Game/                           GameView, scène Metal (Shaders.metal, SceneRenderer, TunedMTKView), contrôles tactiles
ios/GTA6Port/Resources/           iphone_graphics.json (presets par puce), Assets.xcassets (icône)
tools/pack_game_data.py           Analyse / plan / apply sûr + manifest.json (+ --audio-rpf, --hardlink, --hash-cache, --zip)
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

Les fonctionnalités utiles sont conservées d'une itération à l'autre. L'itération 3 remplace l'ancien import manuel (Finder / Apple Devices / Fichiers) par le flux classique **sélection du ZIP → décompression directe → shaders iPhone**.
