# KINDRIA — AAA VFX Progress

Updated: 2026-11-30 (America/Puerto_Rico)
Repository: `1993velezpadilla-source/Drag-mini`
Branch: `feature/kindria-v27-1-validation`
PR #17: open, draft. No merge or release.
Latest verified implementation SHA: `d53edd5f79a2239c99207929d6d6081475df1fc4` — A17 / R8 Twister and Moon Prism impact-presence revision; all three authored-biome jobs passed. This evidence checkpoint preserves the original R8 captures.
Previous implementation checkpoints: A02 `9614246`, A03 `5402027`, A04 `ea53d2f`.
This checkpoint: A09 source, with R7 attack art unchanged. A07/A08/A09 source and local validation records are published. Review and Android CI remain pending as listed below. PR #17 remains open and draft.

## Current phase

A06 refines three existing individual iterations: Surf, Twister and Moon Prism. Surf has a filled lower volume, independently sampled inner normals and a folding contact crest. Twister has an advected-density wind material with interior shading. Moon Prism now uses bevel/table/belt facets, a pearlescent material, six fragments and folded ground rays. Their cosmetic contact tails are 0.24 / 0.20 / 0.24 seconds; actual ledger dispatch, actor pose and gameplay turn/input clocks remain unchanged and were checked separately.

The capture tool now accepts all eight directions and three biome IDs. It chooses existing open floor tiles and checks the staged target, correcting a wall-occlusion error found during review. The full eight-direction set and all three biome palette variants are now captured for these three moves: 60 staged JPGs total. These scenes still lack authored biome meshes and do not establish real-biome visual acceptance. The source still has only 20 individual iterations across 18 families; 569 await individual redesign. No artistic approvals.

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

## Revision 7 review

- Surf: lower volume improved, but the silhouette still needs richer breaking foam.
- Twister: shaded density added; the lower funnel can still lose floor contrast.
- Moon Prism: readable bevelled fragments, but still crown-like and too slight for final impact art.
- All three were inspected in E/NW/S staged views; approval remains false.
- `catalog.json` now preserves per-move visual revisions: these three are R7, the other 17 individual iterations remain R6.

## Status ledger

`my-forever-pet/roadmap/combat-vfx/catalog.json` now contains separate AAA fields for every one of the 589 moves. `aaa-art-direction.json` is the editable record of the 20 current individual iterations; `build_queue.py` carries those statuses into the complete catalog.

| Requirement | Status |
|---|---|
| Existing original implementation preserved | 589/589 |
| Shared living-world runtime path | 589 eligible routes; shared foundation, not individual art |
| Individual new surface iterations integrated | 20/589 |
| New cast/contact evidence | R7: 3 moves / 3 directions / 18 JPGs; prior R6 evidence retained |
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
- R7: `combat_vfx_phenomena.gd`, `combat_vfx_sculpted.gd`, `combat_vfx_surface.gdshader`, renderer revision, capture direction/biome/open-floor tooling, timeline coverage, workflows and per-move catalog revisions.
- `roadmap/combat-vfx/review-a06-r7/`: 18 original JPGs, contact sheet, metadata, logs and SHA256 manifest.
- This progress file, `roadmap/combat-vfx/README.md` and `AAA_HANDOFF.md`.

All relative paths above are within `my-forever-pet` unless they name a workflow.

## Validation results

Local Godot 4.7.2 on A06:
- Full catalog: 589 moves / 18 families / 8 directions / 47,120 samples and checks, zero failures.
- Reference-six geometry/lifecycle: PASS.
- World-reaction scheduler: prior PASS (18 families / 3 biomes / caps / cleanup); unchanged, not rerun in A06.
- Existing cast timeline: seven scenarios, nine attempts, expected confirmed meshes 5, reactions 2, zero failures.
- Visible GL Compatibility (Mesa llvmpipe): three R7 moves / E,NW,S / 18 staged JPGs; no script/shader errors. Some teardown runs warned about ObjectDB instances; a repeated verbose three-move capture did not reproduce it. The warning is unresolved, not called fixed.
- A05 on `d430054`: [VFX review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46338543619), plus smoke, integration and presentation regression passed. Android export was still running at the start of this session.
- Historical A04 cache regression: 128 cases / five attributes, zero differences. Both R6 sources are now pinned; this check is not R7 art equivalence.
- A06 CI on `22b86a4`: smoke and integration PASS; [VFX review](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46340770345) and Android export still running at this QA checkpoint.


