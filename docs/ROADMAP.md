# Feuille de route

Chaque itération se termine par un artifact `.ipa` testable + un compte-rendu de ce qui a changé.

| # | Livrable | Testable sur iPhone |
|---|---|---|
| **1** | Launcher SwiftUI, détection manette + glyphes, contrôles tactiles, vérification `manifest.json`, serveur de transfert Wi-Fi, bootstrap Metal, `pack_game_data.py`, CI `.ipa` | Toute la plateforme + scène Metal interactive |
| **2** | `tools/rpf_tool.py` (info / list / extract, lecture seule) + re-pack ciblé `audio.rpf` (EN) / `movies.rpf` / `levels.rpf` (LOD) → **< 100 Go décimaux avec son** | Paquet sous 100 Go décimaux, manifeste mis à jour, vérification SHA-256 |
| **3** | Convertisseur mesh/textures → scène Metal réelle d'un quartier, streaming depuis `GameData` | Se déplacer dans un vrai décor importé |
| **4** | Collisions, véhicules, PNJ/trafic pilotés par le preset, HUD de jeu | Boucle de jeu minimale |
| **5** | Missions, sauvegardes, réglages fins par modèle d'iPhone | Contenu |
| **//** | Mode **Streaming PC** (option) : hôte PC + client vidéo VideoToolbox dans l'app | Jouer au jeu PC sur l'iPhone |

## Points d'attention connus (V1)

- `under100` fait 98,53 Go affichés par Windows mais 105,80 Go décimaux : le passage strict sous 100 Go décimaux **avec son** dépend du re-pack `audio.rpf` (itération 2). Le preset `silent` passe déjà sous 100 Go décimaux (77,25 Go) mais retire le son.
- L'`.ipa` est non signé par conception (`CODE_SIGNING_ALLOWED=NO`) : il faut un outil de sideloading pour l'installer.
- Le serveur Wi-Fi n'implémente pas la reprise octet par octet au milieu d'un fichier : `send_to_device.py` reprend au fichier suivant (les fichiers déjà envoyés sont mémorisés dans `.send_state.json`).
- La scène Metal V1 est un bootstrap (skyline procédurale) : elle valide la chaîne de rendu et les entrées, pas encore les assets du jeu.
