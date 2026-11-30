# KINDRIA — AAA VFX Progress

Updated: 2026-11-29 (America/Puerto_Rico)  
Repository: `1993velezpadilla-source/Drag-mini`  
Branch: `feature/kindria-v27-1-validation`  
PR: [#17](https://github.com/1993velezpadilla-source/Drag-mini/pull/17) — open, draft  
Latest verified source baseline before this milestone: `af484a4decbf771991047a4758081123d8e40e9f`  
Milestone source SHA: `7a8a313e6ccc75a3c15b40a00bf69664713a5b0b` (published; Actions running)

## Current phase

**VFX-A01 — Living-world reaction foundation.** A bounded cosmetic reaction path has been integrated into the existing 3D combat renderer and actual dungeon cast-wave dispatch. The milestone is being published; GitHub Actions validation is pending. No Blender asset or individual attack redesign is included in this milestone.

## Completed improvements

- Added a capped scheduler for confirmed damage, status and healing outcomes. Miss-only and blocked-only rows produce no world reaction.
- Routed eligible remastered moves through the shared reaction path with move ID, elemental family, biome, confirmed tiles and per-wave age.
- Added a single batched ground-reaction mesh with family silhouettes and Whisperwood, Coral Depths and Starfall Isles variations.
- Reserved at most 2,400 vertices for reactions inside the existing 24,000 combined frame geometry cap. The scheduler caps at 32 active waves and 24 affected tiles per wave; entries expire after 0.48 seconds.
- Kept the system cosmetic: it does not write to move results, terrain, dungeon topology, status, turn order or damage.

## Modified files

- `my-forever-pet/godot-arcade/combat_vfx_world_reactions.gd` — bounded scheduler.
- `my-forever-pet/godot-arcade/combat_vfx_3d.gd` — batched world mesh and geometry budget.
- `my-forever-pet/godot-arcade/dungeon_view.gd` — confirmed-wave and biome integration.
- `my-forever-pet/godot-arcade/test_combat_vfx_world_reactions.gd` — scheduler, tile mapping, family, biome, timing, caps and cleanup coverage.
- `.github/workflows/kindria-combat-vfx-review.yml` — run the new regression.
- `.github/workflows/kindria-android-test-apk.yml` — include new scripts in parser checks.
- `KINDRIA_AAA_VFX_PROGRESS.md` — durable handoff.

## Attack status

| Requirement | Current count/status |
|---|---|
| Original 589-move catalog routed to the remastered renderer | 589/589, pre-existing |
| Moves eligible for confirmed world-reaction routing | 589/589 by shared runtime path; CI pending |
| Individual attack redesigns completed for this remaster | 0/589 |
| Individually redesigned attacks visually reviewed | 0/589 |
| Artistic approvals in this remaster | 0/589 |
| Physical Android visual/performance validation | 0/589 |

The world-reaction layer is shared environmental feedback. It does **not** count as 589 individually authored attacks or an attack-art approval.

## Implemented attacks

**None individually redesigned in VFX-A01.** The milestone adds the reusable world-reaction foundation for successful outcomes across the existing catalog. The existing six reference choreographies, twelve hero choreographies and 571 shared-form recipes remain their prior implementations and are not represented as finished AAA art.

## Visually reviewed attacks

No new in-engine gameplay capture has been visually reviewed in this milestone. The previous revision-5 gallery was spot-checked and showed effects that remain too small and low-contrast for final art direction. No attacks are artistically approved.

## Pending attacks and known issues

- Validate this code on GitHub Actions and fix any parse, integration or geometry-budget failures.
- Redesign and individually review all 589 attacks across all 18 families, including attack-specific shape, material, animation, impact, sound and environmental response.
- Improve underlying authored 3D models, shaders and materials; this milestone adds no Blender-authored assets.
- Capture actual in-engine cast and impact motion; the prior 589-image artifact is staged evidence, not physical Android gameplay.
- Add per-attack statuses for implementation preserved, 3D foundation, individual redesign, runtime integration, technical validation, evidence, artistic review/approval and mobile performance.
- Reconcile roadmap gallery links with files actually committed. The previous full-catalog capture set is in a time-limited Actions artifact, not the source tree.
- Restore Android packaging past its existing secondary-pack failure before claiming a new APK or device-ready performance.
- Measure frame pacing, memory and thermal behavior on a physical Android device.

## Performance measurements

- World-reaction geometry cap: **2,400 vertices/frame**, configured, not yet CI-validated.
- Combined renderer cap: **24,000 vertices/frame**, existing configured budget.
- Scheduler caps: **32 active waves**, **24 tiles per wave**, **0.48-second lifetime**.
- This milestone has no new Android FPS, frame pacing, memory, battery or thermal measurements.
- Prior CI geometry sample: 47,120 checks, zero failures, peak 5,514 vertices; this is not an Android benchmark.

## Validation results

- New VFX-A01 regression: added, awaiting GitHub Actions.
- Previous VFX review source `a956251`: passed and produced the checked 589-move / 1,178-image artifact. [Workflow](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46325841276).
- Previous Android test workflow stopped before APK export at `KINDRIA_SECONDARY_PACK textures=0 bytes=0 failures=1`. [Workflow](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46325841285).
- Physical Android visual or performance validation: not performed.

## Latest relevant commit SHA

`7a8a313e6ccc75a3c15b40a00bf69664713a5b0b` — VFX-A01 implementation commit, confirmed on the remote branch and attached to open draft PR #17. Relevant validation workflows are running.

## Exact next development task

**VFX-A01-QA:** verify the VFX review workflow and script-parser jobs on the pushed milestone; inspect their logs and correct every failure. After they pass, start the first attack-specific remaster batch with representative moves across all 18 families, then continue in committed batches until all 589 have individual artistic treatments. Do not mark technical success as visual approval.
