# Feuille de route

Chaque itération se termine par un artifact `.ipa` testable + un compte-rendu de ce qui a changé.

| # | Livrable | Testable sur iPhone |
|---|---|---|
| **1** | Launcher SwiftUI, détection manette + glyphes, contrôles tactiles, vérification `manifest.json`, bootstrap Metal, `pack_game_data.py`, CI `.ipa` (le serveur Wi-Fi de transfert PC a été retiré en itération 2) | Toute la plateforme + scène Metal interactive |
| **2** | Paysage forcé au lancement (même verrou de rotation activé), écrans sans défilement façon « gear » GTA V iOS, suppression du transfert PC, réglages par puce iPhone + GPU Metal (preset Auto, ProMotion 120 Hz, thermie, MSAA, résolution adaptative), `tools/rebuild_audio_rpf.py` + preset `iphone` **< 100 Go décimaux une fois décompressé** (86,91 Go Windows / 93,32 Go décimaux) | App paysage, réglages adaptés à ta puce, paquet `iphone` dans `D:\gta6-ios\pack\GameData` |
| **3** | Convertisseur mesh/textures → scène Metal réelle d'un quartier, streaming depuis `GameData` | Se déplacer dans un vrai décor importé |
| **4** | Collisions, véhicules, PNJ/trafic pilotés par le preset, HUD de jeu | Boucle de jeu minimale |
| **5** | Missions, sauvegardes, réduction `levels.rpf` (LOD/textures) | Contenu |
| **//** | Mode **Streaming PC** (option) : hôte PC + client vidéo VideoToolbox dans l'app | Jouer au jeu PC sur l'iPhone |

## Points d'attention connus (V2)

- **Budget des données** : `under100` (audio d'origine) fait 98,53 Go affichés par Windows mais 105,80 Go décimaux. Le preset **`iphone`** ajoute `audio.rpf` reconstruit sans radios, musique ni dispatch : ~87 Go Windows / **93,32 Go décimaux une fois décompressé**, soit < 100 Go décimaux avec du son (dialogues, véhicules, ambiances, SFX). `audio.rpf` reconstruit : 16 066 034 176 octets (14,96 Go Windows / 16,07 Go décimaux), 21 archives internes conservées sur 103, 82 retirées. `silent` reste disponible (71,95 Go Windows / 77,25 Go décimaux, sans son).
- **`audio.rpf` reconstruit** : archive RPF9 produite par `vicerpf repack --only` → table des matières en clair, signature non conforme à l'original. Elle se charge via un mod loader ou notre runtime iOS, **pas** par `game_scarlett_master.exe` seul. Les radios, la musique et la dispatch (police/hélico) sont retirées.
- **L'`.ipa` est non signé** par conception (`CODE_SIGNING_ALLOWED=NO`) : il faut un outil de sideloading pour l'installer.
- **Pas de transfert PC** : plus de serveur Wi-Fi ni de script d'envoi ; copie locale par Finder / Apple Devices / AirDrop / Fichiers dans `Documents/GameData`.
- **La scène Metal** est un bootstrap (skyline procédurale) : elle valide la chaîne de rendu, le réglage par puce/thermie et les entrées, pas encore les assets du jeu.
- **Paysage** : l'app force le paysage même si le verrou de rotation de l'iPhone est activé ; iOS peut brièvement animer la rotation au tout premier lancement.
