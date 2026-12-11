---
name: roblox-snowboard-physics-expert
description: >-
  Technical guide and test protocol for realistic snowboard physics in Roblox Luau.
  Use when tuning Regular/Goofy stance, toe-side vs. heel-side edge carving, powder
  surf drag, switch riding, or boardslide/lipslide rail mechanics.
---

# Roblox Snowboard Physics Expert

Use this skill for all Snowboard-specific physics, stance orientation, and carving feel in `FREERIDE`.

## Core Principles

1. **Sideways Stance (`Regular` vs `Goofy`)**
   - Offset the board deck `CFrame` by `StanceYawOffset` (`+72°` Regular, `-72°` Goofy) via `Motor6D` (`BoardJoint`) attached under `HumanoidRootPart`.
   - Maintain a clean toggle (`C` / `ButtonL1`) updating `profile.Goofy`, `LocalPlayer:SetAttribute("Stance", ...)` and `EquipUpdate` without resetting velocity.

2. **Toe-Side (Frontside) vs. Heel-Side (Backside) Edge Carving**
   - Compute `stanceDir = isGoofy and -1 or 1` and `isToeSide = (smoothedSteer * stanceDir) > 0.1`.
   - Apply distinct edge bite multipliers (`ToeEdgeBonus = 1.12`, `HeelEdgeBonus = 1.05`) so frontside carves feel snappy and deep while heel-side turns allow controlled speed-check skids (`SkidGrip`).
   - Pump subtle forward drive from high-angle edge carves (`vFwd += math.abs(vSide) * 0.20 * dt`) on groomed runs.

3. **Powder & Switch Behavior**
   - On `Powder` surfaces (`X < -160, Z < 640`), increase surf spray multiplier (`2.1x`), soften lateral grip (`0.78x`), and apply deeper surf drag (`0.065`) so backcountry powder feels noticeably surfier than hardpack snow.
   - Detect switch riding dynamically (`rawFwd:Dot(horizVel.Unit) < -0.35`) and apply mild speed/control scaling (`0.92` / `0.88`) without snapping the board around.

4. **Rail Spline Interaction**
   - Classify `Boardslide` / `Lipslide` vs `50-50` from the angle between `headingYaw` and rail tangent (`math.abs(math.sin(headingYaw - railYaw)) > 0.45`).
   - Allow clean `Space` pop-out (`PopOutImpulse`) and A/D rail balance recovery (`BalanceRecoverRate`).

## Verification Protocol (Studio Play Mode)

1. Equip `"Snowboard"` via `EquipUpdate` or `[B]` hotkey; confirm `FreerideGear.SnowboardModel` and `BoardJoint` exist.
2. Verify `[C]` toggles `Stance` (`REGULAR` <-> `GOOFY`) and updates board orientation.
3. Carve down a slope (`W + A`, then `W + D`) and verify smooth edge transitions, snow spray trails, and zero clipping under terrain.
