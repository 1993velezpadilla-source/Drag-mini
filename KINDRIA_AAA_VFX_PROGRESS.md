# KINDRIA — AAA VFX Progress

Updated: 2026-11-29 (America/Puerto_Rico)  
Repository: `1993velezpadilla-source/Drag-mini`  
Branch: `feature/kindria-v27-1-validation`  
PR: [#17](https://github.com/1993velezpadilla-source/Drag-mini/pull/17) — open, draft  
Latest verified source baseline: `a9562511c8f79c5dbec4dc20dade8c0ef4ebfab9`

## Current phase

The source and evidence audit is complete. The AAA Living World and Combat VFX Remaster is beginning with its tracking baseline; no attack or Blender asset was changed in this checkpoint.

## Baseline already present in GitHub

- The runtime catalog contains **589 moves across 18 families**, routed through the V30.11 real-time 3D renderer.
- The current implementation has six reference choreographies, twelve additional hero choreographies and 571 semantic recipes. Those 571 routes use shared code across 37 forms and family materials; unique recipe IDs do not establish 589 individually authored or approved attacks.
- Revision 5 records **0/589 artistically approved**. Preserve the six earlier revision-2 reference approvals as historical status only.
- The VFX CI artifact for source `a956251` contains 589 move IDs and exactly 1,178 cast/contact images. The archive was checked against the capture manifest: no missing or extra IDs. [Workflow and artifact](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46325841276) — artifact ID `15335931936`, 121,692,530 bytes, expires 2027-02-27.
- The capture metadata says the images are staged renders, do not use authored biome meshes, and are not physical Android captures. The gallery was spot-checked; effects are often small and low-contrast. This is evidence, not artistic approval.
- The renderer currently builds procedural mesh buffers in GDScript and has five shared family shaders. The active branch contains no committed attack `.blend` or `.glb` source assets. The existing Blender whip pilot writes its generated files to a CI temporary directory.
- Legacy environmental residue exists in `dungeon_view.gd`, but the remastered 3D cast path does not yet send confirmed affected tiles through a biome-aware reaction system.
- The current geometry tests report 47,120 checks with zero failures and a sampled peak of 5,514 vertices. Configured budgets are 7,200 vertices per family and 24,000 per frame. These are CI geometry results, not Android frame-rate measurements.
- The Android workflow for this source stopped at `KINDRIA_SECONDARY_PACK textures=0 bytes=0 failures=1`, before reaching the APK export command. No APK was produced. [Workflow run](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46325841285)

## Status ledger

| Requirement | Current count/status |
|---|---|
| Original 589-move catalog routed to 3D | 589/589, pre-existing |
| New AAA 3D foundation | 0/589 |
| Individually redesigned for this remaster | 0/589 |
| Runtime routed through existing 3D renderer | 589/589, pre-existing |
| New living-world reaction integration | 0/589 |
| Revision-5 capture evidence | 589 move IDs / 1,178 cast-contact images |
| Per-move artistic review in revision 5 | 0/589 formally reviewed |
| Artistic approvals in revision 5 | 0/589 |
| Physical Android visual/performance validation | 0/589 |

## Completed improvements in this session

- Fetched the latest branch head and confirmed PR #17 remains open and draft.
- Audited the VFX renderer, move recipes, shaders, Blender scripts, roadmap, CI and capture metadata.
- Verified the full-catalog artifact contains a cast/contact pair for every listed move ID.
- Created this durable status and handoff record. No gameplay or attack assets were changed.

## Implemented attacks

The existing renderer has technical routes for all 589 move IDs. The six reference and twelve hero choreographies are explicit existing implementations; the other 571 are shared-form semantic recipes. None is being called final AAA art from this status.

## Visually reviewed attacks

No revision-5 move has formal artistic approval. The current sample gallery was inspected for readability; it confirmed that the present pass does not meet the requested final visual standard.

## Pending attacks and known issues

- Redesign and individually review all 589 attacks across all 18 families.
- Add attack-by-attack status fields for original implementation, foundation upgrade, artistic redesign, runtime integration, technical validation, captured evidence, artistic review/approval and mobile performance.
- Add a bounded, cosmetic, biome-aware event path that receives the actual move, direction, affected tiles and confirmed outcomes. It must not change damage, status, terrain topology or turn timing.
- Commit editable Blender source and export tooling for any authored models; keep runtime animation and Godot integration source editable in this branch.
- Reconcile the README's revision-5 gallery links with the files actually committed. The current full-catalog captures are in a time-limited Actions artifact, not the source tree.
- Restore the Android packaging workflow past its secondary-pack failure before claiming an APK or device-ready performance result.
- Capture and evaluate actual in-engine motion, then record mobile frame pacing, memory and thermal results on a physical device when available.

## Performance measurements

- CI geometry sample: peak 5,514 vertices; configured cap 24,000 vertices per frame.
- Physical Android FPS, frame pacing, GPU, memory, battery and sustained thermal measurements: **not measured**.

## Validation results

- VFX review workflow on source `a956251`: passed; produced the verified 589-move/1,178-image artifact.
- Current-head geometry/catalog validation: 47,120 checks, zero failures; sampled peak 5,514 vertices.
- Android test workflow: failed before APK export at the secondary-pack assertion described above.
- Physical Android visual or performance validation: not performed.

## Exact next development task

**VFX-A01 — living-world foundation:** add a bounded cosmetic reaction scheduler for the 3D cast pipeline, keyed by move ID, family, actual affected tiles, biome and confirmed hit results. Preserve eight-direction aiming and all gameplay rules. Add focused regression coverage for misses/blocks, multi-hit timing, tile/range alignment, crowded casts, budgets and cleanup. Then build the first 18-family artistic batch and continue through the remaining move catalog in committed batches. Keep visual approval and Android performance as separate statuses.
