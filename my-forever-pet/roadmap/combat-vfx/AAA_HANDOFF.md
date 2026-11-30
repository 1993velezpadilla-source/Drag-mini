## Prioridad P0 — Demo de enero 2027: Whisperwood / Woods exclusivamente

Decisión explícita del usuario (2026-11-30): la demo de competición de Latinoamérica tendrá **un único dungeon jugable: Whisperwood (Woods / Enchanted Woods)**. Concentrar el presupuesto artístico y técnico en llevar ese bosque al máximo nivel; no dividirlo entre biomas. El nombre oficial del evento y su fecha límite exacta deben verificarse antes de la entrega; enero de 2027 es el objetivo de trabajo comunicado por el usuario.

- Mantener el dungeon procedural, combate por turnos, Moxies pixel art 2.5D y formato Android portrait. Preservar la base de los otros biomas y los 589 movimientos: no eliminar contenido fuente ni cambiar reglas de combate.
- A25 y siguientes: revisar los 23 ataques Fire en Whisperwood, con iluminación localizada, hojas y hierba que reaccionan al ataque, agua/espuma/ondas en zonas húmedas, brasas, polvo, sombras, audio espacial y disipación legible. Revisar cada efecto de lanzamiento y resultado confirmado; distinguir fallos, golpes y estados. Reacciones cosméticas transitorias, no inventar daño ni modificar colisiones.
- Continuar por familias de movimientos priorizando los que el jugador puede usar o encontrar en la demo; todos los movimientos del catálogo siguen disponibles para regresión y futura expansión. No declarar aprobación artística por CI.
- Implementar sistemas reactivos reutilizables, con perfiles de material y entorno desacoplados del layout procedural. Los futuros dungeons de agua, lava y otros biomas reutilizarán el núcleo; cada uno necesitará su propia composición, materiales, sonido y validación, no un simple cambio de imagen de fondo.
- Preservar las prioridades ya decididas para la demo offline: Ponoko, progresión y los seis minijuegos de entrenamiento; no añadir PvP jugable ni stamina. No extender el alcance a otro dungeon.
- Gate de entrega: recorrido completo de Woods, interacción audiovisual reconocible por ataque, HUD/touch, estabilidad, rendimiento físico Android, guardado y APK reproducible desde SHA. Revisar evidencia visual y auditiva antes de aprobar. El objetivo es una experiencia breve y sobresaliente, no la cantidad de mapas.

Coral Depths, Starfall Isles, futuros lava/agua y el pulido específico de sus reacciones quedan **POST-DEMO**, salvo regresiones compartidas necesarias para no romper la base existente. Esta prioridad sustituye toda instrucción histórica de exigir revisión artística simultánea en tres biomas para la demo. No se ha cambiado todavía el selector ni el contenido jugable del APK.

## A24 — Fire first-pass complete (23/23, no artistic approval yet)

Final four original choreographies: Flame Wheel (vertical rolling six-arc fire tire), Sacred Fire (paired sculpted flame wings), Cinder Curse (converging triangular status seal), Sun Ritual (ascending solar corona). Source `d55cf91`; unique Foley `520a1b6`; cosmetic tails 0.31–0.48s `9422c73`; status moves specifically route to launch/status rather than launch/damage-impact. Full-family coverage, 25 confirmed visual lifecycles and 138 deterministic PCM variants enforced by `6b13cd9` and CI gates. Queue synchronized `29859d2`. Added optional WAV export of all 138 raw authored cues (`2407168`), with CI review artifact upload (`98dee13`) to enable independent listening; not yet verified or auditioned. 23/23 Fire individual first-pass implementations, 41/589 overall, 548 remaining globally, 0 artistic approvals. A22 strict review 46423995902 completed green including visible 589-move render and 32-move motion recording. A23 review 46424643143 passed recipe rebuild, geometry/timing/lifecycle and visible rendering; motion recording in progress. A24 intermediate geometry integration 46425513046 passed. Current full review 46425830083 and APK 46425808040 pending. No claims of listening, device performance, live lighting or final art approval. Next: Fire-only comparative review in real-time across three authored biomes, actual WAV audition, localized dynamic lighting and environmental material/foliage response, fix issues and recertify before any Water work.

## A23 — Fire signature phenomena (19/23 first pass, approval pending)