VFX-A01 CI on `7a8a313`: [review GREEN](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46333571812). It produced 589 move / 1,178 image captures and an 18-family staged showcase. Artifact `15339346539`, expires 2027-02-28. It was downloaded and 18 contact stills plus three full-size stills inspected; those are baseline evidence, not new AAA art approvals. Their capture metadata says no authored biome meshes and no physical Android capture.

## A04 source and motion checks

- Rendered source: `54020274511982ecdc38290b54e4190a7679cf48`; actual staged Godot motion, 20 moves / 18 families / 988 frames / 41.17 seconds at 24 fps, 0.25x playback. Video and capture metadata are in `review-a04-r6/`.
- Historical R6 cache comparison (not R7 geometry): 128 cases across eight directions, phases and hit/miss outcomes; exact hashes of vertex, normal, color, UV and phase buffers; zero differences.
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
- Android export status needs a fresh run/artifact check before claiming an APK; no physical device tests were performed.
- Prior full-catalog Actions artifacts expire; the new 20-move evidence in this commit is durable source-tree content.

## A06 extended QA evidence

VFX CI source filters now exclude generated review folders and documentation; source/shader/capture/tooling and root catalog JSON changes still trigger validation. This avoids repeating the full 589-move render for evidence-only uploads.

`review-a06-r7/extended/` contains 42 additional JPGs, per-run metadata/logs, a 150-frame / 6.25-second / 0.25x staged motion proof, verbose teardown log and SHA256 manifest. Exact render source: `22b86a44c293ff53b813ae74a4ab1ba5d6aa024e`. The model/material art review is still open.

## Prior A06 next task

A07: verify A06 CI completion, then connect the confirmed world-reaction scheduler to the existing forest/kelp/water shader response inputs. Inspection found they still read only legacy `fx_residues`, bypassed by remastered casts. Keep response sites inside confirmed cells, bounded for simultaneous effects, and gameplay-neutral. Add a targeted material binding regression. Generate/review existing authored biome assets through the project's Blender source before claiming observed vegetation reactions. Continue current art corrections and investigate the intermittent teardown warning; no artistic or Android performance approval yet.

## A07 — confirmed biome material bindings (2026-11-30)

Resumed from remote `56f27815a47e8ecbc28d9cc742b5cc9188a95922`. A06 review 46340770345, smoke and integration all completed successfully. Android run 46340770316 failed before export: `KINDRIA_SECONDARY_PACK textures=0 bytes=0 failures=1`. The baker assumes legacy attack sprites still exist; investigate independently rather than claiming an APK.

The existing forest foliage, kelp, stream, pool foam, falling water and falling foam shaders now receive up to four confirmed-cell responses from `combat_vfx_world`. Sites coalesce repeated contacts, prefer strong nearby cells, expire with scheduler time and are isolated by biome. A 0.68-unit radius remains inside each confirmed 1.4-unit cell. Existing legacy response inputs coexist. Shared family/biome colors come from the renderer. All changes are cosmetic.

Local Godot 4.7.2: material binding regression PASS (six material types, four slots, confirmed-cell restriction, miss/blocked, duplicate cells, expiry, biome isolation and gameplay state); existing world-reaction regression PASS; existing timeline seven scenarios PASS. Shader parser check PASS. Visible authored-biome response has not yet been captured; no new visual or physical Android approval. CI checks are pending for this source commit.

Next: correct the obsolete nonempty secondary sprite pack assumption, retain packaging integrity checks, then generate authored biome GLBs and inspect shader response in visible rendering. Art remains 20 individually iterated / 569 individually pending / 0 approved.

## A08 — restore auxiliary bake coverage after 3D migration

A07 source is published at `ad9ebe75e51350f96146c8154180eae9c081387e`. Its smoke, integration and presentation checks passed; review and Android were still running when A08 was prepared.

Recovered the prior unfinished auxiliary-bake source from this environment, inspected it and reran it against current A07 code. The frame baker now samples the actual surviving living-status and charge renderers: 13 palettes, nine charge moves, four phases. This supplies 30 real auxiliary textures (30,720 bytes) while all 589 attacks retain their 3D route. It preserves the nonempty payload and exact APK integrity requirements.

