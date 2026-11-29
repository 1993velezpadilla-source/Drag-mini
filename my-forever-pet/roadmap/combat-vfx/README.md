# Kindria Combat VFX Remaster — visual reset

2026-11-29. The first six-move pilot was rejected by the user as generic and visually weak. Passing a parser or counting vertices does not approve its art. The target is a fresh, original, polished presentation for the January 2027 demo, with pixel Moxies and real-time 3D attacks.

## Current implementation

Revision 2 replaces the pilot, retaining the six move IDs and their exact cast/impact clocks. These are implemented revisions awaiting visual acceptance, not six finished AAA effects.

| Move | Authored identity | Implemented geometry/material |
|---|---|---|
| Flamethrower | Furnace breath | Rolling hot-gas volumes, curling flame tips, drifting embers, heat refraction, separate burning impact and smoke |
| Water Gun | Pressure crown | Shaded liquid jet, rotating narrow crests, scalloped splash sheet, rim foam, elongated ballistic droplets |
| Thunderbolt | Sky splinter | Caster ionisation, vertical forked discharge, additive corona/filament and secondary ground arcs |
| Vine Whip | Briar lash | Two curling and retracting stalks, folded leaves with veins and a leaf-cut crescent |
| Rock Throw | Quarry comet | Tumbling irregular boulder, dusty ballistic wake, fractured contact, flying rubble and separate dust volumes |
| Confusion | Thought prism | Refractive target lens, opposing helical bands, orbiting glyph fragments and a thin casting wisp |

Geometry batches are capped at 7,200 vertices per family and 24,000 total per frame. Concurrent casts share family budgets. Fire and psychic use a screen-colour read only while their geometry is visible; device GPU cost needs measurement. Batched ArrayMesh uploads replace per-vertex ImmediateMesh calls. No full-screen glow dependency or attack flipbook is required.

The old 3,000/15,000 caps were increased explicitly to support shaped volumes and normals. These caps are engineering bounds, not proof of Android frame rate. Measure active multi-cast scenes on the actual target phone before raising them again.

## Local engineering evidence

Godot 4.4.1 completed the full 589-move gauntlet with 338,022 checks and zero failures, including V30.1 gesture checks. The revised six-effect lifecycle audit also passed. Visible GL Compatibility capture used the generated original biome meshes and pixel actors; no shader compilation or runtime errors were observed in the final capture. These outcomes do not establish artistic approval.

`measure_vfx_review.gd` samples CPU geometry generation only on the development host with the headless dummy renderer. In a 60-sample pass per move, peak vertices were 5,094 / 3,786 / 3,246 / 3,492 / 2,244 / 2,244 for the six moves above; observed P95 CPU times were 5.419 / 3.506 / 2.891 / 5.224 / 2.114 / 2.031 ms. These are development-host samples under concurrent capture load, not an Android benchmark, a GPU measurement or a performance guarantee.

## Complete migration scope

[catalog.json](catalog.json) records every one of the 589 real move IDs across 18 families, with status. Regenerate it with `python3 my-forever-pet/roadmap/combat-vfx/build_queue.py`. The six revised moves are routed to the new renderer. The remaining 583 are queued and still use the previous renderer. No automatic recolouring is counted as a migrated move.

1. Close the visual gap in the six representatives using actual dungeon renders at portrait game scale and detail scale.
2. Extend to the twelve missing families: ice crystals/frost; poison viscous droplets/vapour; ground fractures/dust; flying pressure ribbons/vortices; fighting anatomical mesh strikes; bug silk/swarm; normal distinct physical/sound forms; ghost spectral wisps; dragon layered draconic energy; dark occlusion/rending; steel blades/metal sparks; fairy petals/prismatic glints.
3. Author variants within each family by move identity: e.g. Ember as discrete cinders, Flamethrower as sustained combustion, Fire Spin as a travelling helix; Water Gun as pressure, Bubble Beam as bubbles, Surf as a moving wave. These are queued designs until implemented.
4. Migrate in reviewable batches. Record source commit, visual evidence, regressions and the resulting Android APK. Keep multi-hit, miss/blocked and eight-direction checks at each boundary.

## Validation and evidence

- `test_combat_vfx_3d.gd`: zero/expired/malformed casts, lifecycle sampling in eight directions, finite geometry/normals, complete shader attributes, unchanged event snapshots/catalog, confirmed hit timing and bounded simultaneous casts.
- `capture_combat_vfx.gd`: actual Dungeon terrain, Moxie sprites, HUD and existing cast pipeline; explicitly staged confirmed-hit fixtures. Deterministic layout history override lives only in this capture script.
- Capture default uses the game camera; `--detail` uses a closer review camera. Video frames run at 0.25× simulation speed, encoded at 24 fps. Metadata identifies engine, camera, staged hits and lack of physical Android testing.
- Headless geometry tests cannot validate shader compilation or visual quality. A visible GL Compatibility run is mandatory for shader changes.
- No PP, power, accuracy, range, category, AI, procedural rules or controls changes are part of this work. First tap info, second tap use, hold/drag aim, release without cast and no cast by tapping Moxie remain the V30.1 contract.

Parser/regression outcomes, visible render evidence and physical device results must be reported separately. User acceptance is pending. No physical Android FPS, thermals or battery claim has been made.