Five individually authored signature attacks: Blazing Torrent (three braided flame streams), Cinder Halo (seven orbiting cinders), Cinder Vortex (low inward whirlpool), Ember Dart (slender finned ignition projectile), Nova Bolt (stellar four-arm core, six-ray impact). Source `f0ada4f`; independent launch and impact Foley `17ef93e`; synchronized cosmetic tails 0.19–0.44s `707964c`; 21 impact lifecycle and 114 PCM checks `6fb282e`; review and Android CI gates `d406d12`, `e2b95c7`, `d64b2f5`; canonical queue `f50d335`. Fire now 19/23 individually implemented, 4 remain (Flame Wheel, Sacred Fire, Cinder Curse, Sun Ritual); 37/589 overall, 552 remaining, zero artistic approvals. A21 strict full review 46423122360 completed successfully including visible rendering and 28-move recording. A22 integration 46423995887 passed; A22 full review 46423995902 still running as checked. A23 intermediate geometry integration 46424429502 passed. A23 full review/Android pending. No visual listening, Android FPS or final artistic approval claimed. Next complete the four remaining moves, ensure status effects use their actual status audio phase (not fake damaging impacts), then review the full Fire family in real-speed audiovisual evidence across all three biomes, implement localized world lighting/reactions and fix observed shortcomings before Water.

## A22 — Fire advanced phenomena (14/23 first pass, approval pending)

Four distinct advanced fire choreographies: Blast Burn (radial fire dome), Overheat (compressing white-hot core and thermal release), Lava Plume (molten floor pool and ballistic spatter), Magma Storm (interlocked magma coils). Implementation `e211bdc`; unique launch/impact Foley `35511ce`; synchronized cosmetic impact tails 0.40–0.48s `524ca77`; expanded regressions `907fae3`; strict review and Android gates `e1938f8`, `1c80d54`. Canonical art records and generated queue synchronized `cc50778`, `e9ac5ad`. Fire 14/23 first-pass individual designs, nine remaining; 84 deterministic Foley variants; overall 32/589 individual implementations, 557 remaining, zero artistically approved. A21 corrected review run 46423122360 passed recipe rebuild, geometry/timing/lifecycle, and visible 589-move shader render; 28-move video stage still running when checked. A22 intermediate geometry integration passed at `e211bdc` (46423821231); full current review 46423995902 and Android 46423930376 pending. These are technical checks, not artistic approval or device FPS evidence. Next: verify latest CI, finish remaining Fire recipes individually, then dedicated real-speed review, listening, material/world lighting and terrain reaction review across three biomes. No Water work until Fire is reviewed.

## A21 — Fire contact choreography and Foley (10/23 first pass, approval pending)

Four additional individual fire contact effects: Fire Punch (forged knuckles), Blaze Kick (sweeping heel), Fire Fang (closing paired jaws), Flare Blitz (body comet). Code `ca03c53`, independent launch/impact Foley `b494466`, cosmetic tails 0.26–0.42s `7559037`. No change to gameplay outcomes or turn clocks. Ten Fire moves now have first-pass independent 3D choreography and 60 PCM variants; 13 Fire moves remain. Overall 28/589 individual implementations, 561 remaining, 0 artistically approved. Regressions expanded to 12 confirmed impact lifecycles and 60 PCM samples; strict review motion capture expanded to 28 individual moves. A20 strict review run 46422400726 passed its geometry/timing/lifecycle step; visible capture still pending when checked. A21 geometry integration passed at `ca03c53` (46422826411); intermediate strict review failed generated queue reproducibility, not a confirmed geometry failure. Queue synchronized to canonical authoring records in `f2b724c` (revalidation required). No claim of new visual inspection, audio listening, authored-biome lighting or physical Android measurement. Next check fresh strict CI and APK, review ten Fire moves in motion/audio, then independently implement remaining Fire recipes before Water.

## A20 — Fire individual choreography and original Foley (6/23 first-pass, review pending)

A20 builds on A19. Four new independent choreographies (Ember, Fire Blast, Eruption, Heat Wave) implemented in `5d91b4d`. Six original launch/impact Foley pairs (including Flamethrower and Fire Spin) with three deterministic variants per phase are implemented in `58ae9ee` and integrated into live combat and the offline PCM bake in `4326dc8`. Confirmed cosmetic tails match impact cue durations (0.22–0.44s; `09b4516`); no turn clock or combat outcome changes. The new regression (`cc81ed9`) checks eight impact lifetimes/geometry budgets/expiry, six unique design labels and 36 deterministic, distinct, non-silent, unclipped samples with zero endpoints. Strict review and Android workflows enforce it; motion capture expanded to 24 individual attacks (`cde4e3b`, `5be4337`). Catalog/authoring records updated to 24/589 individually implemented, 565 pending, 0 artistically approved. Fire: 6/23 first-pass, 17 remaining.

