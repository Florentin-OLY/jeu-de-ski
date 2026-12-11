---
name: ski-character-animation-expert
description: >-
  Biomechanical R15 procedural animation and inverse-kinematics guide for Roblox ski
  and snowboard characters. Use when animating legs, hips, upper/lower body separation,
  articulated skis via Motor6D, grab poses, or fixing stiff avatar rigs.
---

# Ski Character Animation Expert

Use this skill for all R15 procedural kinematics, leg/hip biomechanics, and ski/pole articulation in `FREERIDE`.

## Critical Roblox Engine Rules

1. **Support BOTH `AnimationConstraint` and `Motor6D`!**
   - Modern Roblox R15 rigs use `AnimationConstraint` (with `.Transform`) for body joints (`Root`, `Waist`, `Neck`, `LeftHip`, `LeftKnee`, `LeftAnkle`, `RightHip`, `RightKnee`, `RightAnkle`, `LeftShoulder`, `LeftElbow`, `RightShoulder`, `RightElbow`), while custom welded skis/poles use `Motor6D` (`SkiJoint_L`, `SkiJoint_R`, `PoleJoint_L`, `PoleJoint_R`, `BoardJoint`).
   - Always collect joints with: `if desc:IsA("Motor6D") or desc:IsA("AnimationConstraint") then joints[desc.Name] = desc end`. Filtering only `Motor6D` leaves the character completely rigid!

2. **Persistent Joint State Table (Never Read Back `.Transform`)**
   - Roblox's internal `Animator` resets `.Transform` between frames if read directly. Store a persistent table `jointStates[character][jointName] = CFrame` (cleaned on `AncestryChanged`), lerp `cur:Lerp(target, alpha)`, save back to `jointStates`, and overwrite `m.Transform = nextCf` every `Stepped` frame.
   - Disable `Animate` script and stop all `Animator` tracks on spawn.

3. **Biomechanical Ski Posture & Foot-Height Compensation**
   - **Never leave legs straight**: keep athletic knee flexion (`LeftHip ≈ +37°`, `LeftKnee ≈ -60°`).
   - **Exact Ankle Parallelism**: enforce `ankleX = -(hipX + kneeX)` so ski boots and skis stay parallel to the snow slope at any knee flex.
   - **Synchronized Hip Drop**: lower `Root.Transform` vertically (`hipDropY = -0.22 - avgFlex * 0.88`) so bending knees drops the hips naturally while keeping skis planted on snow!
   - **Carving & Upper/Lower Separation**: shift `Root` laterally (`carve * 0.62`), flex inside leg deeper than outside leg (`±0.24`), roll knees into turn (`carve * 20°`), and counter-rotate/counter-roll `Waist` so the upper torso faces down the fall line.
   - **Bump Absorption & Landings**: feed `LeftBump`/`RightBump` probes into independent leg flex + ski pitch (`SkiJoint_L/R`), extend legs during `PopExtend`, reach downward when `VerticalVel < -12`, and compress deeply on `LandingImpact`.
   - **Grabs**: articulate `SkiJoint_L/R` (cross/tweak skis) while tucking knees (`Hip +82°..96°`, `Knee -108°`) and reaching the grabbing arm cleanly to the ski.

## Verification Protocol

1. In Play Mode (`execute_luau` on `Client`), read `Root.Transform.Position.Y`, `Waist.X`, `LeftHip.X`, `LeftKnee.X`, `LeftAnkle.X`, and `SkiJoint_L` -> confirm `RootY < -0.35`, `LeftKnee.X < -45°`, and `Hip + Knee + Ankle ≈ 0°`.
2. Hold `W + D` for `1.0s` -> confirm `math.abs(RightKnee.X) > math.abs(LeftKnee.X) + 12°` and `SkiJoint_L` roll angle `abs > 15°`.