Fresh local pinned Godot 4.4.1: auxiliary regression PASS; complete frame bake PASS (589 IDs / 7,068 frames / 2,266,923 bytes, then 30 auxiliary textures / 30,720 bytes). Actual auxiliary pack reader round trip PASS; material binding regression PASS on 4.4.1. A visible six-material GL compile check was added to review CI; local Xvfb could not bind its display sockets, so visible shader acceptance remains pending CI.

Attempted regeneration of biome GLBs through the unmodified original Blender source. Local Blender 4.3.2 failed at rainbow export because no active object was set for conversion; no authored-biome review is claimed. Next: inspect A08 CI/Android export, correct exporter active-object setup, generate authored biome evidence, continue the pending art revisions. No new artistic approvals or physical Android tests.

## A09 — reproducible Blender export repair

A08 is remotely published at `22b5d523ac1a57f3f8fb4c6f14ad1ab30db1e21d`. Fixed the exporter by choosing an actual selected mesh/curve as the active conversion object. The complete existing generator now finishes on Blender 4.3.2. Its independent GLB audit passes for 106 assets, checking embedded payloads, triangle caps, finite bounds, materials and exact metrics. Audit hashes and logs are preserved in `review-a09-export/`; the generator remains the editable model source. Generated binary files are reproducible build intermediates, not newly artistically approved assets. No new authored-biome capture was completed.

Pinned Godot 4.4.1 timeline recheck also passes after A08 (seven scenarios / zero failures). A07/A08 remote VFX reviews and Android jobs still require completion inspection. Next: check A08/A09 CI, especially the new visible six-material compiler fixture and the full repaired auxiliary bake; inspect the actual authored-biome scene and continue Surf/Twister/Moon Prism art corrections. All 589 await final art approval and physical Android validation.

## Final remote checkpoint status

Implementation source: `e2753f5663bd14af0b46fd3769d1c5f68d7bd6a9`, confirmed by authenticated branch read and git fetch/tree comparison.

- A09 smoke [46412733082](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46412733082): success.
- A09 integration [46412733392](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46412733392): success.
- A08 VFX review [46412517749](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46412517749): geometry/lifecycle step passed; visible-material/full-catalog capture step in progress. Do not call the entire review passed yet.
- A09 Android [46412733577](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46412733577): pending behind A07 run 46412072341 (still rendering original home/species assets). The superseded pending A08 APK job was cancelled by workflow concurrency.

Next resume: check these exact Actions and fetch current HEAD; inspect any visible shader or pack failures, then obtain authored-biome captures and continue art corrections. Local auxiliary/frame-bake/pack-verifier and 106-model audit passed. No APK or new art acceptance is claimed.

## A10 — eliminate empty-material capture errors and false-green gates

Resumed remote `aba8136a55b09164333854ed172b4388b4af8758`. A08 review run 46412517749 reported success, but its downloadable job log contains runtime errors in the capture path: assigning an untyped empty Array to `Array[Dictionary]` when no exterior materials exist. That review is not valid error-free capture evidence. The earlier PASS-only interpretation is withdrawn.

The empty-material branch now constructs its typed array directly, then fills it only when materials exist. Targeted regression exercises the formerly failing branch before creating materials. Review and Android workflow error guards now use explicit `if grep ...; then exit 1; fi` statements, since negated grep commands bypass shell errexit. This makes script/shader errors fail their step even if a capture prints PASS later.

Fresh pinned Godot 4.4.1: material regression and seven-scenario timeline PASS with error-free logs. Strict guard rejection was checked with an injected error log. A10 remote CI remains pending. Next: verify corrected visible capture, generate actual authored-biome capture evidence, then continue art revisions. Android A09 remains queued behind the older A07 job at this checkpoint. No new APK or artistic approval.

## A11 — authored-biome capture gate

A10 source is remotely published at `a0bb71dc603fda64f187d222a52e0d9dcd792997`. Its smoke, integration and presentation regression passed; strict VFX review is running.

Added a separate three-biome visible review job. It regenerates original GLBs with the repaired Blender source, audits them, imports them with pinned Godot 4.4.1, and captures Surf/Twister/Moon Prism on the actual game camera. `--require-biome-assets` rejects absent/uninstantiated scenery and missing forest/reef animated materials. Metadata records biome-specific model presence, batch count, bound material names, confirmed response-site samples and exact CI source. Six images per biome plus SHA256 manifest and logs are uploaded as 90-day Actions artifacts; these still require inspection and durable selected-image backup after completion. No visual acceptance is inferred from image counts or bindings.

