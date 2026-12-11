---
name: realistic-snow-terrain-designer
description: >-
  Workflow for sculpting smooth alpine terrain with Workspace.Terrain:WriteVoxels,
  shared analytical height functions, PBR snow MaterialVariants, crisp side-lighting,
  and raycast-snapped 3D foliage/rock placement. Use when shaping mountain terrain or lighting.
---

# Realistic Snow Terrain Designer

Use this skill when sculpting terrain, tuning snow shaders/materials, adjusting alpine lighting, or placing natural environment assets.

## Core Principles

1. **Chunked Smooth Voxel Sculpting (`Terrain:WriteVoxels`)**
   - Never run unyielding full-map terrain loops in `execute_luau` (freezes Studio and drops MCP). Process in `128×128` stud horizontal chunks (`32×32` voxels at 4-stud resolution) and call `task.wait()` every 3 chunks.
   - Compute fractional voxel occupancy `math.clamp((h - wy) / 4 + 0.5, 0, 1)` for silky-smooth slopes with zero blocky stair-steps.
   - Assign `Rock` on steep slopes (`slope > 0.72 and h > 160`), `Glacier` on high ridges (`h > 520 and slope > 0.5`), and `Snow` elsewhere.

2. **Single Source of Truth (`WorldConfig.GetTerrainHeight`)**
   - Keep the exact mathematical height function in `WorldConfig.GetTerrainHeight(x, z)` and use `Workspace:Raycast` against `Workspace.Terrain` (`groundY(x, z)`) whenever placing trees, boulders, chalets, lift towers, or snowpark modules so nothing floats or clips.
   - Smoothly mask natural backcountry waves (`naturalWeight = 1 - groomed`) to `0` inside Snowpark, Halfpipe, Race, and Village corridors.

3. **Alpine Contrast, MaterialVariant & Side-Lighting**
   - Avoid flat pure-white snow washout: set `Terrain:SetMaterialColor(Enum.Material.Snow, Color3.fromRGB(224, 233, 245))` and apply a generated corduroy `MaterialVariant` (`AlpineCorduroySnow`) to groomed park parts.
   - Use crisp alpine side-lighting (`ClockTime ≈ 8.8–9.2`, `Brightness ≈ 2.15`, `GlobalShadows = true`, `Atmosphere.Density ≈ 0.20`) so undulations, rollers, and ridges cast clear sculptural shadows. Keep `DepthOfFieldEffect` disabled for sharp horizon visibility.

4. **Realistic 3D Mesh Foliage & Rocks**
   - Use textured `MeshPart` templates stored in `ReplicatedStorage.Assets` (`PineTemplate`, `RockTemplate`) scaled variably (`0.85–1.7x`) and sunk `-1.5` studs into terrain, clustered below treeline (`Y < 475`) and strictly excluded from groomed pistes and lift corridors.

## Verification Protocol

1. Verify `Workspace.Terrain:CountCells() > 0` and raycast sample coordinates across all 5 zones.
2. Take Play-mode `screen_capture` checks verifying crisp terrain shadows, textured snow, and zero floating trees or rocks.
