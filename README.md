# GTA6 iOS Port

Portage iOS non officiel (SwiftUI + Metal) de GTA VI, construit et empaqueté automatiquement en `.ipa` par GitHub Actions (`macos-latest`).

> Projet de fan, non affilié à Rockstar Games / Take-Two. Aucun fichier du jeu n'est distribué dans le dépôt : tu fournis tes propres données.

---

## Ce que fait la V1.4 (itération 5 — testable sur ton iPhone)

| Bloc | État V1.4 |
|---|---|
| **Jeu lu sur le disque externe** | Branche un **disque dur / SSD USB-C** à l'iPhone, ouvre **Jeu & fichiers** → **Choisir le dossier du jeu** et sélectionne le dossier `game` dans **Fichiers**. L'app **lit le jeu directement sur le disque** : **aucune copie** dans `Documents/GameData`, **0 octet écrit**. Le chemin est mémorisé (marque-page security-scoped) et retrouvé au lancement. |
| **Catalogue complet des fichiers** | `tools/make_catalog.py` scanne tout `game` (111 fichiers, 224 Go décimaux) et embarque `game_catalog.json` dans l'app : chaque fichier de base est **identifié et groupé** (Monde & moteur, Audio, Scénario, Cinématiques, Navigation, Animations, Packs, Décor, Mini-jeux, BVH4, Fichiers Xbox/PC). L'écran affiche ce que le disque contient et ce qui manque. |
| **Compatibilité + shaders** | Le bouton **VÉRIFIER & SHADERS** contrôle la présence et la taille des fichiers sur le disque (groupe Monde & moteur obligatoire), puis recompile les **shaders Metal pour la puce de l'iPhone**. Aucune conversion des shaders Xbox (DXIL/SC), qui ne sont pas exécutables sur Metal. |
| **ZIP encore possible** | Un ZIP du jeu reste accepté : dans ce cas seulement, l'app **importe la sélection** dans `Documents/GameData` (copie/extraction en flux, espace libre vérifié). |
| **Reprise & intégrité** | Chemin mémorisé (marque-page security-scoped), `Vérifier` (présence + taille) en lecture directe, reprise après interruption en mode ZIP (fichiers déjà complets sautés), manifeste écrit en dernier, CRC32 à l'extraction, `SHA-256` complet à la demande en mode installé. |
| **Recompilation des shaders** | Après import : compilation de la bibliothèque Metal **sur l'iPhone**, pipelines MSAA 1×/2×/4× et **cache binaire Metal** (`MTLBinaryArchive` → `shaders_ios.metallib`) + rapport par puce. |
| **Menus refaits & navigation fiable** | Navigation par **pile d'écrans** (plus aucune feuille modale bloquante) : bouton **Retour** bien visible sur chaque écran, **B / Échap** de la manette revient en arrière, et depuis la pause **Quitter vers le menu principal** ramène au launcher sans quitter l'app. Launcher, Jeu & fichiers, Réglages et À propos ont une nouvelle presentation (cartes vitrées, hiérarchie claire, accents par section). |
| **Paysage forcé** | L'app est **verrouillée en paysage dès le lancement**, même si le verrou de rotation est activé. Tous les écrans tiennent dans la hauteur utile, **sans défilement ni texte tronqué**. |
| **Optimisé puces iPhone / Metal** | Détection de la puce (A11 → A18/A18 Pro, GPU Metal 6→9, Metal 3, ProMotion 120 Hz, RAM, budget mémoire), preset **Auto** selon la puce, résolution adaptative, MSAA, baisse automatique si l'iPhone chauffe ou en économie d'énergie. |
| **Manettes (`GameController.framework`)** | Détection auto **PlayStation / Xbox / Nintendo / MFi**, glyphes dynamiques (✕ ○ □ △ / A B X Y / …), hints adaptés. |
| **Contrôles tactiles** | 2 sticks virtuels, croix de boutons, gâchettes, opacité réglable, affichables/masquables. |
| **Données de jeu** | `tools/pack_game_data.py` + `tools/rebuild_audio_rpf.py` : preset **`iphone`** **73,72 Go Windows / 79,16 Go décimaux une fois décompressé**, avec son réduit (dialogues du joueur, véhicules, ambiances, SFX ; sans radios, musique, dispatch ni dialogues des piétons). |
| **CI** | `.github/workflows/build-ios.yml` → artifact **`GTA6iOSPort-ipa`** à chaque push. |

