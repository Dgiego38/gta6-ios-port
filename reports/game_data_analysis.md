# Rapport d'analyse — données GTA VI

- Racine : `D:\Games\Grand Theft Auto VI\game`
- Généré : 2026-12-19T13:03:17+00:00
- Total : **111 fichiers / 208.62 Go** (224,001,119,918 octets)

## Sélection

- Preset : **iphone** — Cible iPhone < 100 Go décimaux : monde libre (niveaux, data, shaders, textures, scripts) + audio.rpf reconstruit sans radios, musique, dispatch ni dialogues des piétons (dialogues du joueur, véhicules, ambiances et SFX conservés). Nécessite --audio-rpf (produit par tools/rebuild_audio_rpf.py). ~73,7 Go Windows / ~79,2 Go décimaux. Sans scénario ni cinématiques.
- Conservé : 9 fichiers / **73.72 Go** (79.16 Go décimaux)
- Retiré : 103 fichiers / 136.67 Go
- Cible < 100.0 Go décimaux : **OUI**

- Audio reconstruit : `audio.rpf` **1.78 Go Windows** (1.91 Go décimaux) — 20 archives internes conservées, 1 retirées (radios, musique, dispatch, dialogues des piétons).
  Source : `D:\gta6-ios\modified\audio_lite.rpf` — table des matières en clair, signature non conforme (runtime / mod loader requis).

### Plancher (hors son)

Sans toucher aux archives `.rpf`, le minimum jouable est **71.95 Go affichés par Windows** (77.25 Go décimaux) : `levels.rpf` + `data.rpf` + `shaders.rpf` + `textures.rpf` + `common.rpf` + `script.rpf`. Avec l'`audio.rpf` d'origine en plus, on remonte à **98,53 Go Windows / 105,80 Go décimaux**, au-dessus de la barre des 100 Go décimaux. Avec `audio.rpf` reconstruit (sans radios/musique/dispatch/dialogues des piétons), le preset `iphone` tient sous 100 Go décimaux (~79 Go décimaux).

## Taille par dossier

| Dossier | Go |
|---|---:|
| `levels.rpf` | 70.92 |
| `data/ttdb` | 56.82 |
| `audio.rpf` | 26.58 |
| `pack/story000` | 19.58 |
| `movies.rpf` | 8.23 |
| `pack/core_bvh4` | 7.73 |
| `navmeshes.rpf` | 6.25 |
| `packs.rpf` | 4.47 |
| `anim.rpf` | 4.1 |
| `pack/core_restofworld` | 1.29 |
| `pack/shared_minigame000` | 0.94 |
| `data.rpf` | 0.45 |
| `shaders.rpf` | 0.38 |
| `gameos.xvd` | 0.32 |
| `pack/story000_restofworld` | 0.18 |
| `textures.rpf` | 0.18 |
| `game_scarlett_master.exe` | 0.11 |
| `pack/shared_minigame000_bvh4` | 0.06 |
| `common.rpf` | 0.01 |
| `script.rpf` | 0.0 |
| `xbs_splash.png` | 0.0 |
| `libHttpClient.GDK.dll` | 0.0 |
| `XboxBvhBuilder.dll` | 0.0 |
| `pack/core_restofworld001` | 0.0 |
| `Catalog000.bin` | 0.0 |
| `amd_fidelityfx_upscaler_xbox.dll` | 0.0 |
| `msvcp140.dll` | 0.0 |
| `xbs_logo_480.png` | 0.0 |
| `vccorlib140.dll` | 0.0 |
| `concrt140.dll` | 0.0 |
| `Bink2Scarlett.dll` | 0.0 |
| `XCurl.dll` | 0.0 |
| `msvcp140_2.dll` | 0.0 |
| `vcruntime140.dll` | 0.0 |
| `vcomp140.dll` | 0.0 |
| `msvcp140_atomic_wait.dll` | 0.0 |
| `xbs_logo_150.png` | 0.0 |
| `vcruntime140_1.dll` | 0.0 |
| `xbs_logo_store.png` | 0.0 |
| `msvcp140_1.dll` | 0.0 |
| `msvcp140_codecvt_ids.dll` | 0.0 |
| `layout_3202719e-b4b4-421c-9f8f-70d1c4a7d60b_xs.xml` | 0.0 |
| `pack/core_licenses` | 0.0 |
| `amd_fidelityfx_loader_xbox.dll` | 0.0 |
| `appdata0.rpf` | 0.0 |
| `microsoft_gameconfig.bin` | 0.0 |
| `xbs_logo_44.png` | 0.0 |
| `pack/story000_bvh4` | 0.0 |
| `README.txt` | 0.0 |
| `appxmanifest.xml` | 0.0 |
| `MicrosoftGame.Config` | 0.0 |
| `bindings.ini` | 0.0 |
| `resources.pri` | 0.0 |
| `Update.alignmentchunk` | 0.0 |

