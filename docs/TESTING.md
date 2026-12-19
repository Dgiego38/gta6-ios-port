# Plan de test & boucle d'itération

## A. Installer l'artifact

1. GitHub → **Actions** → **Build iOS IPA** (dernier run vert) → artifact **`GTA6iOSPort-ipa`**.
2. Dézipper : `GTA6iOSPort.ipa` + `build-info.txt`.
3. Installer via Sideloadly / AltStore / SideStore / TrollStore (l'`.ipa` est non signé).
4. Aucune demande de réseau local : le transfert Wi-Fi PC a été retiré.

## B. Checklist V2 (à me renvoyer avec ce qui coince)

### Paysage & ergonomie
- [ ] **Verrou de rotation activé** sur l'iPhone : l'app se lance quand même en **paysage** (tous les écrans).
- [ ] Aucun écran ne défile : Launcher, Fichiers du jeu, Réglages, À propos, Pause tiennent entièrement à l'écran.
- [ ] Launcher : logo + **JOUER** à gauche, menu (Fichiers / Réglages / À propos + engrenage) + carte manette à droite.
- [ ] Réglages : barre latérale (Graphismes / Tactile / Manette / HUD & retours) + panneau détaillé façon « gear ».
- [ ] Rotation / inclinaison : l'app reste en paysage dans les deux sens horizontaux.

### Puce, Metal & thermie
- [ ] Réglages → Graphismes : la puce détectée (ex. A17 Pro), la famille GPU Metal, la RAM, 60/120 Hz, la thermie et la mémoire libre s'affichent.
- [ ] Le preset par défaut est **Auto (puce)** et pointe le preset conseillé pour ton iPhone.
- [ ] Choisir un preset manuel (Secours → Maximum) change immédiatement le HUD en jeu (rendu %, MSAA, cible FPS).
- [ ] Sur iPhone ProMotion (13 Pro/14 Pro/15 Pro/16 Pro) : cible 120 FPS en preset Qualité/Maximum quand l'iPhone est froid.
- [ ] En jeu, si l'iPhone chauffe : la cible passe à 30 FPS, le rendu réduit, MSAA désactivé (HUD thermie).
- [ ] Mode économie d'énergie : cible plafonnée à 30 FPS.

### Launcher & manettes
- [ ] Sans fichiers du jeu : toucher **JOUER** ouvre **« FICHIERS DU JEU REQUIS »** (étapes d'import Finder / Apple Devices / Fichiers, plus aucune mention de Wi-Fi).
- [ ] **Manette** Bluetooth/USB-C : nom + famille (PlayStation / Xbox / Nintendo / MFi) + batterie dans la carte MANETTE ; croix/stick haut-bas déplace la sélection, bouton de validation (✕ / A / …) active l'élément, bouton Menu ouvre les fichiers.
- [ ] Glyphes dynamiques corrects (✕○□△ / A B X Y / …) sur le launcher, la pause et les hints.

### Fichiers du jeu (import local)
- [ ] **FICHIERS DU JEU** : état, barre de progression, boutons Vérifier / SHA-256 complet / Importer manifest.json / Retirer le manifeste, liste compacte des archives.
- [ ] Copier `D:\gta6-ios\pack\GameData` sur l'iPhone (Finder → Fichiers → GTA6 Port, Apple Devices, AirDrop ou app Fichiers) puis **Vérifier** → statut **PRÊT**.
- [ ] **SHA-256 complet** : progression puis OK (ou fichier fautif nommé).

### Jeu (bootstrap Metal)
- [ ] Avec les fichiers vérifiés, **JOUER** ouvre la scène Metal (skyline néon, route, soleil).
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
# 1. Audio réduit (une fois) : ~15 Go, rapport audio.rpf.report.json
python tools/rebuild_audio_rpf.py --vicerpf C:\tools\vicerpf.exe --names C:\tools\names.txt `
  --game-root "D:\Games\Grand Theft Auto VI\game" --work "D:\gta6-ios\work" `
  --out "D:\gta6-ios\modified\audio.rpf"

# 2. Simulation, aucune écriture (doit afficher < 100 Go décimaux)
python tools/pack_game_data.py plan --preset iphone --audio-rpf "D:\gta6-ios\modified\audio.rpf"

# 3. Construction réelle dans D:\gta6-ios (liens physiques, pas de zip)
python tools/pack_game_data.py apply --preset iphone --target-gb 100 `
  --audio-rpf "D:\gta6-ios\modified\audio.rpf" --out "D:\gta6-ios\pack" `
  --hardlink --no-zip --yes
```

Le dossier à copier sur l'iPhone est `D:\gta6-ios\pack\GameData` (il contient `manifest.json` + les 9 archives). Le dossier `D:\gta6-ios\modified\audio.rpf` + `.report.json` garde la trace du re-pack (packs retirés : radios, musique, dispatch).