### Ce que ce portage n'est pas (encore)

Le paquet de données est une build **Xbox Series** : `game_scarlett_master.exe`, `gameos.xvd`, DLL DirectX, archives `.rpf` propriétaires (RAGE). Ce binaire ne peut pas s'exécuter sur iOS tel quel, et les shaders Xbox (DXIL/SC) de `shaders.rpf` **ne sont pas convertibles en Metal par cette app**. La « recompilation des shaders » précompile les **équivalents Metal du runtime** (pipelines + cache binaire propre à la puce) ; elle ne traduit pas le bytecode Xbox. La V1.4 lit donc **le jeu complet directement sur le disque externe** (identification, contrôle de compatibilité, shaders, menus), sans copie ; le runtime du jeu lui-même reste un bootstrap Metal. Le plan détaillé est dans [`docs/ROADMAP.md`](docs/ROADMAP.md) et [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## Récupérer le `.ipa` et le ZIP du jeu

1. GitHub → onglet **Actions** → dernier workflow **Build iOS IPA** (vert).
2. Section **Artifacts** → télécharger **`GTA6iOSPort-ipa`** (contient `GTA6iOSPort.ipa` + `build-info.txt`).
3. L'`.ipa` est **non signé** (`CODE_SIGNING_ALLOWED=NO`) : installe-le avec **Sideloadly**, **AltStore**, **SideStore** ou **TrollStore** (qui re-signent avec ton compte Apple).
4. Le **ZIP tout prêt** est sur le PC : `D:\gta6-ios\GTA6iOSPort-GameData.zip` (ZIP « stocké », ZIP64, sans recompression) ; il peut être régénéré avec :

```powershell
python tools/make_zip.py --src "D:\gta6-ios\pack\GameData" `
  --out "D:\gta6-ios\GTA6iOSPort-GameData.zip"
```

5. **Mode disque externe (recommandé)** : brancher le disque (ou une clé USB-C) contenant `game` sur l'iPhone, ouvrir l'app → **Jeu & fichiers** → **CHOISIR LE DOSSIER DU JEU** → sélectionner le dossier `game` dans **Fichiers**. L'app lit le jeu sur place (**0 octet copié**), affiche les groupes reconnus, puis **VÉRIFIER & SHADERS** → **JOUER MAINTENANT**. Le disque doit rester branché pendant la session ; il n'est jamais modifié.
6. **Mode ZIP (option)** : copier le ZIP dans **Fichiers** (câble / Finder, Apple Devices, AirDrop ou iCloud Drive), le choisir dans l'app, cocher les groupes et **IMPORTER LA SÉLECTION** dans `Documents/GameData` (prévoir le ZIP + les fichiers importés, ~79 Go chacun).

### Ce que contient le ZIP fourni (et le catalogue)

- Le ZIP fourni est le paquet réduit **`iphone`** : 9 fichiers (**79 159 231 008 octets = 73,72 Go Windows / 79,16 Go décimaux**), soit le groupe **Monde & moteur** (8 archives : `levels.rpf`, `data.rpf`, `shaders.rpf`, `textures.rpf`, `common.rpf`, `script.rpf`, `appdata0.rpf`, `pack/core_restofworld001/core_restofworld001.rpf`) + **Audio** (`audio.rpf` reconstruit, 1,91 Go décimaux) + `manifest.json`.
- Le **catalogue embarqué** décrit les **111 fichiers de base** du dossier `game` d'origine (224 Go décimaux), répartis en 11 groupes. Pour le ZIP fourni, seuls Monde & moteur et Audio sont présents ; les autres groupes apparaissent comme « absents de la source ». Si vous fournissez un dossier/ZIP plus complet (par ex. `D:\Games\Grand Theft Auto VI\game`), l'app propose aussi Scénario, Cinématiques, Navigation, Animations, Packs, Décor, Mini-jeux, BVH4 et fichiers Xbox/PC, avec le calcul de place en direct.

---

## Outils PC (dossier de travail `D:\gta6-ios`, source jamais modifiée)

### 1. Analyser (dry-run, ne touche à rien)

```powershell
python tools/pack_game_data.py analyse --root "D:\Games\Grand Theft Auto VI\game"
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

