---
name: game-feel-camera-design
description: >-
  Extreme-sports 3rd-person camera design and game-feel polish for Roblox skiing and
  snowboarding. Use when tuning chase camera damping, horizon stability during flips,
  speed FOV, carve banking, anti-clipping, or reactive snow/audio feedback.
---

# Game Feel & Extreme-Sports Camera Design

Use this skill when tuning `CameraController` and `EffectsController` for speed, immersion, and spatial readability.

## Camera Principles

1. **Horizon-Stable Velocity Chase (Never Flip the Camera)**
   - Smoothly follow horizontal velocity direction (`smoothFollowYaw = lerpAngle(...)`), using slower yaw tracking in `Airborne` (`dt * 3.5`) than `Grounded` (`dt * 6.5`).
   - Never parent the camera to `HumanoidRootPart`'s pitch/roll so `360`s, `Backflip`s, and `Cork`s keep the alpine horizon upright and readable.

2. **Dynamic Speed, Carve & Air Framing**
   - Scale `FieldOfView` smoothly from base preset (`68°–76°`) up to `+18°` at high speed.
   - Apply subtle carve roll (`carveLean * 5.2°`) only while `Grounded` (return to `0°` in `Airborne`).
   - Pull back (`+2.6` studs) and raise slightly (`+2.0` studs) in `Airborne`; when `vel.Y < -8`, pitch the look-target gently downward toward the landing zone.

3. **Anti-Clipping & Instant Teleport Snap**
   - Cast an exclusion raycast from `root.Position + Vector3.new(0, 2.2, 0)` toward `desiredPos` and pull forward to `hit.Position + hit.Normal * 1.4` to prevent camera terrain clipping.
   - **Teleport Snap**: If `(desiredPos - smoothCamPos).Magnitude > 65`, snap `smoothCamPos`, `smoothLookPos`, and `smoothFollowYaw` immediately instead of lerping through the mountain.

## Game Feel & Audio-Visual Feedback

- Drive `SnowTrack` `Trail`s and `SnowSpray` `ParticleEmitter`s continuously by speed, carve edge angle, and surface (`Powder = 2.2x`, `Ice = 0.35x`).
- Scale snow-glide pitch/volume by speed and carve angle; trigger landing snow burst + micro camera shake scaled to `LandingGrade` (`Clean` light, `Sketchy` medium, `Wipeout` heavy).
