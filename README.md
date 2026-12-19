# GTA6 iOS Port

Portage iOS non officiel (SwiftUI + Metal) de GTA VI, construit et empaqueté automatiquement en `.ipa` par GitHub Actions (`macos-latest`).

> Projet de fan, non affilié à Rockstar Games / Take-Two. Aucun fichier du jeu n'est distribué dans le dépôt : tu fournis tes propres données.

---

## Ce que fait la V1 (testable sur ton iPhone)

| Bloc | État V1 |
|---|---|
| **Launcher SwiftUI** | Écran d'accueil néon, navigation **tactile** et **manette** complète |
| **Manettes (`GameController.framework`)** | Détection auto **PlayStation (DualSense/DualShock) / Xbox / Nintendo / MFi**, glyphes dynamiques (✕ ○ □ △ / A B X Y / …) dans le launcher, l'overlay tactile et les hints en jeu |
| **Contrôles tactiles** | 2 sticks virtuels, croix de boutons, gâchettes, opacité réglable, affichables/masquables (bouton ou pause) |
| **« Jouer »** | Vérifie les fichiers dans `Documents/GameData` ; s'ils manquent, ouvre l'écran **« Fichiers du jeu requis »** avec les étapes d'import |
| **Transfert PC → iPhone** | Serveur HTTP Wi-Fi intégré (page web d'upload + script `tools/send_to_device.py` avec reprise) ; alternatives iTunes/Finder/AirDrop |
| **Intégrité** | `manifest.json` (présence + taille instantanées, SHA-256 complet à la demande) |
| **Moteur** | Bootstrap **Metal** : scène 3D « Vice City au crépuscule » pilotée par les sticks/boutons (FPS, triangles, palettes, preset graphique à chaud) |
| **Réglages** | 5 presets graphiques iPhone (`iphone_graphics.json`), HUD, haptique, sensibilité, inversion Y |
| **Données de jeu** | `tools/pack_game_data.py` : analyse, plan, réduction sûre (source jamais modifiée), manifeste |
| **CI** | `.github/workflows/build-ios.yml` → artifact **`GTA6iOSPort-ipa`** à chaque push |

### Ce que la V1 n'est pas (encore)

Le paquet de données que tu as sur PC est une build **Xbox Series** : `game_scarlett_master.exe`, `gameos.xvd`, DLL DirectX, archives `.rpf` propriétaires (RAGE). Ce binaire ne peut pas s'exécuter sur iOS tel quel. La V1 livre donc toute la plateforme autour (launcher, entrées, fichiers, transfert, vérification, rendu Metal) et itère ensuite sur le runtime lui-même. Le plan détaillé, étape par étape avec un livrable testable à chaque fois, est dans [`docs/ROADMAP.md`](docs/ROADMAP.md) et [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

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
| `under100` | **98,5 Go Windows** (105,8 Go décimaux) | monde libre + audio + base, sans scénario/cinématiques/navmesh/animations |
| `silent` | **72 Go Windows** (77,3 Go décimaux) | monde + base, **sans son** — passe < 100 Go décimaux |

```powershell
# Simulation sans écriture
python tools/pack_game_data.py plan --preset under100 --target-gb 100

# Construction réelle (copie vérifiée + manifest.json + zip)
python tools/pack_game_data.py apply --preset under100 --target-gb 100 --out "D:\gta6_pack" --yes
```

> **À savoir** : `levels.rpf` + `audio.rpf` + la base pèsent 105,8 Go décimaux à eux seuls. Pour garder le son **et** passer sous 100 Go décimaux, il faut re-packer `audio.rpf` (garder l'anglais, retirer les autres langues) — c'est l'étape « re-pack RPF » de l'itération 2. En attendant, `under100` passe sous les 100 Go affichés par Windows.

### 3. Envoyer sur l'iPhone

- Sur l'iPhone : **FICHIERS DU JEU → Démarrer le transfert Wi-Fi** (même Wi-Fi que le PC).
- Sur le PC :

```powershell
python tools/send_to_device.py --host 192.168.1.42:8080 --dir "D:\gta6_pack\GameData"
```

(ou ouvre `http://192.168.1.42:8080` dans le navigateur du PC et dépose le dossier `GameData`).
Alternative sans Wi-Fi : partage de fichiers iTunes/Finder (l'app expose ses Documents) ou AirDrop du dossier `GameData`.
Puis **Vérifier** dans l'app : le statut passe à **PRÊT**.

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
ios/project.yml                   Définition du projet Xcode (XcodeGen)
ios/GTA6Port/Sources/
  App/                            Point d'entrée SwiftUI, routage
  Core/                           AppModel, GameDataStore (manifeste/SHA-256), SettingsStore, presets
  Input/                          ControllerManager (GCController, familles, glyphes), GameInput
  UI/                             Theme, Launcher, Fichiers du jeu, Réglages, À propos
  Transfer/                       Serveur HTTP Wi-Fi (NWListener) + page d'upload
  Game/                           GameView, scène Metal (Shaders.metal, SceneRenderer), contrôles tactiles
ios/GTA6Port/Resources/           iphone_graphics.json, Assets.xcassets (icône)
tools/pack_game_data.py           Analyse / plan / apply sûr + manifest.json + zip
tools/send_to_device.py           Envoi Wi-Fi vers l'iPhone (reprise)
tools/make_icon.py                Génère l'icône 1024×1024
reports/                          Rapport d'analyse des données (généré)
docs/                             ARCHITECTURE.md, ROADMAP.md, TESTING.md
```

---

## Boucle d'itération

1. Tu installes l'artifact `GTA6iOSPort-ipa` sur ton iPhone.
2. Tu testes (voir la checklist [`docs/TESTING.md`](docs/TESTING.md)) et tu me remontes : bug, écran, comportement manette, perfs, taille.
3. Je corrige, je pousse sur `main`, GitHub Actions reconstruit, tu reprends le nouvel artifact.

Aucune fonctionnalité acquise n'est retirée entre deux itérations.