Le dossier livré est `D:\gta6-ios\pack\GameData` (`manifest.json` + 9 archives), soit **73,72 Go Windows / 79,16 Go décimaux** au total. Le `--hardlink` exige que `--out` soit sur le même volume que les sources ; sinon retire-le (copie complète, ~74 Go).

### 5. Générer le ZIP fourni + le catalogue

```powershell
# ZIP « stocké » ZIP64 (levels.rpf > 4 Go), manifest.json en dernier
python tools/make_zip.py --src "D:\gta6-ios\pack\GameData" `
  --out "D:\gta6-ios\GTA6iOSPort-GameData.zip"

# Catalogue embarqué dans l'app (111 fichiers de base, 11 groupes)
python tools/make_catalog.py --root "D:\Games\Grand Theft Auto VI\game" `
  --out "ios\GTA6Port\Resources\game_catalog.json"
```

---

## Contrôles

| Action | Tactile | Manette |
|---|---|---|
| Naviguer dans le launcher | toucher | croix / stick gauche (haut-bas) |
| Sélectionner | toucher | ✕ (PS) / A (Xbox, Switch) |
| Retour / écran précédent | bouton **‹ RETOUR** en haut à gauche | B / ○ / cercle |
| Pause | bouton ⏸ | bouton **Menu** (≡ / ☰) |
| Revenir au menu principal depuis le jeu | Pause → **Quitter vers le menu principal** | Pause → même bouton |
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
  App/                            Point d'entrée SwiftUI, routage par pile (RootView), verrou paysage
  Core/                           AppModel (navigation), GameDataStore (catalogue, source externe lue
                                  sur place, import sélectif ZIP, reprise, SHA-256), GameCatalog,
                                  ZipArchive (flux ZIP64), ShaderForge (compilation Metal + cache binaire),
                                  SettingsStore, DeviceCapabilities
  Input/                          ControllerManager (GCController, familles, glyphes), GameInput
  UI/                             Theme (MenuScaffold + retour), Launcher, Jeu & fichiers, Réglages,
                                  À propos, manette (paysage, sans défilement)
  Game/                           GameView, scène Metal (Shaders.metal, SceneRenderer, TunedMTKView), tactile
ios/GTA6Port/Resources/           game_catalog.json (111 fichiers), iphone_graphics.json, Assets.xcassets
tools/pack_game_data.py           Analyse / plan / apply sûr + manifest.json (+ --audio-rpf, --hardlink, --hash-cache)
tools/rebuild_audio_rpf.py        Reconstruction d'audio.rpf allégé (RPF9 via vicerpf)
tools/make_catalog.py             Génère le catalogue complet des fichiers du jeu pour l'app
tools/make_zip.py                 Crée le ZIP stocké ZIP64 du paquet GameData
tools/make_icon.py                Génère l'icône 1024×1024
reports/                          Rapport d'analyse des données (généré)
docs/                             ARCHITECTURE.md, ROADMAP.md, TESTING.md
```

---

## Boucle d'itération

1. Tu installes l'artifact `GTA6iOSPort-ipa` sur ton iPhone.
2. Tu testes (voir la checklist [`docs/TESTING.md`](docs/TESTING.md)) et tu me remontes : bug, écran, comportement manette, perfs, taille.
3. Je corrige, je pousse sur `main`, GitHub Actions reconstruit, tu reprends le nouvel artifact.

Les fonctionnalités utiles sont conservées d'une itération à l'autre. L'itération 5 (V1.4) fait lire **le jeu complet directement sur un disque externe branché à l'iPhone** : **aucune copie** dans l'app, contrôle de compatibilité (111 fichiers du catalogue), **shaders Metal iPhone**, menus et retour fiables. Le mode ZIP avec import sélectif reste disponible en option.
