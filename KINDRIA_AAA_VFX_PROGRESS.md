# KINDRIA — AAA VFX Progress

Updated: 2026-11-29 (America/Puerto_Rico)
Repository: `1993velezpadilla-source/Drag-mini`
Branch: `feature/kindria-v27-1-validation`
PR #17: open, draft. No merge or release.
Latest verified implementation SHA before this batch: `7a8a313e6ccc75a3c15b40a00bf69664713a5b0b`.
This checkpoint: VFX-A02 / revision 6; resolve the implementation SHA from the commit containing this file. The next checkpoint must record the remote-confirmed SHA.

## Current phase

Individual 3D surface iteration is underway. VFX-A01's bounded world layer passed CI. VFX-A02 replaces six moves with clock-driven continuous surfaces and true 3D branching paths. The first 12 staged in-engine captures and editable code are committed alongside this record. This iteration has visible shortcomings and is not artistically approved.

## Completed improvements and implemented attacks

| ID | Move | Implemented iteration | Artistic review |
|---|---|---|---|
| eos_053 | Flamethrower | Continuous swept lobed jet, twisting tongues, radial impact flames | Still beam-like; revision required |
| eos_308 | Water Gun | Smooth pressure tube, thin spiral foam, splash fingers | Contact detail and motion review required |
| eos_129 | Thunderbolt | Jittered 3D branches, sheath, hot core, returning stroke | Motion and brightness review required |
| eos_219 | Surf | Animated Bezier wave curl, smooth normals, foam lip, water collapse | Curl visible, cross-section too thin |
| eos_162 | Twister | Turbulent funnel, broken helical sheets, streaks and debris | Funnel visible, contrast too faint |
| eos_291 | Fire Spin | Separate burning funnel, hot spiral streaks and embers | Motion/material review required |

All geometry reads the existing cast clock and result ledger. Existing stats, turn rules and inputs are unchanged. Existing sound playback is retained; custom sound identity still needs per-move authoring.

## Status ledger

`my-forever-pet/roadmap/combat-vfx/catalog.json` now contains separate AAA fields for every one of the 589 moves. `aaa-art-direction.json` is the editable record of the six current individual iterations; `build_queue.py` carries those statuses into the complete catalog.

| Requirement | Status |
|---|---|
| Existing original implementation preserved | 589/589 |
| Shared living-world runtime path | 589 eligible routes; shared foundation, not individual art |
| Individual new surface iterations integrated | 6/589 |
| New cast/contact evidence | 6 moves / 12 staged in-engine JPGs |
| New individual iterations visually inspected | 6/589; all require further review or revision |
| Artistically approved for this remaster | 0/589 |
| Physical Android performance validation | 0/589 |

## Modified files

- `godot-arcade/combat_vfx_phenomena.gd`: six new deterministic surface choreographies; editable GDScript source rather than baked attacks.
- `godot-arcade/combat_vfx_3d.gd`: runtime dispatch, revision 6.
- `godot-arcade/capture_combat_vfx.gd`: clear world residue between staged moves.
- `roadmap/combat-vfx/aaa-art-direction.json`, `build_queue.py`, `catalog.json`: individual status source and full 589-move ledger.
- Both VFX-review and Android workflows: accept measured geometry peaks instead of pinning an old value; verify revision 6.
- `roadmap/combat-vfx/review-a02-r6/`: original captured JPGs, capture metadata, test/render logs and SHA256 inventory.
- This progress file and `roadmap/combat-vfx/AAA_HANDOFF.md`.

All relative paths above are within `my-forever-pet` unless they name a workflow.

## Validation results

Local Godot 4.7.2:
- Full catalog: 589 moves / 18 families / 8 directions / 47,120 samples and checks, zero failures.
- Reference-six geometry/lifecycle: PASS.
- World-reaction scheduler: 18 families / 3 biomes / wave and tile caps / cleanup: PASS.
- Existing cast timeline: four scenarios, six attempts, expected confirmed meshes 2, reactions 2, zero failures.
- Visible GL Compatibility (Mesa llvmpipe): six moves / 12 staged JPGs, no script/shader errors.
- CI on revision 6 and Godot 4.4.1: pending after push.

VFX-A01 CI on `7a8a313`: [review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46333571812). It produced 589 move / 1,178 image captures and an 18-family staged showcase. Artifact `15339346539`, expires 2027-02-28. It was downloaded and 18 contact stills plus three full-size stills inspected; those are baseline evidence, not new AAA art approvals. Their capture metadata says no authored biome meshes and no physical Android capture.

## Performance measurements

Local catalog sampled peak: **7,200 vertices**, reaching the per-family configured cap; keep an eye on truncation in the richer surfaces. Combined cap remains 24,000/frame, with 2,400 reserved when world reactions exist. No real-time device FPS, frame-pacing, memory, battery or thermal measurement has been made. Software-rendered captures are not an Android benchmark.

## Pending attacks and known issues

- 583 moves have not yet received individual redesigns in this remaster. All 589 still need final artistic acceptance.
- Six new iterations need another material/volume pass and motion review; no AAA completion claim.
- The staged dungeon has no authored biome meshes; terrain/vegetation response and shader lighting need a separate real-biome capture.
- Custom sounds are pending. Existing timing and sounds are preserved.
- No Blender-authored attack asset has been added in this batch. Current surfaces are editable procedural meshes in the live game renderer.
- A01 Android workflow may still be running. An earlier baseline failed at secondary-pack validation before APK export; do not claim a new APK without checking actual export results.
- Prior full-catalog Actions artifacts expire; the new six-move evidence in this commit is durable source-tree content.

## Exact next development task

VFX-A03: implement a distinct next batch covering the other elemental families; refine wave thickness, funnel contrast and jet geometry budget. Run catalog/timeline/lifecycle validation, capture in-engine cast and contact evidence, inspect it, then push code, evidence and this ledger together. Keep approvals false until genuine artistic acceptance. Continue toward 589 in coherent committed batches.
