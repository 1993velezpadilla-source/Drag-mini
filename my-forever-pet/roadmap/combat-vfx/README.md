# Kindria Combat VFX Remaster

2026-11-29 — V30.11, visual revision 5. All **589 real move IDs across 18 families** now route to real-time 3D geometry. Moxies retain their pixel/2.5D presentation. Generic roadmap optimization remains paused.

The user approved the six reference effects in revision 2, then requested an extra polish round before continuing. That round was published as `cfcb2b0fac35400b1b2850a5ded762a21ad3dea1` and passed CI and Android export ([APK run](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46314754134)). This is the subsequent full-catalog migration. **589 implemented routes do not mean 589 user-approved effects, 589 individually sculpted scenes, AAA artistic acceptance, or physical Android certification.**

## Open the recovered work

- [Browse the 25 indexed review sheets](review-catalog-r5/index.html).
- [Download all 1,178 original cast/contact captures](review-catalog-r5/kindria-vfx-589-original-captures.zip).
- [Watch the labeled 18-family showcase](review-catalog-r5/kindria-18-families-proof.mp4); it shows representative moves, not all 589 animations.
- [Browse all 589 generated visual recipes](planned-recipes.json) and the [resolved runtime profiles](resolved-runtime-profiles.json).
- [Recovery handoff and commit references](RECOVERY_HANDOFF.md).

## Implemented presentation

| Coverage | Construction |
|---|---|
| Six reference choreographies | Flamethrower, Water Gun, Thunderbolt, Vine Whip, Rock Throw, Confusion; their revision 3 polish is retained |
| Twelve additional hero choreographies | Ice Beam glacier lattice; Earth Power tectonic bloom; Sludge Bomb viscous impact; Air Slash pressure crescent; Mega Kick sculpted foot; Cross Chop paired hands; X Scissor chitin cuts; Shadow Ball spectral core; Draco Meteor horned meteors; Crunch jaw/teeth; Iron Tail articulated metal; Lunar Dust crescent/petals |
| Remaining 571 moves | Per-ID semantic recipes combine 37 forms with family materials, role-specific geometry, seeded shape/phase, scale and counts; hands, feet, jaws, blades, seeds, jets, waves, clouds, roots, sound, shields, healing, weather and other forms |

`combat_vfx_recipes.gd` is generated from the resolved engine catalog. `combat_vfx_catalog.gd` renders the additional effects; `combat_vfx_3d.gd` batches all geometry. Family materials provide combustion/refraction, shaded liquid/foam/ink, procedural lightning, foliage, rubble, ice facets, poison, spectral distortion, chitin, metal and pearl responses. Shared family impacts and modules are intentional; launch form and choreography carry move identity. A geometric fingerprint test rejects exact shape duplicates, but subtle seeded differences do not by themselves establish perceptual distinctness.

Contact symbols face the tactical camera sufficiently to remain readable in eight directions. Visual orientation does not alter aim or targeting. Generic hurt/defeat sparks are also geometry; their existing lifetimes remain intact. UI, Moxie sprites and ongoing status indicators remain in their existing presentation.

## Timing and bounds

The existing attempt ledger dispatches mesh impact cues. Misses and blocks do not create confirmed hits; critical accents require actual critical damage. Multi-hit casts restart their visual body from the original wave progress, while each confirmed contact has its own short cue. Retired/evicted cast records still dispatch their original pending attempts. Expired cues are discarded rather than replayed late. Splash/Bouncing Step remains a harmless visual action.

Limits remain **7,200 vertices per family and 24,000 per frame**, at most ten visual inputs per family and 32 queued contact/reaction cues. Concurrent families share the frame budget so later families cannot be starved by family order. Saturation reduces visible detail and can drop excess visual cues; it does not drop gameplay attempts, audio or result text. Screen-colour reads for fire, water, psychic and ghost need device GPU measurement.

No gameplay catalog, PP, power, accuracy, reach, category, RNG, AI or dungeon-rule edits are included. V30.1 controls remain: tap once for info, tap again to use; hold/drag aims in eight directions; release after aiming does not cast; tapping Moxie does not cast.

## Reproducible validation

Use the Android export engine, Godot 4.4.1:

```sh
G=/path/to/Godot_v4.4.1-stable_linux.x86_64
P=my-forever-pet/godot-arcade
"$G" --headless --path "$P" --script res://export_combat_vfx_profiles.gd -- --output=/tmp/vfx-profiles.json
python3 my-forever-pet/roadmap/combat-vfx/tools/build_recipes.py /tmp/vfx-profiles.json --all
python3 my-forever-pet/roadmap/combat-vfx/build_queue.py
"$G" --headless --path "$P" --script res://test_combat_vfx_3d.gd
"$G" --headless --path "$P" --script res://test_combat_vfx_catalog.gd
"$G" --headless --path "$P" --script res://test_combat_vfx_timeline.gd
"$G" --headless --path "$P" --script res://cinematic_gauntlet.gd
```

Local results for this implementation:

- Reference-six lifecycle, normals, early-hit/miss equality, cleanup and budgets: PASS.
- All 589 moves / 18 families / eight directions / ten phases: **47,120 checks, zero failures**. Finite attributes, immutable snapshots/catalog, no exact geometry duplicates, fair mixed-family budgets and expired/zero-age cleanup.
- Actual Dungeon attempt pipeline: **four scenarios, six attempts, two confirmed mesh hits, two hurt/defeat reactions, zero failures**. Covers miss/blocked/fake critical, eviction, exact clocks and no zero-dt replay.
- Existing gameplay/cinematic gauntlet: **338,022 checks, zero failures**, including V30.1 controls. Its 7,068 baked images audit legacy packaging compatibility; they are not evidence of the new 3D visuals.
- Visible GL Compatibility: **589 moves / 1,178 actual cast/contact captures**, no script/shader errors in the recorded run. [Indexed catalog gallery](review-catalog-r5/index.html), [all original captures](review-catalog-r5/kindria-vfx-589-original-captures.zip), [capture metadata](review-catalog-r5/capture.json), [source and per-file SHA256 inventory](review-catalog-r5/manifest.json).

The committed gallery uses the generated original biome meshes, actual pixel actors and the Dungeon cast pipeline, with staged confirmed-hit/effect fixtures and a detail camera. Cast is left, contact right. The 18-family video uses manually advanced original cast clocks at 0.25×, encoded at 24 fps. Captures use software Mesa llvmpipe on the development host; they do not measure real-time device FPS, GPU load, thermals or battery.

The CI review independently regenerates recipes/inventory, repeats the geometry and timeline audits, renders all 589 and records all 18 families. Its biome-mesh availability is recorded in its own metadata. The Android workflow repeats same-source gameplay and VFX gates, exports ARM64, verifies packaging/signature and records APK SHA256/source provenance. Legacy flipbook packs are retained in packaging for compatibility; migrated attack rendering bypasses them.

## Review still needed

Review perceptual identity and readability in motion, particularly related moves sharing a form or impact module. Test crowded encounters, screen-colour effects, frame pacing and sustained thermal load on the physical Pixel Fold front display. The current catalog is a playable first 3D pass, not a claim that every move has reached the January demo's final art standard. User acceptance remains recorded separately: six revision-2 references approved; this revision awaits review.

The earlier six-effect evidence remains in [review-r3](review-r3/), including its [video](review-r3/kindria-vfx-r3-proof.mp4). [catalog.json](catalog.json) tracks the exact current implementation coverage; zero unmigrated IDs is an engineering status, not art approval.
