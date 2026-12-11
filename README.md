# FREERIDE — Freestyle Mountain Experience

*Find your line. Own the mountain.*

Un jeu Roblox complet de **freestyle ski et snowboard** doté d'une physique de glisse sur mesure, d'une reconnaissance réelle des figures aériennes et des rails, d'une station alpine multi-zones sculptée dans `Workspace.Terrain` et d'une architecture modulaire en Luau.

## Architecture du Projet

Le jeu est directement intégré et testé dans **Roblox Studio**, avec un miroir complet des scripts Luau (compatible Rojo) dans `src/` :

- `src/ReplicatedStorage/Configurations/`
  - `PhysicsConfig.luau` : Paramètres différenciés Ski vs Snowboard, surfaces (`Snow`, `Powder`, `Ice`, `Kicker`, `Landing`, `Halfpipe`, `Wallride`, `ResortFloor`), physique des rails.
  - `TrickConfig.luau` : Rotations (`180` à `1620`), flips/off-axis (`Backflip`, `Frontflip`, `Cork`, `Rodeo`, `Misty`, `Flatspin`), grabs par discipline, notes de réception (`Perfect`, `Clean`, `Sketchy`, `Wipeout`) et courbe anti-répétition.
  - `EquipmentConfig.luau` : 5 skis et 5 snowboards équilibrés, vestes, pantalons, casques et masques.
  - `WorldConfig.luau` : Fonction analytique du relief alpin `GetTerrainHeight(x, z)`, zones, points de téléportation, défis et progression XP.
- `src/ReplicatedStorage/Shared/`
  - `TrickRecognizer.luau` : Analyse géométrique des figures et validation côté serveur.
  - `RailMath.luau` : Détection `CollectionService` (`"Grindable"`) et évaluation de splines 3D.
  - `EquipmentBuilder.luau` : Construction 3D temps réel des skis twin-tip, bâtons, snowboard, casque, masque et traînées/particules de neige.
- `src/ServerScriptService/`
  - `DataService.luau` : Sauvegarde `DataStoreService` avec repli mémoire automatique si le lieu n'est pas encore publié.
  - `AntiExploitService.luau` : Limitation de débit des `RemoteEvent`, vérification physique des rotations/temps de vol et contrôle de vitesse/téléportation.
  - `ProgressionService.luau` : Niveaux (1–50), titres, crédits, découverte de zones et défis.
  - `PhysicsService.server.luau` : CollisionGroups (`Riders`, `Equipment`, `SnowWorld`, `Rails`) et boucle animée du télésiège alpin.
  - `PlayerService.server.luau` : Cycle de vie joueur, `leaderstats`, boutique/équipement, téléportation, synchronisation multijoueur et télésiège interactif.
  - `ScoringService.server.luau` : Calcul et validation des scores, records personnels et classement serveur.
  - `CompetitionService.server.luau` : 8 modes de jeu, chronométrage Slalom Géant (16 portes + radar de vitesse), compétitions multijoueur automatiques, cycle jour/nuit + projecteurs nocturnes et météo dynamique.
- `src/StarterPlayer/StarterPlayerScripts/`
  - `PlayerController.client.luau` + `Controllers/` (`InputController`, `SkiController`, `SnowboardController`, `TrickController`, `CameraController`, `EffectsController`).
- `src/StarterGui/`
  - `MainMenu`, `HUD` (avec contrôles tactiles mobiles), `EquipmentMenu`, `CompetitionMenu` (Carte, Modes, Défis, Paramètres) et `Leaderboard` (Classement, Spectateur, Rejoindre un ami).

## Contrôles

| Touche / Entrée | Action |
|---|---|
| `W / S` (ou `↑ / ↓`) | Accélérer (Schuss / Poussée) / Freiner (Dérapage) • En l'air : Frontflip / Backflip |
| `A / D` (ou `← / →`) | Carving / Virages • En l'air : Rotations & Cork/Rodeo/Misty • Sur rail : Équilibre |
| `Espace` (Maintenir / Relâcher) | Charger et déclencher l'Ollie / Saut (ou quitter un rail) |
| `Shift Gauche` | Position aérodynamique (Tuck) • Rotation rapide en l'air |
| `Q / E / F / Z / X / 1 / 2` | 7 Grabs spécifiques (Ski : Mute, Melon, Indy, Tail, Nose, Japan, Stalefish • Snowboard : Indy, Melon, Mute, Tail, Nose, Method, Stalefish) |
| `C` | Changer de stance (`Regular` / `Goofy`) |
| `B` | Basculer instantanément entre Ski et Snowboard |
| `V` | Changer la distance de caméra (`Action`, `Wide`, `Close`, `Cinematic`) |
| `T` | Réinitialiser au sommet de la zone actuelle |
| `M` / `G` / `J` / `Tab` / `H` | Carte de la station / Équipement / Modes & Compétitions / Classement / Aide |

## Publication & Persistance DataStore

Pour activer `DataStoreService` en production :
1. Dans Roblox Studio, ouvrez **File > Save to Roblox** (ou publiez le jeu).
2. Activez **Game Settings > Security > Enable Studio Access to API Services** pour tester les sauvegardes directement depuis Studio.
