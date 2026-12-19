# Plan de test & boucle d'itération

## A. Installer l'artifact

1. GitHub → **Actions** → **Build iOS IPA** (dernier run vert) → artifact **`GTA6iOSPort-ipa`**.
2. Dézipper : `GTA6iOSPort.ipa` + `build-info.txt` (version **1.4.0**, build **5**).
3. Installer via Sideloadly / AltStore / SideStore / TrollStore (l'`.ipa` est non signé).
4. Aucune demande de réseau local : pas de transfert PC/Wi-Fi.

## B. Checklist V1.4 (à me renvoyer avec ce qui coince)

### Disque externe (mode principal)
- [ ] Brancher un disque/SSD/clé **USB-C** contenant le dossier `game` du jeu sur l'iPhone ; il apparaît dans **Fichiers**.
- [ ] App → **Jeu & fichiers** → **CHOISIR LE DOSSIER DU JEU** → sélectionner `game` (ou son parent) → badge **SUR PLACE**, nombre de fichiers reconnus et taille.
- [ ] L'écran **Compatibilité & shaders** affiche **LECTURE DIRECTE**, le disque libre, la sélection ; **aucune** demande d'espace pour une copie.
- [ ] **VÉRIFIER & SHADERS** : étapes **Contrôle → Shaders → Prêt**, puis rapport shaders (puce, pipelines, cache).
- [ ] **JOUER MAINTENANT** ouvre la scène ; l'app ne crée **aucun** fichier de jeu dans `Documents/GameData`.
- [ ] Quitter/rouvrir l'app : le disque est retrouvé (marque-page) ; s'il est débranché, message clair et proposition de rechoisir le dossier.
- [ ] Débrancher le disque puis **Vérifier** : état **INCOMPLET** / message, pas de plantage.
- [ ] **Oublier** efface le chemin mémorisé (le disque n'est jamais modifié).

### Fichiers prêts (PC → iPhone, mode ZIP optionnel)
- [ ] Sur le PC : `D:\gta6-ios\GTA6iOSPort-GameData.zip` existe (ZIP « stocké » ZIP64, ~79 Go décimaux) — plus besoin de zipper `pack\GameData` soi-même.
- [ ] Copier ce ZIP dans **Fichiers** sur l'iPhone (câble / Finder, Apple Devices, AirDrop ou iCloud Drive).

### Premier lancement & source
- [ ] Au **premier lancement**, l'app ouvre l'écran **Jeu & fichiers** et le **sélecteur Fichiers** iOS (une seule fois par installation).
- [ ] Choisir un fichier qui n'est pas le jeu (ex. une image) : message clair « Aucun fichier du jeu reconnu… », pas de plantage ; on peut réessayer avec **Choisir un ZIP ou un dossier**.
- [ ] Choisir **`GTA6iOSPort-GameData.zip`** : l'écran affiche la source (ZIP, nom, `9 fichiers du jeu reconnus`, taille), la grille des groupes avec **Monde & moteur** (verrouillé, 8 fichiers) et **Audio** cochés, les autres groupes grisés « absent de la source ».
- [ ] Choisir un **dossier** du jeu (si disponible dans Fichiers, par ex. via un dossier déposé sur l'iPhone) : même identification, badge **DOSSIER**, et import par copie en flux.
- [ ] **Oublier** efface la source mémorisée ; **Changer de source** rouvre Fichiers.
- [ ] Quitter / rouvrir l'app : la source et la sélection sont **retrouvées** automatiquement (marque-page security-scoped).

### Ce qu'on garde + place libre
- [ ] Carte **Place & import** : espace **libre** de l'iPhone, taille de la **sélection**, jauge, statut **ÇA TIENT** / **PLACE INSUFFISANTE**.
- [ ] Décocher/cocher **Audio** met à jour la taille et la jauge instantanément ; **Monde & moteur** ne peut pas être décoché.
- [ ] Boutons **Essentiels** (Monde + Audio) et **Tout** (tout ce qui est présent dans la source).
- [ ] Si la sélection dépasse la place libre : statut **PLACE INSUFFISANTE**, bouton d'import grisé, phrase indiquant combien il manque.
- [ ] **IMPORTER LA SÉLECTION** démarre l'import (uniquement les fichiers cochés).

### Import, annulation, reprise
- [ ] Écran de progression : étapes **Fichiers → Manifeste → Shaders → Prêt**, pourcentage, octets écrits / total, fichier courant (prévoir **~79 Go libres** sur l'iPhone, le ZIP n'est pas copié).
- [ ] **Annuler l'import** en cours → état **INTERROMPU** ; **REPRENDRE L'IMPORT** repart sans réécrire les archives déjà complètes.
- [ ] Pendant l'import, **Retour** est possible (l'import continue en arrière-plan) ; le launcher affiche la barre de progression ; **JEU & FICHIERS** rouvre la progression.
- [ ] Étapes finales : `Vérification des fichiers…` (manifeste + taille) → **PRÊT** ; `Recompilation des shaders pour l'iPhone` (pipelines MSAA 1×/2×/4×, cache binaire, durée) → **TERMINÉ**.
- [ ] Bouton **JOUER MAINTENANT** → lance la scène Metal.
- [ ] Après import : **Vérifier** (instantané), **SHA-256** (progression, puis OK), **Retirer** (efface `Documents/GameData` + cache shaders, retour NON INSTALLÉ).

### Menus, navigation & retour (refaits en V1.3)
- [ ] Tous les écrans (Launcher, Jeu & fichiers, Réglages, À propos) ont un bouton **‹ MENU PRINCIPAL** / **‹ RETOUR** en haut à gauche, toujours visible.
- [ ] Depuis **Jeu & fichiers**, **Réglages** ou **À propos** : le bouton retour ramène au menu principal **sans quitter l'app**.
- [ ] En jeu : bouton ⏸ ou bouton **Menu** de la manette → Pause → **Quitter vers le menu principal** revient au launcher sans quitter l'app ; relancer **JOUER** remarche.
- [ ] En jeu : Pause → **Réglages** ouvre les réglages ; **‹ RETOUR À LA PAUSE** revient sur la pause du jeu (session conservée).
- [ ] Manette : **B / ○ / Échap** ferme aussi les écrans (retour) et la pause ; croix/stick haut-bas + validation naviguent dans le launcher.
- [ ] Aucun écran ne défile et rien n'est coupé : titres, pastilles, tuiles, boutons entièrement lisibles en paysage (verrou de rotation activé compris).

### Puce, Metal & thermie
- [ ] Réglages → Graphismes : puce détectée (ex. A17 Pro), famille GPU Metal, RAM, 60/120 Hz, thermie et mémoire libre s'affichent ; preset **Auto (puce)** coché.
- [ ] Choisir un preset manuel change immédiatement le HUD en jeu (rendu %, MSAA, cible FPS).
- [ ] Sur iPhone ProMotion : cible 120 FPS en preset Qualité/Maximum quand l'iPhone est froid.
- [ ] En jeu, si l'iPhone chauffe : cible 30 FPS, rendu réduit, MSAA désactivé (HUD thermie). Économie d'énergie : plafond 30 FPS.

### Launcher & manettes
- [ ] Launcher : **GTA VI**, état (NON INSTALLÉ / PRÊT / …), bouton principal **IMPORTER LE JEU** ou **JOUER**, menu **JEU & FICHIERS / RÉGLAGES / À PROPOS & DIAGNOSTIC**, carte manette compacte, hints en pied.
- [ ] Avec les fichiers prêts, **JOUER** ouvre directement la scène ; sinon il ouvre **Jeu & fichiers**.
- [ ] Manette Bluetooth/USB-C : nom + famille (PlayStation / Xbox / Nintendo / MFi) + batterie ; glyphes dynamiques corrects sur le launcher, la pause et les hints.

### Jeu (bootstrap Metal)
- [ ] Avec les fichiers vérifiés (**PRÊT**), **JOUER** ouvre la scène Metal (skyline néon, route, soleil).
- [ ] Sticks tactiles : gauche = déplacement, droit = caméra ; boutons A (accélérer), B (freiner), X (palette). Manette : mêmes contrôles + bouton Menu = pause.
- [ ] HUD : FPS, cible, triangles, preset, rendu %, MSAA, thermie, mémoire libre, palette ; bouton pause masque/affiche les contrôles tactiles.

### Diagnostic à joindre en cas de bug
- Modèle d'iPhone + version iOS (À PROPOS → Appareil & puce Metal).
- Manette exacte (nom affiché dans la carte MANETTE + vendorName lisible dans À PROPOS → Sonder les manettes).
- Ce que tu faisais, ce que tu attendais, ce qui s'est passé (capture d'écran bienvenue).
- Si l'app plante : Réglages iPhone → Confidentialité et sécurité → Analyses et améliorations → données d'analyse → chercher `GTA6Port`.

## C. Côté PC : reconstruire le paquet, le ZIP et le catalogue

```powershell
# 1. Audio réduit (déjà fait) : 1 906 539 008 octets, rapport audio_lite.rpf.report.json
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

# 4. ZIP stocké ZIP64 fourni à l'utilisateur
python tools/make_zip.py --src "D:\gta6-ios\pack\GameData" `
  --out "D:\gta6-ios\GTA6iOSPort-GameData.zip"

# 5. Catalogue complet embarqué dans l'app (111 fichiers, 11 groupes)
python tools/make_catalog.py --root "D:\Games\Grand Theft Auto VI\game" `
  --out "ios\GTA6Port\Resources\game_catalog.json"
```

Le dossier `D:\gta6-ios\pack\GameData` contient `manifest.json` + 9 archives, **73,72 Go Windows / 79,16 Go décimaux**. Le re-pack est tracé par `D:\gta6-ios\modified\audio_lite.rpf` + `.report.json` (packs retirés : radios, musique, dispatch, dialogues des piétons `Core.Speech.Ped`).