Local validation: pinned 4.4.1 capture parser check PASS; workflow YAML parses and all three biome asset paths exist in the generator. The new remote capture job has not yet run at this source-preparation checkpoint. Next: inspect A10 strict CI, then A11 authored-biome captures/logs and preserve reviewed original images before continuing individual art changes. Full art remains 20 individually iterated / 569 pending / 0 approved. Physical Android remains unvalidated.

## A12 — use actual GL texture storage during authored model import

A11 biome run 46414262539 stopped before capture. Original artifact 15375943245 was downloaded and its import log inspected: `texture_2d_get` in `servers/rendering/dummy/storage/texture_storage.h:107` reports null texture handles during headless editor import. The model generator/audit completed successfully. The review job now imports under Xvfb with the same real GL Compatibility renderer used for capture; strict error rejection remains enabled. This is a renderer-path correction, pending remote confirmation, not a claim that the captures passed.

Original failure evidence: https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46414262539/artifacts/15375943245 (expires 2027-02-28). Small diagnostic excerpt retained in `review-a12-import/`. Next: inspect A12 import and capture jobs, download/review/save originals if they complete, and address any genuine shader or scene errors. A10 strict VFX review and Android queue also need fresh checks.

## A13 — CPU texture compression for software-rendered biome evidence

A12 source `957ea9b838aaf29433f252fc2d21a86852e53ff9` failed during visible import with `VK_KHR_surface` unavailable (job 141834300252 / run 46414703918). Pinned Godot 4.4.1 binary inspection and its project-setting probe confirm `rendering/textures/vram_compression/compress_with_gpu` exists. Godot 4.4 documentation also describes the setting and `override.cfg`: https://docs.godotengine.org/en/4.4/classes/class_projectsettings.html .

The biome review workflow now writes an explicit, review-only CPU compression override before import. Visible GL rendering remains in use and all script/shader error guards remain strict. Capture metadata records `import_gpu_compression`, and artifact verification requires false; the override is included in evidence. This is a prepared fix pending the new remote import/capture result. No visual success or image approval is claimed yet.

## A14 — verify the software Vulkan device used during editor import

A13 source `fd1b8cb87b62afb4a2a73110d5bddc4d0c80dbff` still reported missing `VK_KHR_surface` during import. Artifact 15376496059 was downloaded; the uploaded override confirms CPU compression was enabled, so that change alone did not eliminate Godot's extra Vulkan initialization. Actual GL output identifies llvmpipe; no capture was reached.

The review job now installs Mesa Vulkan tooling, explicitly selects the Lavapipe ICD and verifies `VK_KHR_surface` with `vulkaninfo` before attempting import. The probe log is retained in the artifact. Strict import/capture error checks remain. This is pending a fresh runner result. A10 strict VFX review completed successfully: 589-move/1,178-image staged catalog plus 20-move/988-frame movie, zero actual script/shader error lines in downloaded job logs.

## A15 — correct editor setting precedence using pinned upstream source

A14 successfully verified `VK_KHR_surface`, then import teardown failed in RenderingDevice::finalize on the wrong thread. The preceding CPU override was ineffective for import: Godot 4.4.1 `main/main.cpp:1852` calls ProjectSettings::setup(..., editor), whose fourth argument is `p_ignore_override`; `core/config/project_settings.cpp` only reads override.cfg when that argument is false. A runtime setting probe therefore did not validate editor import settings. This explains the earlier failed CPU workaround.

The review workflow now inserts the CPU-compression setting into its disposable checkout's project.godot before starting the editor. The repository's application config is unchanged. The exact config diff and resulting file are uploaded with evidence, and capture metadata still asserts CPU compression. Original upstream source was inspected via authenticated GitHub fetch at tag `4.4.1-stable`. This fix is pending fresh CI confirmation; no biome captures are yet accepted.

## A16 — authored-biome evidence verified and preserved

