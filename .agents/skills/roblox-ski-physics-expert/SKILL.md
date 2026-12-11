---
name: roblox-ski-physics-expert
description: >-
  Technical guide and test protocol for realistic alpine ski physics in Roblox Luau.
  Use when building, tuning, debugging, or verifying ski carving, hockey-stop skidding,
  slope gravity, 4-probe suspension, kicker launch transitions, or sloped landings.
---

# Roblox Ski Physics Expert

Use this skill for all ground, lip, and landing physics of the Ski discipline in `FREERIDE`.

## Core Principles

1. **Zero-Engine-Friction Custom Step (`PreSimulation`)**
   - Set `Humanoid.PlatformStand = true`, `Humanoid.AutoRotate = false`, and disable `FallingDown`, `Ragdoll`, and `GettingUp`.
   - Set `CanCollide = false` on all character limbs and `HumanoidRootPart` (re-asserted cleanly in `Stepped`) so feet and shins never snag on voxel seams or kicker segment joints.
   - Cancel default `Workspace.Gravity` via an `ApplyAtCenterOfMass` `VectorForce` (`mass * Workspace.Gravity`) so the custom physics loop controls effective alpine gravity (`PhysicsConfig.Global.Gravity`) cleanly.

2. **Anisotropic Carving vs. Hockey-Stop Skidding**
   - Smooth steering input with `TurnAccel` (`math.lerp(smoothedSteer, input.Steer, dt * TurnAccel)`) to give turns authentic weight and edge build-up.
   - Project velocity `vel` onto the terrain plane (`vPlane = vel - normal * vel:Dot(normal)`), decompose into `vFwd` and `vSide`.
   - Apply slope gravity: `gravSlope = gravVec - normal * gravVec:Dot(normal)`.
   - Damp `vSide` strongly (`CarveGrip`) when carving and softly (`SkidGrip`) when braking (`S`/`Down`), converting a small fraction of carved lateral pressure into forward arc drive.

3. **4-Probe Suspension + Chest Wall Deflector**
   - `hitCenter`: `Workspace:Spherecast(pos + Vector3.new(0, 2.8, 0), 0.85, Vector3.new(0, -RayLength, 0), rayParams)`.
     - **Critical Guard**: Reject any `hitCenter` with `hitCenter.Normal.Y < 0.45` so the sphere never clings to vertical kicker end-walls or sheer drops (`hitCenter = nil` -> clean `Airborne` launch!).
   - `hitForward`: `Raycast` `2.8` studs ahead along velocity from `pos + Vector3.new(0, 4.5, 0)` downward `12` studs. Blend `hitCenter.Normal` (`0.42` weight) with `hitForward.Normal` on rising ramps.
   - `hitLeft` / `hitRight`: Lateral ski probes (`±0.85` studs) driving independent left/right knee bump absorption.
   - `wallHit`: Chest-height forward `Spherecast` (`pos + Vector3.new(0, 1.5, 0)`) deflecting only steep vertical obstacles (`Normal.Y < 0.36`), never blocking kickers.

4. **Natural Kicker Launch & Sloped Landings**
   - Snap upward instantaneously (`snapAlpha = 1.0`) when climbing a rising ramp; ease downward smoothly (`dt * 24`).
   - Trigger natural lip launch when `currentSurface == "Kicker" or currentSurface == "Halfpipe"` and `velocity.Y > 4.0` and (`not hitCenter` or `distBelow > RideHeight + 0.8` or `forwardDrop > 2.0` or `forwardMissing`).
   - On landing, preserve `96%–99%` of slope-projected velocity on Clean/Perfect landings and compute `landingImpact` from `-vel:Dot(groundNormal)` to drive spring-damper knee absorption.

## Verification Protocol (Studio Play Mode)

1. Run `start_stop_play(is_start=true)` and check `get_console_output` for 0 errors.
2. **Flat/Downhill Carving**: Hold `W + D` for `1.0s`; verify `SpeedKmh` climbs smoothly, `RootX > 0`, and inside knee bends deeper than outside knee.
3. **Kicker Launch**: Teleport to `BigAir`, hold `W` for `3.8s`, sample `Z, Y, vY, RideState` every `0.15s`; confirm continuous climb (`vY > +20`), clean `Airborne` launch at lip (`airTime >= 0.9s`), and landing at `>= 90 km/h` in `Grounded`.