Verified GitHub runs: smoke and integration passed for geometry source `5d91b4d` (46422084296 / 46422084186); integration and presentation performance passed for audio integration `4326dc8` (46422245812 / 46422245625). Latest expanded strict review 46422400726 and APK 46422410891 are pending at time of writing. Earlier green results do not certify later edits. R8 global capture schema remains unchanged; exact source SHA identifies the new work. No claim of listening, artistic approval, actual real-time lighting cast onto scenery, physical Android FPS, or new environmental shader motion. Next: check the strict CI/audio/Android results, capture and audition each of the six fire attacks at real speed, fix observed issues, then author the remaining 17 individually (including contact, support and weather attacks) and review the entire family before Water.

## A19 — Fire family remaster, first implementation checkpoint (validation pending)

Source changes: `99bbb77879e8940246c96c55e5c5cf11fabfed3c` (Flamethrower / Fire Spin geometry), `3f6fc7879f82b47f2b0a12f94c38507599763d3a` (fire shader), `a4c280bc2a07a5ec58a16818770336dae0747627` (cosmetic tails), `76a7c4c46aea8853eb3332bce70a3c9aab8d18e9` (presence regressions), `73dcaaaacde7b6a776c43b305ff2e7133139cefb` (strict CI marker).

User direction: complete and review one elemental class at a time; individual silhouettes/choreography, readable timing, elemental audio, environmental response, original 3D volume and materials. Fire first: catalog contains 23 Fire recipes. This checkpoint improves two existing individual designs, not 23 finished moves. Flamethrower now has a wider turbulent three-layer jet, hot core, curling tongues, traveling embers and tall impact plumes. Fire Spin retains the burning funnel during confirmed impact. Their cosmetic impact lifetimes are 0.34s and 0.38s; gameplay clocks are untouched by these edits. Fire material gains hot/cool contrast, additional turbulent filament modulation and denser edge coverage. Existing geometry budgets stay unchanged. Added midlife vertical-volume, budget and expiry checks to the existing presence regression. The current R8 revision number is retained until new capture metadata is coordinated; A18 originals remain valid only for their original SHA.

No new CI result, visible capture, sound redesign, physical Android performance measurement or artistic approval is claimed. No increase to individually redesigned count (20/589; 569 pending; 0 approved). Next: certify A19 on pinned Godot, capture Fire Spin / Flamethrower at real speed across the three biomes, then individually author the remaining Fire recipes (23 total), sound cues and localized world response. Review the whole Fire family before starting Water. Preserve each completed checkpoint on the existing branch.

# A18 current handoff — R8 real-biome originals preserved

R8 implementation source: `d53edd5f79a2239c99207929d6d6081475df1fc4`. Three-biome run 46418607493 passed 3/3 jobs. Preserved 18 original JPGs and verified source/byte counts/SHA256 in `review-a17-r8/`. Six changed-move contact views inspected against R7: full Twister impact funnel reads better but remains translucent; Moon Prism is wider/multi-height but still crown-like; star floor pattern competes. Both remain revision-required, 0 approved. Art count remains 20 individual iterations / 569 pending.

Next: inspect the full strict R8 VFX review and its 20-move motion proof; refine wind density/crystal material and star floor readability. Nearby authored foliage/water motion remains unverified. Check R8 APK run 46418607602. The available R7 V30.11 ARM64 APK is run 46413992515 / artifact 15377687294 (expires 2027-02-28); no physical-device test claimed.

# A17 / R8 current handoff — Twister and Moon Prism presence

Resumed `508621e28d783f2946ea6cbb271c5480e81e1865`. This commit retains Twister's full funnel through confirmed impact dissipation (formerly only small lines), raises wind contrast, and gives Moon Prism a larger core, vertically offset outward fragments and inclined lunar traces. Cosmetic lifetimes and gameplay clocks remain unchanged. Only those two move records advance to R8; total 20 individual iterations / 569 pending / 0 approved.

Local pinned Godot 4.4.1: full catalog 47,120 checks / 6,600 sampled peak vertices / zero failures; timeline PASS; new midlife volume/footprint and expiry regression PASS. Source-tree logs are in `review-a17-r8/`. Strict review, three-biome comparisons and updated APK are pending CI. Next: inspect/download and preserve the R8 captures against `review-a15-biomes/` R7 originals; review motion and foliage response before approving or expanding catalog.