A15 run 46416667983 passed all three biome jobs. Downloaded the original artifacts, verified 18 JPG byte counts and SHA256 hashes, checked their exact source `1fef185111c3129e057f1dbab90942e679ca3242`, and inspected nine contact stills. Originals, metadata, manifests and visible logs are committed in `review-a15-biomes/`. Scene batches: forest 770, reef 507, star 579. Actual scenery and material bindings are present; visible log files have no script/shader errors.

Art review: Surf's curl is readable but needs more breaking foam; Twister is faint; Moon Prism remains small/crown-like; the star biome's golden floor pattern competes with impacts. No new approvals. Still images/binding samples do not prove animated foliage response, especially when confirmed sites are on bare floor. Next: target a motion capture of nearby authored foliage/water, then improve Twister contrast and Moon Prism impact presence with before/after evidence. Do not expand the remaining catalog using these unresolved silhouettes. APK source A10 remains subject to its ongoing Android workflow; no physical device measurement.

## A17 / R8 — confirmed Twister volume and lunar burst presence

Resumed verified remote `508621e28d783f2946ea6cbb271c5480e81e1865`. The R7 Android build on source `a0bb71dc603fda64f187d222a52e0d9dcd792997` completed successfully: run 46413992515, artifact 15377687294, Android ARM64 V30.11, expires 2027-02-28. This is the R7 APK, not the new R8 source and not a physical-device performance result.

Twister previously rendered its complete funnel only during launch; confirmed impact-only rendering reduced it to small lines/rings. R8 retains the full funnel during its existing 0.20-second cosmetic dissipation, anchored at the confirmed cell, with a fade over that lifetime. Denser broken sheets and stronger filaments improve contrast. Fire Spin retains its prior rendering values.

Moon Prism now has a larger faceted core, alternating raised/outward fragments and three inclined lunar traces. Its existing confirmed outcome, actor, input and 0.24-second cosmetic clocks remain unchanged. Its pearl faces are brighter. Only Twister and Moon Prism are marked individual R8 iterations; Surf remains R7 and the other 17 retain their own revisions. Total remains 20 individually iterated and 0 approved.

Local pinned Godot 4.4.1: catalog 589 moves / 47,120 samples/checks / 6,600 sampled peak vertices / zero failures; timeline seven scenarios PASS; targeted midlife presence/expiry check PASS for both confirmed impacts. The full-catalog sample covers geometry, not artistic acceptance or phone FPS. New shader/real-biome comparisons are pending CI, using A15's source-preserved R7 originals as the before images. Next: download R8 biome evidence, inspect cast/contact plus motion, retain originals and record whether further revision is needed. Nearby foliage response motion remains pending.

## A18 — R8 originals inspected and preserved

Source `d53edd5f79a2239c99207929d6d6081475df1fc4`; run 46418607493 passed all three biomes. Downloaded and verified 18 original images, source stamps and SHA256 manifests; preserved them under `review-a17-r8/`. Six Twister/Moon Prism contact views were inspected against R7. Twister's complete impact funnel now reads clearly, but remains translucent. Moon Prism has broader multi-height fragments/core, but still needs stronger material identity and motion review; star floor decoration competes. Both remain revision-required and unapproved. Source count stays 20 individual iterations, 569 pending, 0 approved.

Next: obtain/review the R8 twenty-move motion artifact when strict VFX CI finishes, then refine density/facets and the competing star floor presentation. Nearby foliage/water response motion is also pending. R7 APK V30.11 remains available from run 46413992515, artifact 15377687294; R8 APK run 46418607602 is separate and still requires a fresh completion/provenance check.

## A19 — Fire family remaster, first implementation checkpoint (validation pending)

Source changes: `99bbb77879e8940246c96c55e5c5cf11fabfed3c` (Flamethrower / Fire Spin geometry), `3f6fc7879f82b47f2b0a12f94c38507599763d3a` (fire shader), `a4c280bc2a07a5ec58a16818770336dae0747627` (cosmetic tails), `76a7c4c46aea8853eb3332bce70a3c9aab8d18e9` (presence regressions), `73dcaaaacde7b6a776c43b305ff2e7133139cefb` (strict CI marker).

