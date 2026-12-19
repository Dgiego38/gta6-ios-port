# Feuille de route

Chaque itération se termine par un artifact `.ipa` testable + un compte-rendu de ce qui a changé.

| # | Livrable | Testable sur iPhone |
|---|---|---|
| **1** | Launcher SwiftUI, détection manette + glyphes, contrôles tactiles, vérification `manifest.json`, bootstrap Metal, `pack_game_data.py`, CI `.ipa` | Toute la plateforme + scène Metal interactive |
| **2** | Paysage forcé au lancement, écrans sans défilement façon « gear » GTA V iOS, fin du transfert PC, réglages par puce iPhone + GPU Metal (preset Auto, ProMotion 120 Hz, thermie, MSAA, résolution adaptative), `tools/rebuild_audio_rpf.py` + preset `iphone` **< 100 Go décimaux** (86,91 Go Windows / 93,32 Go décimaux) | App paysage, réglages adaptés à ta puce, paquet `iphone` dans `D:\gta6-ios\pack\GameData` |
| **3** | **Import classique de portage** (V1.2) : au premier lancement l'app demande le **ZIP du jeu** et ouvre le **sélecteur Fichiers**, mémorise le chemin (marque-page security-scoped), `ZipArchive` en flux (stored/deflate, ZIP64, CRC32, reprise) décompresse directement dans `Documents/GameData` avec progression/annulation/reprise ; **« recompilation des shaders pour iPhone »** (`ShaderForge` : bibliothèque Metal on-device, pipelines MSAA 1×/2×/4×, `MTLBinaryArchive` + rapport par puce) ; **UI réparée** (hauteur bornée, largeurs responsives, `minimumScaleFactor`, libellés courts) ; **audio réduit** sans dialogues des piétons (1,91 Go décimaux) → preset `iphone` **73,72 Go Windows / 79,16 Go décimaux** | Flow ZIP complet sur l'iPhone + écrans paysage sans troncature + `D:\gta6-ios\pack\GameData` allégé |
| **4** | Convertisseur mesh/textures → scène Metal réelle d'un quartier, streaming depuis `GameData` | Se déplacer dans un vrai décor importé |
| **5** | Collisions, véhicules, PNJ/trafic pilotés par le preset, HUD de jeu | Boucle de jeu minimale |
| **6** | Missions, sauvegardes, réduction `levels.rpf` (LOD/textures) | Contenu |
| **//** | Mode **Streaming PC** (option) : hôte PC + client vidéo VideoToolbox dans l'app | Jouer au jeu PC sur l'iPhone |

## Points d'attention connus (V1.2)

- **Budget des données** : `under100` (audio d'origine) fait 98,53 Go affichés par Windows mais 105,80 Go décimaux. Le preset **`iphone`** ajoute `audio.rpf` reconstruit **sans radios, musique, dispatch ni dialogues des piétons** : **73,72 Go Windows / 79,16 Go décimaux** une fois décompressé, soit < 100 Go décimaux avec du son (dialogues du joueur, véhicules, ambiances, SFX). `audio.rpf` reconstruit : 1 906 539 008 octets (1,78 Go Windows / 1,91 Go décimaux), 20 archives internes conservées sur 103, 83 retirées. `silent` reste disponible (71,95 Go Windows / 77,25 Go décimaux, sans son) ; `--keep-ped-speech` garde les dialogues des piétons (archive ~16 Go, preset ~93 Go décimaux).
- **`audio.rpf` reconstruit** : archive RPF9 produite par `vicerpf repack --only` → table des matières en clair, signature non conforme à l'original. Elle se charge via un mod loader ou notre runtime iOS, **pas** par `game_scarlett_master.exe` seul. Radios, musique, dispatch et dialogues des piétons sont retirés.
- **« Recompilation des shaders »** : l'étape compile/précompile **sur l'iPhone** les shaders Metal du runtime (pipelines MSAA 1×/2×/4× + cache binaire `MTLBinaryArchive`, rapport par puce). Les shaders **Xbox** (DXIL/SC) de `shaders.rpf` ne sont pas exécutables sur Metal et ne sont pas convertis.
- **Import du ZIP** : le ZIP est lu en flux sans copie préalable, mais il faut de la place pour **le ZIP + les fichiers extraits** pendant l'import (~79 Go chacun). Un ZIP chiffré ou compressé autrement qu'en *stored*/*deflate* est refusé avec un message clair. Le manifeste est extrait en dernier ; une reprise saute les archives déjà complètes.
- **L'`.ipa` est non signé** par conception (`CODE_SIGNING_ALLOWED=NO`) : il faut un outil de sideloading pour l'installer.
- **Pas de transfert PC** : aucun serveur Wi-Fi ni script d'envoi ; le ZIP arrive dans Fichiers par câble, AirDrop ou iCloud Drive.
- **La scène Metal** est un bootstrap (skyline procédurale) : elle valide la chaîne de rendu, le réglage par puce/thermie et les entrées, pas encore les assets du jeu.
- **Paysage** : l'app force le paysage même si le verrou de rotation de l'iPhone est activé ; iOS peut brièvement animer la rotation au tout premier lancement.