## Taille par type de fichier

| Extension | Fichiers | Go |
|---|---:|---:|
| `.rpf` | 22 | 150.23 |
| `.ttpf` | 57 | 57.94 |
| `.xvd` | 1 | 0.32 |
| `.exe` | 1 | 0.11 |
| `.dll` | 16 | 0.0 |
| `.png` | 5 | 0.0 |
| `.bin` | 2 | 0.0 |
| `.xml` | 2 | 0.0 |
| `.txt` | 1 | 0.0 |
| `.config` | 1 | 0.0 |
| `.ini` | 1 | 0.0 |
| `.pri` | 1 | 0.0 |
| `.alignmentchunk` | 1 | 0.0 |

## Candidats à la réduction

| Règle | Tier | Fichiers | Go | Justification |
|---|---|---:|---:|---|
| `data/ttdb/**` | 0 | 46 | 56.82 | Artefact de build de la chaîne Xbox GDK (57 Go). Inutilisable tel quel par un runtime iOS ; régénérable côté PC. Gain le plus important. |
| `audio.rpf` | 3 | 1 | 26.58 | Ne se retire pas en bloc sans perdre tout le son. Il faut ouvrir l'archive et ne garder que l'anglais : nécessite un outil RPF (CodeWalker). Preset `silent` uniquement. |
| `pack/story000/**` | 2 | 2 | 18.72 | Missions et assets de l'histoire. Le monde libre reste praticable mais les missions peuvent échouer au chargement. |
| `movies.rpf` | 1 | 1 | 8.23 | Cinématiques pré-rendues. Le jeu reste jouable sans, mais l'histoire perd sa mise en scène. Réintégrable en itération 2 (extrait partiel). |
| `pack/**/*_bvh4/**` | 0 | 3 | 7.79 | Caches d'accélération recalculés au chargement. Reconstructibles. |
| `navmeshes.rpf` | 2 | 1 | 6.25 | Maillage de navigation des PNJ. Sans lui : PNJ et trafic figés. |
| `packs.rpf` | 2 | 1 | 4.47 | Packs additionnels ; contenu variable, à valider en test. |
| `anim.rpf` | 2 | 1 | 4.1 | Bibliothèque d'animations. Sans elle : personnages en T-pose. |
| `pack/core_restofworld/**` | 1 | 1 | 1.21 | Contenu de décor hors zone principale. Impact : trous visuels lointains. |
| `**/*.ttpf` | 0 | 11 | 1.12 | Format propriétaire du pipeline Xbox ; aucune chance d'être lu côté iOS. |
| `pack/shared_minigame000/**` | 1 | 1 | 0.75 | Mini-jeux annexes. Aucun impact sur la boucle principale. |
| `*.xvd` | 0 | 1 | 0.32 | Système d'exploitation Xbox, sans objet côté iOS. |
| `pack/story000_restofworld/**` | 1 | 1 | 0.18 | Variante « rest of world » des assets de scénario. |
| `*.exe` | 0 | 1 | 0.11 | Binaire Windows/Xbox : ne peut pas être exécuté sur iOS. Conservé uniquement si vous voulez réutiliser la source sur PC. |
| `*.dll` | 0 | 16 | 0.0 | DirectX/GDK Windows, sans objet côté iOS. |
| `*.png` | 0 | 5 | 0.0 | Visuels de store Xbox, inutilisés. |
| `Catalog000.bin` | 0 | 1 | 0.0 | Sans objet iOS. |
| `layout_*.xml` | 0 | 1 | 0.0 | Sans objet iOS. |
| `pack/core_licenses/**` | 0 | 1 | 0.0 | Documents légaux, aucun impact runtime. |
| `microsoft_gameconfig.bin` | 0 | 1 | 0.0 | Sans objet iOS. |
| `README.txt` | 0 | 1 | 0.0 | Documentation de plateforme. |
| `appxmanifest.xml` | 0 | 1 | 0.0 | Sans objet iOS. |
| `*.Config` | 0 | 1 | 0.0 | Sans objet iOS. |
| `bindings.ini` | 0 | 1 | 0.0 | Sans objet iOS. |
| `*.pri` | 0 | 1 | 0.0 | Sans objet iOS. |
| `Update.alignmentchunk` | 0 | 1 | 0.0 | Sans objet iOS. |