User direction: complete and review one elemental class at a time; individual silhouettes/choreography, readable timing, elemental audio, environmental response, original 3D volume and materials. Fire first: catalog contains 23 Fire recipes. This checkpoint improves two existing individual designs, not 23 finished moves. Flamethrower now has a wider turbulent three-layer jet, hot core, curling tongues, traveling embers and tall impact plumes. Fire Spin retains the burning funnel during confirmed impact. Their cosmetic impact lifetimes are 0.34s and 0.38s; gameplay clocks are untouched by these edits. Fire material gains hot/cool contrast, additional turbulent filament modulation and denser edge coverage. Existing geometry budgets stay unchanged. Added midlife vertical-volume, budget and expiry checks to the existing presence regression. The current R8 revision number is retained until new capture metadata is coordinated; A18 originals remain valid only for their original SHA.

No new CI result, visible capture, sound redesign, physical Android performance measurement or artistic approval is claimed. No increase to individually redesigned count (20/589; 569 pending; 0 approved). Next: certify A19 on pinned Godot, capture Fire Spin / Flamethrower at real speed across the three biomes, then individually author the remaining Fire recipes (23 total), sound cues and localized world response. Review the whole Fire family before starting Water. Preserve each completed checkpoint on the existing branch.

## A20 — Fire individual choreography and original Foley (6/23 first-pass, review pending)

A20 builds on A19. Four new independent choreographies (Ember, Fire Blast, Eruption, Heat Wave) implemented in `5d91b4d`. Six original launch/impact Foley pairs (including Flamethrower and Fire Spin) with three deterministic variants per phase are implemented in `58ae9ee` and integrated into live combat and the offline PCM bake in `4326dc8`. Confirmed cosmetic tails match impact cue durations (0.22–0.44s; `09b4516`); no turn clock or combat outcome changes. The new regression (`cc81ed9`) checks eight impact lifetimes/geometry budgets/expiry, six unique design labels and 36 deterministic, distinct, non-silent, unclipped samples with zero endpoints. Strict review and Android workflows enforce it; motion capture expanded to 24 individual attacks (`cde4e3b`, `5be4337`). Catalog/authoring records updated to 24/589 individually implemented, 565 pending, 0 artistically approved. Fire: 6/23 first-pass, 17 remaining.

Verified GitHub runs: smoke and integration passed for geometry source `5d91b4d` (46422084296 / 46422084186); integration and presentation performance passed for audio integration `4326dc8` (46422245812 / 46422245625). Latest expanded strict review 46422400726 and APK 46422410891 are pending at time of writing. Earlier green results do not certify later edits. R8 global capture schema remains unchanged; exact source SHA identifies the new work. No claim of listening, artistic approval, actual real-time lighting cast onto scenery, physical Android FPS, or new environmental shader motion. Next: check the strict CI/audio/Android results, capture and audition each of the six fire attacks at real speed, fix observed issues, then author the remaining 17 individually (including contact, support and weather attacks) and review the entire family before Water.

## A21 — Fire contact choreography and Foley (10/23 first pass, approval pending)

Four additional individual fire contact effects: Fire Punch (forged knuckles), Blaze Kick (sweeping heel), Fire Fang (closing paired jaws), Flare Blitz (body comet). Code `ca03c53`, independent launch/impact Foley `b494466`, cosmetic tails 0.26–0.42s `7559037`. No change to gameplay outcomes or turn clocks. Ten Fire moves now have first-pass independent 3D choreography and 60 PCM variants; 13 Fire moves remain. Overall 28/589 individual implementations, 561 remaining, 0 artistically approved. Regressions expanded to 12 confirmed impact lifecycles and 60 PCM samples; strict review motion capture expanded to 28 individual moves. A20 strict review run 46422400726 passed its geometry/timing/lifecycle step; visible capture still pending when checked. A21 geometry integration passed at `ca03c53` (46422826411); intermediate strict review failed generated queue reproducibility, not a confirmed geometry failure. Queue synchronized to canonical authoring records in `f2b724c` (revalidation required). No claim of new visual inspection, audio listening, authored-biome lighting or physical Android measurement. Next check fresh strict CI and APK, review ten Fire moves in motion/audio, then independently implement remaining Fire recipes before Water.

## A22 — Fire advanced phenomena (14/23 first pass, approval pending)