R7 APK build succeeded: source `a0bb71dc603fda64f187d222a52e0d9dcd792997`, [run 46413992515](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46413992515), [artifact 15377687294](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46413992515/artifacts/15377687294), ARM64 V30.11, expires 2027-02-28. This is R7, not this R8 source; no physical Android testing claim.

# A16 current handoff — three-biome originals preserved

Verified A15 source: `1fef185111c3129e057f1dbab90942e679ca3242`. All three jobs in [run 46416667983](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46416667983) passed. Downloaded 18 original JPGs and verified exact source and SHA256 manifests. They are preserved in `review-a15-biomes/` with capture metadata and visible logs. Nine contact stills were inspected: Surf curl readable; Twister too faint; Moon Prism small/crown-like; star gold floor pattern competes. No new artistic approval.

Next: capture actual nearby foliage/water motion, then refine Twister/Moon Prism and Surf foam with before/after captures. Three-biome stills prove authored scenery and material binding, not visible vegetation displacement. Keep art status 20 individual iterations / 569 pending / 0 approved. Check current Android job; no APK success or physical device validation is claimed. A10 strict VFX review passed error-free. All fixes and original evidence are on the authorized branch, PR #17 draft.

# A15 current handoff — editor import settings precedence fixed

A14 source `debec1cab8b5d29b83c992f9b4abe810449bdb90` passed software Vulkan preflight, but editor teardown failed in RenderingDevice::finalize. Pinned upstream Godot 4.4.1 source reveals --editor ignores override.cfg (`main/main.cpp:1852`, ProjectSettings::_setup p_ignore_override). A runtime SceneTree setting probe was insufficient to establish editor settings.

This commit sets CPU compression directly in the disposable CI checkout's project.godot before editor import, records/uploads its exact diff and resulting config, and retains strict error rejection and metadata verification. The repository's app config remains unchanged. Await fresh matrix result; no authored-biome capture success claimed. A10 strict VFX review is verified green without actual script/shader errors. Check updated Android job too. 20 individual iterations / 569 pending / 0 approved.

# A14 current handoff — software Vulkan preflight

A13 source `fd1b8cb87b62afb4a2a73110d5bddc4d0c80dbff` still failed import with missing `VK_KHR_surface`; downloaded artifact confirms its CPU compression override was present. This commit installs/selects Mesa Lavapipe explicitly and verifies its surface extension before model import; preflight output is uploaded. Pending CI.

A10 strict VFX review 46413992417 succeeded and downloaded logs contain zero actual script/shader error lines; the staged catalog and 20-move video passed. Real-biome capture remains blocked at import; no image acceptance or APK claim. Next: inspect this source's software Vulkan probe/import/captures, fix genuine failures, then inspect and durably preserve original screenshots. 20 individual iterations / 569 pending / 0 approved.

# A13 current handoff — software review import configuration

A12 source `957ea9b838aaf29433f252fc2d21a86852e53ff9` hit missing Vulkan surface support during visible model import. This commit configures the biome review job to use Godot 4.4.1 CPU texture compression via an explicit `override.cfg`, records that setting in capture metadata and uploads the override with evidence. Strict error checks remain. The pinned binary contains this supported setting; its project setting probe confirms false is read correctly.

Next: inspect this exact source's authored-biome workflow; fix any remaining import/runtime error, then download/inspect and durably back up selected originals. Check A10 strict VFX and Android results. No new art approval or APK success claimed. 20 individual iterations / 569 pending / 0 approved.

# A12 current handoff — visible model import

A11 source is `3309d783420d972d8f017d27f4c6a96c9e24a101`. Its authored-biome review 46414262539 generated/audited models, but headless import hit null texture handles in Godot dummy texture storage (`texture_2d_get`, texture_storage.h:107). Artifact 15375943245 was downloaded and inspected. This A12 changes import to Xvfb/GL Compatibility while retaining strict failure guards. Pending remote confirmation.

Next: check A12 matrix import/capture; download and inspect original biome JPGs and preserve selected originals durably. Check strict VFX review and Android status as well. No new artwork, screenshot acceptance or APK success is claimed. Source count remains 20 individual iterations / 569 pending / 0 approved. Prior A08 falsely-green captures are invalid evidence because they contained runtime errors; A10 fixed that path and error gates.

