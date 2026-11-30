# KINDRIA — AAA VFX Progress

Updated: 2026-11-29 (America/Puerto_Rico)
Repository: `1993velezpadilla-source/Drag-mini`
Branch: `feature/kindria-v27-1-validation`
PR #17: open, draft. No merge or release.
Latest verified implementation SHA: `d43005470500898d2ae04b4ae1cf4ca4d7ca628d` — A05, confirmed on the remote branch.
Previous implementation checkpoints: A02 `9614246`, A03 `5402027`, A04 `ea53d2f`.
This checkpoint: VFX-A05 / revision 6. Source, capture evidence and test logs are published. PR #17 remains open and draft. The current documentation commit may follow the implementation SHA above.

## Current phase

A04 preserves the 20-move motion proof and CPU observations, and removes repeated Surf grid calculations. The renderer output matches A03 bit for bit in 128 checked cases (all five attributes). Twenty moves have individual new art iterations across all 18 families; 40 cast/contact JPGs and a 988-frame MP4 are now preserved in the repository. The inspected results still fall short of the requested AAA target; no attack is artistically approved.

## A05 presentation correction

The dungeon still drew a solid gold torus over every player contact. Remastered 3D casts now suppress that legacy fallback in both pose startup and frame updates. Existing contact text, actor animation and results are preserved. The reference regression now checks pose startup for all 589 IDs; local PASS. Existing timeline regression PASS. Twelve new cast/contact JPGs for six sample moves are in `review-a05-r6/` with metadata, logs and a SHA256 manifest. Fire Spin reads more clearly; Moon Prism remains too faint. No artistic approvals were added.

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

## A03 additions

| ID | Move | Individual composition |
|---|---|---|
| eos_537 | Leaf Storm | Veined curved leaf squall and radial contact fan |
| eos_093 | Ancientpower | Engraved rotating stone orbit and fragments |
| eos_259 | Arcane Ward | Segmented translucent curved canopy |
| eos_270 | Blizzard | Oblique crystal stream and frost cluster |
| eos_008 | Burrow Strike | Paired curved soil ridges and fracture seams |
| eos_332 | Acid | Asymmetric liquid teardrop and viscous splash |
| eos_353 | Aeroblast | Differently wound compressed air helices |
| eos_241 | Hyper Voice | Advancing corrugated pressure bells |
| eos_508 | Aura Sphere | Tilted folded energy shells and aura wake |
| eos_530 | Bug Buzz | Flapping veined membranes and resonance |
| eos_216 | Night Echo | Spatial curling spectral ribbons |
| eos_436 | Dark Pulse | Tilted interrupted scythes and eclipse pulse |
| eos_475 | Gyro Ball | Three articulated metal bands and core |
| lib_fairy_3 | Moon Prism | Faceted prism, golden orbit arcs and rays |

Surf also has an inner liquid skin and side closures. Flamethrower's grid was reduced to keep the richer pass below the family cap. Burrow Strike's first spikes were replaced with continuous mounds after visual rejection.

## Status ledger

`my-forever-pet/roadmap/combat-vfx/catalog.json` now contains separate AAA fields for every one of the 589 moves. `aaa-art-direction.json` is the editable record of the 20 current individual iterations; `build_queue.py` carries those statuses into the complete catalog.

| Requirement | Status |
|---|---|
| Existing original implementation preserved | 589/589 |
| Shared living-world runtime path | 589 eligible routes; shared foundation, not individual art |
| Individual new surface iterations integrated | 20/589 |
| New cast/contact evidence | 20 moves / 40 current staged JPGs; A02 evidence retained |
| New individual iterations visually inspected | 20/589; all require revision |
| Artistically approved for this remaster | 0/589 |
| Physical Android performance validation | 0/589 |

## Modified files

- `godot-arcade/combat_vfx_phenomena.gd`: first six surface choreographies and refinements.
- `godot-arcade/combat_vfx_sculpted.gd`: 14 further individual compositions.
- `godot-arcade/combat_vfx_3d.gd`: runtime dispatch, revision 6.
- `godot-arcade/capture_combat_vfx.gd`: clear world residue between staged moves.
- `roadmap/combat-vfx/aaa-art-direction.json`, `build_queue.py`, `catalog.json`: individual status source and full 589-move ledger.
- Both VFX-review and Android workflows: accept measured geometry peaks instead of pinning an old value; verify revision 6.
- `roadmap/combat-vfx/review-a03-r6/`: 40 current original JPGs, contact sheet, capture metadata, logs and SHA256 inventory; A02 evidence retained.
- Review workflow now records the 20 new iterations across 18 families.
- `godot-arcade/benchmark_combat_vfx.gd`: reproducible synthetic CPU submission probe.
- `roadmap/combat-vfx/tools/check_wave_surface_cache.py`: exact buffer comparison with the published A03 source.
- `roadmap/combat-vfx/review-a04-r6/`: MP4, metadata, frame-sequence images, before/after CPU reports, cache-equivalence log and SHA256 manifest.
- `godot-arcade/dungeon_view.gd` and `test_combat_vfx_3d.gd`: remove obsolete opaque ring from 3D casts and cover the 589-move startup path.
- `roadmap/combat-vfx/review-a05-r6/`: 12 additional current source-tree captures plus metadata, logs and hashes.
- This progress file, `roadmap/combat-vfx/README.md` and `AAA_HANDOFF.md`.

