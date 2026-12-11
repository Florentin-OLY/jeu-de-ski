---
name: roblox-luau-architecture
description: >-
  Modular Luau architecture, server-authoritative security, CollisionGroups, StreamingEnabled,
  DataStore fallback, and Studio MCP workflow standards for Roblox games. Use when structuring
  scripts, remotes, multiplayer sync, or debugging Studio places (complements rbx-* skills).
---

# Roblox Luau Architecture & Optimization

Use this skill for clean modular Luau design, networking, security, and Studio execution hygiene. For specialized engine tasks, always defer to the official Studio skills:
- Debugging & breakpoints: `rbx-debug`
- Luau unit tests: `rbx-unit-test`
- CPU/GPU frame profiling: `rbx-perf-profiling`
- Scene memory & instance leaks: `rbx-scene-analysis`
- Network lag/desync testing: `rbx-network-simulator`
- Importing Blender/FBX/glTF assets: `rbx-import-asset`
- Official API lookups: `rbx-docs-search`

## Architecture & Coding Rules

1. **Strict Modular Separation**
   - `ReplicatedStorage/Configurations`: Pure immutable tuning tables (`PhysicsConfig`, `TrickConfig`, `EquipmentConfig`, `WorldConfig`).
   - `ReplicatedStorage/Shared`: Deterministic shared logic & visual builders (`TrickRecognizer`, `RailMath`, `EquipmentBuilder`).
   - `ServerScriptService`: Authoritative validation (`AntiExploitService`), persistence (`DataService` with `pcall` + memory fallback for unpublished places), `ScoringService`, `PlayerService`, `PhysicsService`, `CompetitionService`.
   - `StarterPlayerScripts/Controllers`: Single-responsibility client controllers (`InputController`, `SkiController`, `SnowboardController`, `TrickController`, `CameraController`, `EffectsController`) orchestrated by `PlayerController`.

2. **Server Security & Multiplayer Sync**
   - Rate-limit all `RemoteEvent`s with token buckets (`AntiExploitService.AllowRemote`).
   - Validate trick telemetry against physical `AirTime` bounds and whitelist server-triggered teleports (`WhitelistTeleport`).
   - Replicate lightweight rider pose packets (`15 Hz`) and register `Riders` vs `Riders` non-colliding `CollisionGroup`s so players never grief each other on kickers or halfpipes.
   - Keep `Workspace.StreamingEnabled = true` (`StreamingMinRadius = 256`, `StreamingTargetRadius = 1024`) and set `Massless = true` on all character equipment.

3. **Studio MCP Safety**
   - Always check `multi_edit` vs full replacement (do not pass `old_string = ""` on an existing script).
   - Yield with `task.wait()` inside bulk `execute_luau` world/terrain creation loops so Studio never freezes.
   - Verify `get_console_output` with 0 errors after every Play Mode test.