# A11 resume checkpoint — authored biome captures

A10 source: `a0bb71dc603fda64f187d222a52e0d9dcd792997`. Smoke, integration, presentation PASS; strict VFX review still running. A10 corrected the previously hidden capture error and made log errors fail CI.

This A11 source adds `.github/workflows/kindria-biome-vfx-review.yml` (three biome jobs) and `--require-biome-assets` capture validation/metadata. Original Blender geometry must be generated, audited, imported and instantiated. Expected output: six JPGs per biome, manifests, exact source, original logs, 90-day Actions retention. Counts/bindings do not establish artistic acceptance. Local Godot 4.4.1 parser check and YAML validation PASS.

Next: check actual remote HEAD and A10/A11 Actions. Fix strict log/capture failures. Download and inspect authored-biome evidence; back up selected originals durably. Then refine Surf/Twister/Moon Prism before expanding the remaining 569. No new APK, artistic approval or physical Android validation claimed.

# A10 resume checkpoint

Source change in this commit fixes the typed-empty-array error when no exterior materials exist and replaces ineffective negated grep error guards in VFX/Android workflows. Resumed from remote `aba8136a55b09164333854ed172b4388b4af8758`. A08 review 46412517749 was falsely green despite runtime capture errors; do not use it as error-free evidence. New 4.4.1 material and timeline regressions passed with clean logs. Strict shell guard rejects an injected error. Logs: `review-a10-runtime/`.

Next: inspect A10 CI visible rendering, then produce authored-biome captures and continue art corrections. APK remains pending; art remains 20 individual iterations / 569 pending / 0 approved. No physical Android validation.

# Verified remote source and CI handoff

Source checkpoint: `e2753f5663bd14af0b46fd3769d1c5f68d7bd6a9` (A09); A08 `22b5d523ac1a57f3f8fb4c6f14ad1ab30db1e21d`; A07 `ad9ebe75e51350f96146c8154180eae9c081387e`. All are on the authorized branch, source tree verified by fetch/diff. A09 smoke and integration succeeded. A08 VFX geometry/lifecycle succeeded; visible-material/full-catalog capture step still running (46412517749). A09 APK pending (46412733577), behind A07 Android job still generating original art. A08 pending APK was superseded/cancelled by concurrency. No final CI or APK success is claimed.

Resume with fresh remote HEAD and those Actions. Address any visible shader/pack failures, capture authored biome reactions, then continue art revisions. Local 4.4.1 pack repair passed (589 moves / 7,068 frames, 30 auxiliary textures) and Blender 4.3.2 generated/audited 106 GLBs successfully. All source changes and validation logs are committed. Art remains 20 individual iterations / 569 pending / 0 approved; physical Android validation pending.

# Latest checkpoint — A09 Blender exporter repair

2026-11-30. A08 is remotely verified at `22b5d523ac1a57f3f8fb4c6f14ad1ab30db1e21d`; this commit contains A09. `blender_assets.py` now sets an active mesh/curve before conversion. Complete Blender 4.3.2 generation and independent audit PASS for 106 GLBs. Durable audit hashes/logs are in `review-a09-export/`. Binary outputs are reproducible build intermediates; source remains the original generator. Pinned 4.4.1 timeline PASS after A08.

Next: inspect actual A08/A09 remote CI and Android export; verify visible six-material shader compilation in review CI. Local display sockets prevented visible captures. Then capture the authored biome interactions and continue art corrections. No APK success, artistic approval, real-biome visual acceptance or physical Android measurement is claimed. 20 individual iterations / 569 pending / 0 approved. No merge or release.

# Latest checkpoint — A08 auxiliary bake repair

2026-11-30. A07 is remotely verified as `ad9ebe75e51350f96146c8154180eae9c081387e`; this commit is A08. Source: `bake_combat_frames.gd`, `test_combat_auxiliary_bake.gd`, workflows and six-material visible compile fixture. Fresh pinned Godot 4.4.1 results: auxiliary test PASS, complete frame bake 589 moves / 7,068 frames PASS, 30 auxiliary textures / 30,720 bytes PASS, material bindings PASS. APK integrity checks retain exact nonempty payload validation. Attack routes remain 3D.