Four distinct advanced fire choreographies: Blast Burn (radial fire dome), Overheat (compressing white-hot core and thermal release), Lava Plume (molten floor pool and ballistic spatter), Magma Storm (interlocked magma coils). Implementation `e211bdc`; unique launch/impact Foley `35511ce`; synchronized cosmetic impact tails 0.40–0.48s `524ca77`; expanded regressions `907fae3`; strict review and Android gates `e1938f8`, `1c80d54`. Canonical art records and generated queue synchronized `cc50778`, `e9ac5ad`. Fire 14/23 first-pass individual designs, nine remaining; 84 deterministic Foley variants; overall 32/589 individual implementations, 557 remaining, zero artistically approved. A21 corrected review run 46423122360 passed recipe rebuild, geometry/timing/lifecycle, and visible 589-move shader render; 28-move video stage still running when checked. A22 intermediate geometry integration passed at `e211bdc` (46423821231); full current review 46423995902 and Android 46423930376 pending. These are technical checks, not artistic approval or device FPS evidence. Next: verify latest CI, finish remaining Fire recipes individually, then dedicated real-speed review, listening, material/world lighting and terrain reaction review across three biomes. No Water work until Fire is reviewed.

## A23 — Fire signature phenomena (19/23 first pass, approval pending)

Five individually authored signature attacks: Blazing Torrent (three braided flame streams), Cinder Halo (seven orbiting cinders), Cinder Vortex (low inward whirlpool), Ember Dart (slender finned ignition projectile), Nova Bolt (stellar four-arm core, six-ray impact). Source `f0ada4f`; independent launch and impact Foley `17ef93e`; synchronized cosmetic tails 0.19–0.44s `707964c`; 21 impact lifecycle and 114 PCM checks `6fb282e`; review and Android CI gates `d406d12`, `e2b95c7`, `d64b2f5`; canonical queue `f50d335`. Fire now 19/23 individually implemented, 4 remain (Flame Wheel, Sacred Fire, Cinder Curse, Sun Ritual); 37/589 overall, 552 remaining, zero artistic approvals. A21 strict full review 46423122360 completed successfully including visible rendering and 28-move recording. A22 integration 46423995887 passed; A22 full review 46423995902 still running as checked. A23 intermediate geometry integration 46424429502 passed. A23 full review/Android pending. No visual listening, Android FPS or final artistic approval claimed. Next complete the four remaining moves, ensure status effects use their actual status audio phase (not fake damaging impacts), then review the full Fire family in real-speed audiovisual evidence across all three biomes, implement localized world lighting/reactions and fix observed shortcomings before Water.

## A24 — Fire first-pass complete (23/23, no artistic approval yet)

Final four original choreographies: Flame Wheel (vertical rolling six-arc fire tire), Sacred Fire (paired sculpted flame wings), Cinder Curse (converging triangular status seal), Sun Ritual (ascending solar corona). Source `d55cf91`; unique Foley `520a1b6`; cosmetic tails 0.31–0.48s `9422c73`; status moves specifically route to launch/status rather than launch/damage-impact. Full-family coverage, 25 confirmed visual lifecycles and 138 deterministic PCM variants enforced by `6b13cd9` and CI gates. Queue synchronized `29859d2`. Added optional WAV export of all 138 raw authored cues (`2407168`), with CI review artifact upload (`98dee13`) to enable independent listening; not yet verified or auditioned. 23/23 Fire individual first-pass implementations, 41/589 overall, 548 remaining globally, 0 artistic approvals. A22 strict review 46423995902 completed green including visible 589-move render and 32-move motion recording. A23 review 46424643143 passed recipe rebuild, geometry/timing/lifecycle and visible rendering; motion recording in progress. A24 intermediate geometry integration 46425513046 passed. Current full review 46425830083 and APK 46425808040 pending. No claims of listening, device performance, live lighting or final art approval. Next: Fire-only comparative review in real-time across three authored biomes, actual WAV audition, localized dynamic lighting and environmental material/foliage response, fix issues and recertify before any Water work.

## A25 — Whisperwood Living World / Fire contact lighting, first implementation