## Plus gros fichiers

| Fichier | Go | Règle |
|---|---:|---|
| `levels.rpf` | 70.92 | — |
| `audio.rpf` | 26.58 | audio.rpf |
| `pack/story000/story000.rpf` | 18.65 | pack/story000/** |
| `movies.rpf` | 8.23 | movies.rpf |
| `pack/core_bvh4/core_bvh4.rpf` | 7.73 | pack/**/*_bvh4/** |
| `navmeshes.rpf` | 6.25 | navmeshes.rpf |
| `packs.rpf` | 4.47 | packs.rpf |
| `anim.rpf` | 4.1 | anim.rpf |
| `data/ttdb/terrain/ttdb_terrain_7_7.ttpf` | 2.63 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_2_7.ttpf` | 2.59 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_0_7.ttpf` | 2.58 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_4_7.ttpf` | 2.55 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_1_7.ttpf` | 2.55 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_3_7.ttpf` | 2.53 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_6_7.ttpf` | 2.5 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_5_7.ttpf` | 2.49 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_image_based_0_1.ttpf` | 1.81 | data/ttdb/** |
| `data/ttdb/terrain/ttdb_terrain_image_based_1_1.ttpf` | 1.76 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_5_7.ttpf` | 1.71 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_2_7.ttpf` | 1.69 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_4_7.ttpf` | 1.67 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_3_7.ttpf` | 1.66 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_0_7.ttpf` | 1.64 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_7_7.ttpf` | 1.64 | data/ttdb/** |
| `data/ttdb/maps/ttdb_maps_1_7.ttpf` | 1.63 | data/ttdb/** |

## Re-pack RPF (itération 2)

| Archive | Gain estimé | Statut | Action |
|---|---:|---|---|
| `audio.rpf` | ~26.0 Go | automatisé (tools/rebuild_audio_rpf.py + --audio-rpf) | Retire radios (Core.RadioStation.*), musique (Core.Score*), dispatch (Core.Dispatch.*) et dialogues des piétons (Core.Speech.Ped) : 20 archives internes conservées sur 103 (dialogues du joueur, véhicules, ambiances, SFX) — audio.rpf 1,91 Go décimaux (14,16 Go de plus qu'avec --keep-ped-speech). Table des matières en clair, signature non conforme : chargement via runtime/mod loader. |
| `levels.rpf` | ~30.0 Go | non automatisé | Retirer les LOD haute résolution et recompresser les textures 4K en 1K/2K adaptées à un écran de téléphone. |
| `movies.rpf` | ~6.0 Go | non automatisé | Ne garder que l'intro et les cinématiques de la première heure. |