A07 smoke, integration and presentation CI passed. A07 review/Android still running at preparation. Check A08 Actions before claiming APK availability. Visible six-material GL compilation is now gated in review CI. Local Xvfb sockets were unavailable. Original Blender exporter failed on local 4.3.2 at `rainbow` due to missing active conversion object; fix and regenerate original biomes next. No biome rendering acceptance or physical Android performance claim. Art status remains 20 individual iterations / 569 pending / 0 approved.

# AAA combat handoff — A07 / revision 7

2026-11-30, branch `feature/kindria-v27-1-validation`, open draft PR #17.
A07 resumes verified remote `56f27815a47e8ecbc28d9cc742b5cc9188a95922`.
The commit containing this handoff is the A07 source checkpoint; obtain its exact SHA from Git.

Confirmed world events now bind four independent local response slots to six existing foliage/water material kinds. Overlapping cells coalesce, selection favors strong nearby confirmed cells, radius 0.68 stays inside each cell, and slots clear on expiry and biome mismatch. Legacy input remains available. No gameplay mutation.

Local Godot 4.7.2: targeted material binding regression, prior world scheduler and seven-scenario timeline PASS. Visible authored-biome rendering is pending. No new art approval or Android performance claim. 20 individual iterations / 569 individually pending / 0 artistically approved.

A06 review, smoke and integration completed successfully. Android run 46340770316 failed at secondary sprite baking with zero textures, before APK export. Next: fix that obsolete requirement while keeping pack verification, generate original biome meshes from `blender_assets.py`, compile and inspect material responses visibly, then continue art revisions. A07 CI pending; check actual remote Actions before certifying.

Earlier R7 evidence: `review-a06-r7/` and `extended/`, exact render source `22b86a44c293ff53b813ae74a4ab1ba5d6aa024e`. These staged captures lack authored biome meshes. Intermittent teardown warning remains unresolved.

# AAA combat handoff — A06 / revision 7

Branch `feature/kindria-v27-1-validation`, open draft PR #17. Exact remote implementation: `22b86a44c293ff53b813ae74a4ab1ba5d6aa024e` (A06/R7). A05 `d430054` passed review. A06 smoke and integration passed; review run 46340770345 and Android export were still running at this QA checkpoint.

A06 changes only art/rendering/review infrastructure. Surf: filled lower wave wedge, sampled inner normals and folding contact crest. Twister: density/shaded wind material. Moon Prism: bevelled pearl facets, six fragment formation and folded rays. Independent cosmetic contact tails 0.24/0.20/0.24 seconds leave result dispatch, actor and gameplay clocks intact. Capture accepts eight directions/three biome IDs and now selects actual open floor tiles; earlier NW review was invalid because the staged target could be behind a wall. Corrected E/NW/S evidence is in `review-a06-r7/` (18 original JPGs, metadata, contact sheet, logs, hashes).

All three new R7 views were inspected. Surf still needs richer breaking foam; Twister can lose floor contrast; Moon Prism still reads as a small crown. None approved. Total stays 20 individual iterations / 18 families; 569 individually pending; all 589 await final artistic and physical Android acceptance. Catalog now records per-move visual revisions instead of promoting all 20 when only three change.

Actual A06 local results (Godot 4.7.2): full catalog 47,120 checks / zero failures / peak 6,600 vertices; reference/all-589 ring coverage PASS; timeline seven scenarios/nine attempts/five expected mesh hits/two reactions/zero failures; visible shaders no script/shader errors in 18 captured JPGs. Some capture teardown runs warn of 8 ObjectDB instances; investigate. Historical R6 cache equality remains 128 cases/five attributes/zero differences using both pinned published sources; it does not certify R7 geometry equivalence. CI 4.4.1 pending.

Extended evidence is in `review-a06-r7/extended/`: 42 additional JPGs complete eight directions and three biome palettes for the three moves (60 R7 JPGs total), plus a 150-frame, 6.25-second, 0.25x staged MP4 and source/SHA256 manifest. Render source is exactly 22b86a4. Authored biome meshes remain absent. A repeated verbose three-move teardown did not reproduce the ObjectDB warning; do not call it fixed.

Exact next A07: check A06 review/Android results, then bridge `combat_vfx_world` confirmed events into the existing forest/kelp/water material response. `update_exterior_world()` currently reads only legacy `fx_residues`; remastered casts bypass those. Use bounded per-tile sites within confirmed affected cells and preserve all gameplay state. Add material binding/expiry/miss/cap regression. Generate existing authored biome meshes through project Blender source before claiming visible vegetation response. Current art corrections and real device performance remain pending. Commit source/evidence/handoff at each coherent step.
