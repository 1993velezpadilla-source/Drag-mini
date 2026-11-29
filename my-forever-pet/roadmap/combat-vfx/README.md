# Kindria Combat VFX Remaster — visual reset

2026-11-29. The first six-move pilot was rejected by the user as generic and visually weak. Passing a parser or counting vertices does not approve its art. The target is a fresh, original, polished presentation for the January 2027 demo, with pixel Moxies and real-time 3D attacks.

## Current implementation

The user approved the appearance of revision 2 on 2026-11-29 and requested one additional improvement pass on those same six before continuing the remaining catalog. Revision 3 retains the six approved silhouettes and exact cast/impact clocks. Its additional polish is implemented and awaits visual review; it does not claim independent artistic acceptance for the remaining 583 moves.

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

## Revision 3 — one additional polish round

- Flamethrower: continuous rolling flame variation, a short white-hot ignition core, and post-contact ember lift.
- Water Gun: a dedicated refractive liquid material, separate opaque foam, smooth splash normals, and ballistic droplets tilted along their velocity.
- Thunderbolt: secondary branch forks, a decorative post-contact return stroke and scattering sparks; the actual hit is still confirmed once by the existing ledger.
- Vine Whip: folded leaf shoulders and undersides, bent midribs, flutter, small thorns and a minimum height for the low vine.
- Rock Throw: soft mesh contact shadow while airborne, shatter at confirmed impact, branched cracks and rolling dust. A miss retains the projectile rather than showing a fracture hit.
- Confusion: an anisotropic pressure lens, an interior counter-orbit, pressure contours and prismatic thought glints.

The 7,200-family / 24,000-frame vertex limits are unchanged. Correct inverse-transpose ellipsoid normals support both tilted droplets and the stretched psychic lens. New regressions compare pre-contact hit/miss geometry at three impact fractions, verify post-contact differentiation, and check analytic normals for a rotated nonuniform ellipsoid.

Water now joins fire and psychic in sampling the opaque scene colour locally. Its cost on physical Android remains unmeasured. No GPU, battery or thermal claim is inferred from captures or host CPU measurements.

## Local engineering evidence

Godot 4.4.1 completed the full 589-move gauntlet with 338,022 checks and zero failures, including V30.1 gesture checks. The revised six-effect lifecycle audit also passed. Visible GL Compatibility capture used the generated original biome meshes and pixel actors; no shader compilation or runtime errors were observed in the final capture. These outcomes do not establish artistic approval.

`measure_vfx_review.gd` samples CPU geometry generation only on the development host with the headless dummy renderer. In a 60-sample pass per move, peak vertices were 5,094 / 3,786 / 3,246 / 3,492 / 2,244 / 2,244 for the six moves above; observed P95 CPU times were 5.419 / 3.506 / 2.891 / 5.224 / 2.114 / 2.031 ms. These are development-host samples under concurrent capture load, not an Android benchmark, a GPU measurement or a performance guarantee.

Revision 3 also passed the same 338,022-check gauntlet and the expanded lifecycle/normal audit in Godot 4.4.1. Both the detail-camera capture (263 frames) and normal-game-camera capture (24 frames) completed without shader/runtime errors. [Revision 3 evidence](review-r3/capture.json), [video](review-r3/kindria-vfx-r3-proof.mp4), and [photo](review-r3/kindria-vfx-r3-photo.png) are captured renders, not concept imagery.

A separate 60-sample CPU pass after the other headless regression completed observed P95 5.874 / 4.352 / 4.277 / 4.429 / 2.812 / 2.358 ms and peak vertices 5,514 / 4,110 / 3,894 / 4,164 / 2,304 / 2,436 for fire, water, electric, grass, rock and psychic respectively. These remain development-host headless CPU measurements, with no physical Android or GPU implication. Raw samples are in [host-cpu-sample.log](review-r3/host-cpu-sample.log).

The approved revision 2 APK build also completed successfully: [run 46313076667](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46313076667). The revision 3 APK must be identified by its own new source commit; the earlier APK is not evidence of running revision 3 on a phone.

## Complete migration scope

[catalog.json](catalog.json) records every one of the 589 real move IDs across 18 families, with status. Regenerate it with `python3 my-forever-pet/roadmap/combat-vfx/build_queue.py`. The six revised moves are routed to the new renderer. The approved-reference count is tracked separately from approval of the latest revision. The remaining 583 are queued and still use the previous renderer. No automatic recolouring is counted as a migrated move.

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

Parser/regression outcomes, visible render evidence and physical device results must be reported separately. Revision 2 has user visual acceptance; revision 3 review is pending. No physical Android FPS, thermals or battery claim has been made.
