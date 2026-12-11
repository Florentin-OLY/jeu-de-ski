---
name: freestyle-trick-system-expert
description: >-
  Technical guide for inertial aerial trick control, grab execution, trick recognition,
  landing grading, combo multipliers, and server anti-exploit validation in Roblox Luau.
  Use when building or debugging spins, flips, corks, grabs, grinds, or scoring.
---

# Freestyle Trick System Expert

Use this skill whenever editing aerial rotations, grabs, `TrickRecognizer`, `TrickController`, or `ScoringService` validation.

## Core Principles

1. **Inertial Rotation & Anti-Accidental Frontflip Guard**
   - Never snap angular velocity instantaneously; ramp `AirYawVel`, `AirPitchVel`, and `AirRollVel` with finite acceleration (`moveTowards(..., accel * dt)`).
   - **Critical Takeoff Guard**: Store `WHeldOnTakeoff = (input.Throttle > 0.35)` on `EnterAir`. While `WHeldOnTakeoff` is true, ignore `W` for Frontflip until the player releases `W` (`<= 0.15`) and presses it again. `S` (Backflip), `A/D` (Spins), `S+A/D` (Cork/Rodeo/Misty), and grabs activate immediately.
   - Capture `PreWindSteer` when holding `Space` + `A/D` before takeoff for smooth pre-wound lip spins.

2. **Intelligent Landing-Spot Assist**
   - When descending (`vel.Y < -6`) and rotation inputs are neutral, gently guide `PitchDeg`/`RollDeg` toward `0` (if within `±48°`) and `headingYaw` toward nearest `0°` (regular) or `180°` (switch) if within `±38°`.

3. **Real Physics-Based Classification (`TrickRecognizer.Analyze`)**
   - Never award points just for pressing a button. Classify from actual accumulated `YawDeg` (`180`–`1620`), `PitchDeg`, `RollDeg`, `AirTime`, `IsSwitchTakeoff`, `IsSwitchLanding`, `UsedModule` (`Kicker`/`Halfpipe`/`Wallride`), and held `Grabs`.
   - Off-axis classification: distinguish `Cork`, `Double Cork`, `Rodeo`, `Misty`, and `Flatspin` from combined pitch+roll+yaw thresholds.
   - Support all 7 grabs per discipline (`Q, E, F, Z, X, One, Two`).

4. **4-Grade Landings, Anti-Spam & Server Validation**
   - Evaluate `Perfect`, `Clean`, `Sketchy`, or `Wipeout` using `LandingYawErr`, `LandingPitchErr`, and `LandingRollErr`.
   - Apply combo chain timer (`5.5s`), multiplier (`x1`–`x12`), and `RepetitionDecay` (`1.0, 0.72, 0.48, 0.28, 0.15`) per trick signature.
   - Validate all telemetry server-side (`TrickRecognizer.ValidateTelemetry`) against `airTime` physical bounds (`absYaw <= airTime * 620 + 90`) and rate-limit remotes via `AntiExploitService`.

## Verification Protocol

1. Launch `ProBigAir` holding `W` continuously -> confirm **no accidental frontflip** occurs.
2. Perform `A + Q` (`360 Mute Grab`), release before landing -> verify `TrickLanded` fires, `FinalState == "Grounded"`, and `leaderstats.Score` increments on server.
3. Verify `AntiExploitService` rejects forged telemetry (`AirTime = 0.2, YawDeg = 1440`).
