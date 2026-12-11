---
name: roblox-snowpark-level-designer
description: >-
  Level design patterns for professional Roblox freestyle snowparks: parabolic clothoid
  kickers, sloped snow side-banks, knuckle landings, spline rails/boxes, halfpipes,
  and rhythm rollers. Use when building or fixing snowpark geometry.
---

# Roblox Snowpark Level Designer

Use this skill when constructing or refining kickers, landings, rails, boxes, quarterpipes, halfpipes, and rollers.

## Geometry & Flow Rules

1. **Parabolic Clothoid Kickers (Zero Snagging)**
   - Never build kickers from 2–6 flat blocks or start above terrain height.
   - Use **16 overlapping segments** (`segLen + 0.6`) starting **1.5 studs underground** (`groundY(x, zA) - 1.5 * (1 - t0) + (t0 ^ 2.25) * lipHeight`), with `thickness = 14` so no underside or gap exists.
   - Flank both left and right sides with angled `34°` sloped snow side-banks so there are zero vertical side walls.
   - Tag takeoff surfaces `"Kicker"` (via `CollectionService` + `SurfaceType` attribute) and place non-colliding (`CanCollide = false, CanQuery = false`) flush red/cyan snow-dye guide lines.

2. **Knuckle Landings & Run-Out Integration**
   - Place a generous gap sized to approach speed (`16–34` studs).
   - Build landings with **12 curved segments** starting with a soft convex knuckle (`knuckleBoost * sin(...)`) transitioning seamlessly `-1.5` studs underground at the bottom run-out.
   - Keep overhead arches (`BigAirArch`) clear of the flight apex (place over the lower run-out, never at peak arc height).

3. **Grindable Rails & Boxes (`RailMath` Splines)**
   - Tag every rail/box `Model` with `CollectionService:AddTag(m, "Grindable")`, set `RailType` (`"Rail"` or `"Box"`), assign `CollisionGroup = "Rails"` on decks, and place ordered `Attachment` nodes (`Node1`, `Node2`, ...) along the top grinding centerline.
   - Build every rail/box approach with an **8-segment parabolic snow entry ramp** starting `-1.2` studs underground.

4. **Symmetric Halfpipe & Snow Rollers**
   - Build Superpipes (`HalfpipeArena`) over a linear graded terrain trough (`~13°`), using `8` radial segments per wall (`coping` + high-contrast cyan lip stripe) tagged `"Halfpipe"`.
   - Build rhythm rollers from smooth sine-wave segments (`70` segments across `7` waves) so skis pump naturally.

## Verification Protocol

1. Ride straight up `ProBigAir` holding `W` in Play Mode -> confirm zero speed drop spikes, smooth `Airborne` transition at lip, and clean landing on the sloped landing deck.
2. Ride over `SnowRollers` -> confirm continuous acceleration and zero snagging.
