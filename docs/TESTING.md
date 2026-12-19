# Plan de test & boucle d'itération

## A. Installer l'artifact

1. GitHub → **Actions** → **Build iOS IPA** (dernier run vert) → artifact **`GTA6iOSPort-ipa`**.
2. Dézipper : `GTA6iOSPort.ipa` + `build-info.txt` (version **1.2.0**, build **3**).
3. Installer via Sideloadly / AltStore / SideStore / TrollStore (l'`.ipa` est non signé).
4. Aucune demande de réseau local : pas de transfert PC/Wi-Fi.

## B. Checklist V1.2 (à me renvoyer avec ce qui coince)

### Premier lancement & import du ZIP
- [ ] Au **premier lancement**, l'app **demande le ZIP du jeu** et ouvre le **sélecteur Fichiers** iOS (une seule fois par installation).
- [ ] Choisir un ZIP qui n'est pas le paquet du jeu → message clair (ex. « manifest.json absent »), pas de plantage.
- [ ] Choisir le **ZIP du jeu** (`GTA6iOSPort-GameData.zip` ou `GameData` zippé en « stocké ») → l'écran d'import affiche :
  - [ ] `Analyse du ZIP…`, puis `Décompression i/N` avec la barre, les octets écrits / total et le nom du fichier courant ;
  - [ ] la jauge d'octets avance jusqu'à 100 % (prévoir **~79 Go libres** sur l'iPhone, le ZIP n'est pas copié) ;
  - [ ] `Vérification des fichiers…` : statut **PRÊT** ;
  - [ ] `2/2 • Recompilation des shaders pour l'iPhone` : pipelines MSAA 1×/2×/4×, cache binaire écrit, durée ;
  - [ ] **JOUER MAINTENANT**.
- [ ] **Annuler l'import** en cours → état « INTERROMPU » ; relancer l'app puis **Reprendre** (dans ZIP & fichiers) → les archives déjà complètes sont sautées, l'import repart de là où il s'était arrêté.
- [ ] Quitter/réouvrir l'app : le **chemin du ZIP est mémorisé** (nom + taille affichés dans ZIP & fichiers), et **Reprendre l'import** fonctionne sans rechoisir le fichier.
- [ ] **Oublier le chemin** → « Aucun ZIP sélectionné » ; **Choisir le ZIP du jeu** rouvre Fichiers.
- [ ] Une fois installé : **Réimporter** relance l'import du ZIP mémorisé ; **Retirer** efface `Documents/GameData` et le cache de shaders (retour « NON INSTALLÉ »).

### Paysage & ergonomie (corrigé en V1.2)
- [ ] **Verrou de rotation activé** sur l'iPhone : l'app se lance quand même en **paysage** (tous les écrans).
- [ ] Aucun écran ne défile et **rien n'est coupé** : Launcher, ZIP & fichiers, Réglages, À propos, Pause tiennent entièrement à l'écran.
- [ ] Launcher : pas de titre tronqué ; **INSTALLER LE JEU** / **JOUER** entièrement visible ; pastilles `iOS PORT`, version, état, preset, manette lisibles ; menu à droite (ZIP & fichiers / Réglages / À propos + engrenage) non tronqué.
- [ ] Réglages : barre latérale (Graphismes / Tactile / Manette / HUD & retours) + panneau détaillé ; **toutes les tuiles** de la puce/mémoire et des presets sont lisibles, sans « Maximu m » ni tuile comprimée.
- [ ] ZIP & fichiers : cartes source / installation / archives et boutons entièrement visibles (rien sous le bord de l'écran).
- [ ] Rotation / inclinaison : l'app reste en paysage dans les deux sens horizontaux.

### Puce, Metal & thermie
- [ ] Réglages → Graphismes : la puce détectée (ex. A17 Pro), la famille GPU Metal, la RAM, 60/120 Hz, la thermie et la mémoire libre s'affichent.
- [ ] Le preset par défaut est **Auto (puce)** et pointe le preset conseillé pour ton iPhone.
- [ ] Choisir un preset manuel change immédiatement le HUD en jeu (rendu %, MSAA, cible FPS).
- [ ] Sur iPhone ProMotion : cible 120 FPS en preset Qualité/Maximum quand l'iPhone est froid.
- [ ] En jeu, si l'iPhone chauffe : cible 30 FPS, rendu réduit, MSAA désactivé (HUD thermie).
- [ ] Mode économie d'énergie : cible plafonnée à 30 FPS.

### Launcher & manettes
- [ ] **Sans fichiers** : toucher **INSTALLER LE JEU** ouvre directement le sélecteur Fichiers (ou l'écran de progression si un import tourne).
- [ ] **Manette** Bluetooth/USB-C : nom + famille (PlayStation / Xbox / Nintendo / MFi) + batterie dans la carte MANETTE ; croix/stick haut-bas déplace la sélection, bouton de validation (✕ / A / …), bouton Menu ouvre ZIP & fichiers.
- [ ] Glyphes dynamiques corrects (✕○□△ / A B X Y / …) sur le launcher, la pause et les hints.

### ZIP & fichiers du jeu (état)
- [ ] Carte source : nom du ZIP, taille, état du chemin mémorisé, boutons Choisir / Reprendre / Oublier.
- [ ] Carte Installation : barre d'octets, pourcentage, ligne **Shaders iPhone** (puce, pipelines, durée ou « à recompiler »).
- [ ] **Vérifier** → instantané ; **SHA-256** → progression puis OK (ou fichier fautif nommé) ; panneau Archives : 9 archives avec taille et présence.

### Jeu (bootstrap Metal)
- [ ] Avec les fichiers vérifiés (**PRÊT**), **JOUER** ouvre la scène Metal (skyline néon, route, soleil).
- [ ] Sticks tactiles : gauche = déplacement, droit = caméra ; boutons A (accélérer), B (freiner), X (palette).
- [ ] Manette : mêmes contrôles + bouton Menu = pause. Glyphes conformes au constructeur.
- [ ] HUD : FPS, cible, triangles, preset, rendu %, MSAA, thermie, mémoire libre, palette ; bouton pause masque/affiche les contrôles tactiles.

### Diagnostic à joindre en cas de bug
- Modèle d'iPhone + version iOS (À PROPOS → Appareil & puce Metal).
- Manette exacte (nom affiché dans la carte MANETTE + vendorName lisible dans À PROPOS → Sonder les manettes).
- Ce que tu faisais, ce que tu attendais, ce qui s'est passé (capture d'écran bienvenue).
- Si l'app plante : Réglages iPhone → Confidentialité et sécurité → Analyses et améliorations → données d'analyse → chercher `GTA6Port`.

## C. Côté PC : construire et vérifier le paquet `iphone`

```powershell
# 1. Audio réduit (une fois) : ~1,91 Go décimaux, rapport audio_lite.rpf.report.json
python tools/rebuild_audio_rpf.py --vicerpf C:\tools\vicerpf.exe --names C:\tools\names.txt `
  --game-root "D:\Games\Grand Theft Auto VI\game" `
  --audio "D:\gta6-ios\modified\audio.rpf" `
  --work "D:\gta6-ios\work_audio2" `
  --out "D:\gta6-ios\modified\audio_lite.rpf"

# 2. Simulation, aucune écriture (doit afficher < 100 Go décimaux)
python tools/pack_game_data.py plan --preset iphone --audio-rpf "D:\gta6-ios\modified\audio_lite.rpf"

# 3. Construction réelle dans D:\gta6-ios (liens physiques, pas de zip)
python tools/pack_game_data.py apply --preset iphone --target-gb 100 `
  --audio-rpf "D:\gta6-ios\modified\audio_lite.rpf" --out "D:\gta6-ios\pack" `
  --hardlink --no-zip --hash-cache "D:\gta6-ios\pack\GameData\manifest.json" --yes
```

Le dossier prêt à zipper est `D:\gta6-ios\pack\GameData` (`manifest.json` + 9 archives, **73,72 Go Windows / 79,16 Go décimaux**). Le re-pack est tracé par `D:\gta6-ios\modified\audio_lite.rpf` + `.report.json` (packs retirés : radios, musique, dispatch, dialogues des piétons `Core.Speech.Ped`).

Pour l'iPhone : zipper `GameData` en compression **stockée** (`apply ... --zip`) ou via un outil ZIP, puis copier le ZIP dans l'app **Fichiers** (câble, AirDrop ou iCloud Drive). Au premier lancement, GTA6 Port ouvre Fichiers et lit le ZIP en flux.