All relative paths above are within `my-forever-pet` unless they name a workflow.

## Validation results

Local Godot 4.7.2:
- Full catalog: 589 moves / 18 families / 8 directions / 47,120 samples and checks, zero failures.
- Reference-six geometry/lifecycle: PASS.
- World-reaction scheduler: 18 families / 3 biomes / wave and tile caps / cleanup: PASS.
- Existing cast timeline: four scenarios, six attempts, expected confirmed meshes 2, reactions 2, zero failures.
- Visible GL Compatibility (Mesa llvmpipe): 20 moves / 40 staged JPGs, no script/shader errors.
- A02 revision 6: [VFX review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46336352062). A03 on `5402027`: [VFX review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46337353697). A04 geometry/timing/cache/CPU step passed on Godot 4.4.1; the full render workflow is still running. A05 CI started on `d43005470500898d2ae04b4ae1cf4ca4d7ca628d`: VFX review run [46338543619](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46338543619); not yet certified at this checkpoint.

VFX-A01 CI on `7a8a313`: [review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46333571812). It produced 589 move / 1,178 image captures and an 18-family staged showcase. Artifact `15339346539`, expires 2027-02-28. It was downloaded and 18 contact stills plus three full-size stills inspected; those are baseline evidence, not new AAA art approvals. Their capture metadata says no authored biome meshes and no physical Android capture.

## A04 source and motion checks

- Rendered source: `54020274511982ecdc38290b54e4190a7679cf48`; actual staged Godot motion, 20 moves / 18 families / 988 frames / 41.17 seconds at 24 fps, 0.25x playback. Video and capture metadata are in `review-a04-r6/`.
- Cache comparison: 128 cases across eight directions, phases and hit/miss outcomes; exact hashes of vertex, normal, color, UV and phase buffers; zero differences.
- Cached phenomena blob: `941344fcc62ed5f5c187b53e5dc4a821d783b57f`.

## Performance measurements

Local catalog sampled peak: **6,600 vertices**, below the 7,200 per-family cap in this sample. This is geometry, not an FPS measurement. Combined cap remains 24,000/frame, with 2,400 reserved when world reactions exist. No real-time device FPS, frame-pacing, memory, battery or thermal measurement has been made. Software-rendered captures are not an Android benchmark.

CPU observations (Godot 4.7.2 headless, Xeon 8573C, 96 samples after 16 warmups): Surf median 13.358 ms before and 6.966 ms after caching; 20-cast median 20.338 / 19.335 ms; synthetic 32-cast plus 32 ground waves median 30.258 / 28.262 ms. Another software-rendered capture was active, so these are not controlled causal comparisons. Raw results are committed. The cost is still material, and no mobile performance pass is claimed.

## Pending attacks and known issues

- 569 moves have not yet received individual redesigns in this remaster. All 589 still need final artistic acceptance.
- All 20 new iterations need further material/volume and motion review. Several secondary-family cast silhouettes remain tiny or faint; the former solid gold contact marker was suppressed in A05, exposing several weak impacts that still need redesign. Surf still looks thin from the side; Burrow Strike repeats mechanical seams. Do not expand these shortcomings through the remaining catalog.
- The staged dungeon has no authored biome meshes; terrain/vegetation response and shader lighting need a separate real-biome capture.
- Custom sounds are pending. Existing timing and sounds are preserved.
- No Blender-authored attack asset has been added in this batch. Current surfaces are editable procedural meshes in the live game renderer.
- A05 Android workflow is queued; A04 was cancelled while queued. An earlier baseline failed before export. Check actual run/artifact results before claiming a new APK. No physical device tests were performed.
- Prior full-catalog Actions artifacts expire; the new 20-move evidence in this commit is durable source-tree content.

## Exact next development task

VFX-A06: verify the A05 remote source and CI, record its exact SHA, and refine the current 20 before expanding more IDs. Priorities: Surf water mass/foam and natural collapse; Twister floor contrast; repeated ground seams; recognizable metal/prism detail; and stronger individually composed secondary-family impacts now that the opaque ring is gone. Capture A05+ motion and real-biome vegetation/surface responses. Add individually authored audio, measure physical Android performance, and continue the remaining 569 in coherent committed batches. No attack is artistically approved yet.