January 2027 demo scope is one dungeon, Whisperwood only. Source `71b791d` adds four preallocated shadowless OmniLight3D nodes, 23 move-specific energy/range/height profiles, flicker and decay, strongest-site selection and coincident-site coalescing from confirmed Fire events (biome 0 only). Source `9944038` replaces generic Fire ground rings for the Woods with bounded hot embers, folded airborne litter and ash; status ceremonies use a restrained seal/light ring. No terrain or gameplay mutation. Existing confirmed exterior-material response infrastructure is retained. This is **contact** lighting; launch-path lights, actual new vegetation/water shader changes, and final environmental sound balance are not claimed. `37cf7f1` adds regression for all 23 profiles, position, decay, expiry, miss isolation, other-biome isolation, cap, coalescing, and node reuse. `228bd4a` adds real-time 1x capture including 0.48s tail and per-move light counts. `31a5ce5` narrows authored-biome CI to Whisperwood, all 23 Fire moves, 46 staged stills, real-speed game-camera video and per-move confirmed light evidence. Existing generic cross-family regressions remain intact. A24 strict review 46425830083 passed recipe, geometry/timing/lifecycle (including Fire Foley export), visible 589-move rendering; motion still pending as checked. Intermediate A25 integration 46427313461 passed; new strict review 46427453408, Woods capture 46427504032 and APK 46427313621 pending. No artistic approval, listening or physical-device performance claims. Next: review exact artifacts, refine the 23 Fire effects in Woods, improve live material response and cast-path light timing, and implement the one-dungeon demo access gate separately.

## A26 — Whisperwood Dynamic Environment / travelling Fire light and foliage

Implemented `2164599`: existing four-light pool now considers both confirmed impact sites and pre-impact Fire casts; moving projectile light follows path, radial/self casts remain at origin, Sun Ritual rises, Flamethrower and Blazing Torrent may use a second path light. Flight light may exist on a miss, but no confirmed impact/ground reaction is invented. Launch lighting is explicitly gated to biome 0. `14c826a` wires live dungeon render calls to region and adds outward localized foliage bending, per-move material response intensity and subdued non-damaging status motion, while retaining the confirmed 0.68-unit material site radius. No navigation/turn/damage changes. `2f1d440`, `4fbac7f` add travel/miss/cap/isolation and material-strength tests; `59df550`, `09f9f31`, `29abf22` add separate staged pre-impact and confirmed-contact capture counters and CI gates. A24 full review 46425830083 completed green, including 138 Foley generation and 41 authored motion captures. A25 review 46427453408 passed geometry/timing/lifecycle and visible 589-move rendering; authored Woods review 46427504032 passed the 46 stills step, real-speed recording still running. A26 integration 46428042169 and presentation performance regression 46428042113 passed for intermediate source `14c826a`. Latest strict review 46428213058, Woods visual evidence 46428222001, APK 46428145463 pending. No fresh physical Android results, listening approval or artistic approval. Next: verify new CI and captures; improve actual Woods water/heat response and audio balance, audit cast paths and silhouettes at real speed and implement one-dungeon demo access gate. No work expanding other dungeons.

## A27 — Whisperwood reactive water, thermal mist and contextual sound

Source `5e8b575` adds an explicit heat channel for the existing four confirmed material sites, scaled by individual Fire move intensity and decaying with the cosmetic clock. The woodland stream, cascade, foam and falling-sheet shaders use that heat for local warm glints, thermal roughness and disturbed surface shimmer. Existing cascade mist instances expand and rise more near actual thermal sites; no new particles, nodes or terrain mutation. Non-damaging Fire ceremonies, water hits, expired events and other biomes have zero heat. A confirmed Fire surface cue near an actual cascade emitter (0.85-unit horizontal radius) substitutes original short steam hiss for generic ember, respecting existing spatial voice limits. `edf78d8` adds three steam variants to offline PCM bake. Tests `ddb54ed` cover heat differentiation, binding, decay, isolation, zero status/water heat, contextual hiss and cleanup. A26 strict run 46428213058 passed 47,120 geometry checks, 23 light profiles and seven travel checks, then failed four exact float32 boundary comparisons at 0.68; `6e11fe6` corrects the assertion using approximate equality without changing the radius. A25 authored Woods run 46427504032 completed green including 46 stills and 23-move real-speed video. A27 source smoke 46428635717, integration 46428636008, presentation performance 46428636031 passed; test integration 46428748864 passed. New strict review 46428882349 and APK 46428894872 pending; authored Woods run 46428635792 pending at last check. CI artifacts not yet visually inspected or auditioned, no artistic approval, physical Android performance or guaranteed visible steam at every water location. Next inspect captures, validate thermal and audio tests, then build the one-dungeon demo access gate and continue Woods-only Fire polish.
