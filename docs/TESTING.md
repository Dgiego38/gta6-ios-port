# Plan de test & boucle d'itération

## A. Installer l'artifact

1. GitHub → **Actions** → **Build iOS IPA** (dernier run vert) → artifact **`GTA6iOSPort-ipa`**.
2. Dézipper : `GTA6iOSPort.ipa` + `build-info.txt`.
3. Installer via Sideloadly / AltStore / SideStore / TrollStore (l'`.ipa` est non signé).
4. Premier lancement : accepter le réseau local si iOS le demande (serveur Wi-Fi).

## B. Checklist V1 (à me renvoyer avec ce qui coince)

### Launcher
- [ ] L'écran d'accueil s'affiche (logo **GTA VI**, boutons JOUER / FICHIERS DU JEU / RÉGLAGES / À PROPOS).
- [ ] Sans fichiers du jeu : toucher **JOUER** ouvre l'écran **« FICHIERS DU JEU REQUIS »** (étapes 1 à 4).
- [ ] Navigation tactile dans les feuilles (fermeture, retour).
- [ ] **Manette** : brancher en Bluetooth/USB-C →
  - [ ] la carte MANETTE affiche le nom + la famille (PlayStation / Xbox / Nintendo / MFi) + batterie ;
  - [ ] croix/stick haut-bas déplace la sélection, bouton de validation (**✕** / **A** / …) active l'élément ;
  - [ ] le bouton Menu ouvre les fichiers.

### Presets & réglages
- [ ] Les 5 presets s'affichent (Secours, Performance, Équilibré, Qualité, Maximum) avec leurs valeurs.
- [ ] Changer de preset est conservé après fermeture de l'app.
- [ ] Basculer « boutons tactiles », opacité, HUD, haptique, inversion Y → effet immédiat.

### Transfert des fichiers
- [ ] **FICHIERS DU JEU → Démarrer le transfert Wi-Fi** affiche `http://<IP>:8080`.
- [ ] Le PC (même Wi-Fi) ouvre cette adresse dans Chrome/Edge : page « Transfert » visible.
- [ ] `python tools/send_to_device.py --host <IP>:8080 --dir <dossier>` : progression, puis ✓.
- [ ] **Vérifier** → statut et barre de progression cohérents ; fichiers listés avec ✓ / ⚠ / ○.
- [ ] **SHA-256 complet** : progression puis OK (ou fichier fautif nommé).
- [ ] Coupure Wi-Fi pendant un envoi : relancer la commande reprend là où elle s'était arrêtée.

### Jeu (bootstrap Metal)
- [ ] Avec les fichiers vérifiés, **JOUER** ouvre la scène Metal (skyline néon, route, soleil).
- [ ] Sticks tactiles : gauche = déplacement, droit = caméra ; boutons A (accélérer), B (freiner), X (palette).
- [ ] Manette : mêmes contrôles + bouton Menu = pause. Les glyphes du bas correspondent au constructeur.
- [ ] HUD : FPS, triangles, preset, chrono ; le bouton pause masque/affiche les contrôles tactiles.
- [ ] L'app ne chauffe pas anormalement / ne plante pas après 5 minutes.

### Diagnostic à joindre en cas de bug
- Modèle d'iPhone + version iOS (À PROPOS → Appareil).
- Manette exacte (nom affiché dans la carte MANETTE + vendorname lisible dans À PROPOS → Sonder les manettes).
- Ce que tu faisais, ce que tu attendais, ce qui s'est passé (capture d'écran bienvenue).
- Si l'app plante : Réglages iPhone → Confidentialité et sécurité → Analyses et améliorations → données d'analyse → chercher `GTA6Port`.

## C. Côté PC : vérifier le paquet avant transfert

```powershell
# Simulation, aucune écriture
python tools/pack_game_data.py plan --preset under100 --target-gb 100

# Construction
python tools/pack_game_data.py apply --preset under100 --target-gb 100 --out "D:\gta6_pack" --yes

# Contrôle du zip produit
python tools/pack_game_data.py plan --preset under100 --target-gb 100 --root "D:\gta6_pack\GameData"
```

Le dossier envoyé sur l'iPhone est `D:\gta6_pack\GameData` (il contient `manifest.json` + les archives conservées).
