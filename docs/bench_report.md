# FREERIDE — Rapport PhysicsBench (`60 Hz`)

Ce rapport consigne les mesures objectives à `60 Hz` enregistrées en **Play Mode** dans Roblox Studio via `ServerStorage/TestRig` et `ReplicatedStorage/Shared/PhysicsBench`.

---

## 1. Audit Baseline — Système Existant (Phase 0 & Phase 1.1)

- **Sauvegardes effectuées avant toute modification** :
  - Scripts locaux sauvegardés dans `backup/2026-12-08_phase0/src/` (26 scripts).
  - Scène et scripts Studio clonés dans `ServerStorage.Backups.Phase0_Baseline` (`1 933` descendants).
- **Capture visuelle vérifiée** : `docs/captures/phase0_baseline_buried_skis.jpg` — confirme visuellement que les deux skis sont entièrement enterrés sous la surface de la rampe et que les banques latérales à ~109 parts présentent des marches en escalier et du Z-fighting.
- **Score global Baseline** : **`0 / 16 PASS` (0 %)**.

### Tableau PASS / FAIL — Baseline (Système Existant)

| # | Scénario | Statut | Vitesse Max (st/s) | Pénétration Ski Max (stud) | Flottement Max (stud) | Flexion Genou G (°) | Détail des Assertions & Mesures |
|---|---|---|---|---|---|---|---|
| 1 | Pente douce 10 s | **FAIL** | 119.0 | **2.046** | 0.000 | 62.1° | `NoSpeedDrop25Pct=FAIL` (-75.8 % @ 8.53 s, collision bâtiment bas de piste) ; `SkiPenetration=FAIL` (2.046 > 0.30) |
| 2 | Pente raide 10 s | **FAIL** | 145.3 | **2.163** | 0.000 | 67.8° | `NoSpeedDrop25Pct=PASS` (-5.1 %) ; `SkiPenetration=FAIL` (2.163 > 0.30) |
| 3 | 6 virages alternés | **FAIL** | 145.5 | **2.066** | 0.000 | 67.1° | `SkiPenetration=FAIL` (2.066 > 0.30) ; `CarvingEdgeAndAsymmetry=FAIL` (angle carre max `7.3°` < 12°, asymétrie genoux `7.6°` < 8°) |
| 4 | 10 bosses (vitesse basse) | **FAIL** | 142.0 | **2.754** | 0.000 | 64.6° | `NoSpeedDrop25Pct=FAIL` (-99.9 % @ 6.21 s, mur arrière QuarterPipe dans l'axe) ; `SkiPenetration=FAIL` (2.754 > 0.30) |
| 5 | 10 bosses (vitesse moyenne) | **FAIL** | 142.1 | **2.437** | 0.000 | 65.9° | `NoSpeedDrop25Pct=FAIL` (-99.9 % @ 6.46 s) ; `SkiPenetration=FAIL` (2.437 > 0.30) |
| 6 | 10 bosses (vitesse haute) | **FAIL** | 142.3 | **2.500** | 0.000 | 66.9° | `NoSpeedDrop25Pct=PASS` (-11.1 %) ; `SkiPenetration=FAIL` (2.500 > 0.30) |
| 7 | Kicker S (approche standard) | **FAIL** | 134.7 | **1.651** | 0.000 | 65.5° | `KickerCleanFlight=FAIL` (`prem=2` rebonds parasites avant le lip) ; overshoot réception |
| 8 | Kicker M (vitesse basse) | **FAIL** | 84.0 | **1.654** | 0.000 | 62.6° | `KickerCleanFlight=FAIL` (`h=0.9 st`) ; `LandingSpeedRetained=FAIL` (`72.2 -> 2.7 st/s`, **3.8 %** conservés) |
| 9 | Kicker M à ~70 studs/s | **FAIL** | 119.7 | **1.923** | **0.771** | 66.3° | `Flight=FAIL` (`0.92 s` < 1.0 s) ; `Height=FAIL` (`2.79 st` < 6.0 st) ; `LandingSpeed=FAIL` (`84.8 %` < 85 %) ; `Pen=1.923`, `Float=0.771` |
| 10 | Kicker M (vitesse haute) | **FAIL** | 9.3 | **1.019** | 0.000 | 59.1° | Approche bloquée par l'arrière du `SmallKicker` (espacement < 60 studs entre modules) |
| 11 | Kicker L / ProBigAir | **FAIL** | 139.2 | **1.551** | 0.000 | 66.2° | `KickerCleanFlight=FAIL` (`h=1.2 st` seulement sans touche saut) ; `LandingSpeed=FAIL` (`80.2 %` < 85 %) |
| 12 | Réception hors-seuil (chute) | **FAIL** | 139.9 | **1.622** | 0.000 | 66.5° | `BadAngleTriggersCrash=FAIL` (`wipeouts=0`, la rotation aérienne n'ayant tourné que de ~23° en pitch) |
| 13 | Rail / EntryBox grind | **FAIL** | 142.2 | **1.468** | 0.260 | 65.4° | `RailGrindExecuted=FAIL` (`grindTime=0.00 s`, non-accrochage du spline à l'entrée) |
| 14 | 360 + Mute Grab | **FAIL** | 137.8 | **1.534** | 0.000 | 66.2° | `TrickRotation=FAIL` (`0°` mesuré sur `HumanoidRootPart`) ; `GrabHandToSki=FAIL` (`3.044 st` > 0.60 st) |
| 15 | 720 + Indy Grab | **FAIL** | 140.1 | **1.546** | 0.000 | 66.5° | `TrickRotation=FAIL` (`0°` mesuré sur `HumanoidRootPart`) ; `GrabHandToSki=FAIL` (`3.028 st` > 0.60 st) |
| 16 | Backflip + Melon Grab | **FAIL** | 137.7 | **1.555** | 0.000 | 66.2° | `TrickRotation=FAIL` (`23°` < 310°) ; `GrabHandToSki=FAIL` (`3.055 st` > 0.60 st) |

### Diagnostic Technique Chiffré des Causes Racines

1. **Skis enterrés de `1,47` à `2,75 studs` sous la neige** : `RideHeight = 3.15` combiné à `Root.Transform.Y = -0.22 - avgFlex * 0.88` abaisse les pieds bien en dessous du plan d'impact sans cinématique inverse exacte reliant la hauteur de hanche à la longueur projetée `Cuisse + Tibia + Botte + Ski`, et sans lecture directe de 3 probes par ski.
2. **Décollage passif quasi inexistant sur kicker (`h = 1,2 à 2,79 studs` au lieu de `6–12 studs`)** : le contrôleur projetait la vitesse sur une normale lissée tout en déplaçant `HumanoidRootPart.CFrame` cinématiquement en hauteur sans transférer la vitesse verticale de montée de la courbe parabolique (`v_tangente = v * sin(theta_lip)`) à `velocity.Y` au passage du lip.
3. **Rotations aériennes non appliquées au corps (`0°` en yaw, `23°` en pitch)** : `AlignOrientation` en mode `OneAttachment` (`Responsiveness = 36`, `MaxTorque = 1e6`) sur un rig R15 en `PlatformStand` est trop mou et désynchronisé de `rootPart.CFrame` pour exécuter un 360/720/Backflip durant 1,2 s de vol.
4. **Grabs factices (`distance main ↔ ski = 3,03 à 3,06 studs` vs seuil `< 0,60 stud`)** : la flexion `Hip = +82°` et `Knee = -108°` replie les tibias vers l'arrière alors que les épaules tendent les bras vers l'avant, laissant 3 studs de vide entre les gants et les skis.
5. **Modules multi-blocs (~109 parts) et level design défectueux** : `prem=2` rebonds parasites sur les facettes du `SmallKicker`, Z-fighting visible sur les banques latérales, et obstacles placés dans la ligne de sortie des bosses (`-99,9 %` de vitesse).
