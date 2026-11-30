# Kindria Combat VFX Remaster

Current phase: AAA Living World / visual revision 7. The existing 589-move runtime catalog is preserved. **20 moves currently have new individual geometry iterations across all 18 families. None is artistically approved.** The remaining 569 require individual redesign, and all 589 require final art review and physical Android validation.

## Resume actual development

- [Authoritative progress and exact next task](../../../KINDRIA_AAA_VFX_PROGRESS.md)
- [Durable handoff](AAA_HANDOFF.md)
- [Complete 589-move status ledger](catalog.json)
- [Editable individual art directions and review notes](aaa-art-direction.json)

Read the actual branch HEAD and these files before continuing. Source, evidence, measurements and handoffs must be committed and pushed to `feature/kindria-v27-1-validation`; PR #17 stays open as draft. No merge or release.

## Current source and evidence

[A06 R7 directional review](review-a06-r7/) contains 18 staged images of Surf, Twister and Moon Prism in E/NW/S. Only these three move iterations were upgraded to R7; the other 17 individual iterations remain R6. R7 source adds filled wave volume/collapse, density-shaded wind and bevelled prism fragments. All still require artistic revision. The capture tool now checks open-floor target placement and supports `--direction=N,NE,E,SE,S,SW,W,NW` (one value per run) and `--biome=0,1,2` (one value per run).

- `combat_vfx_phenomena.gd`: continuous flame and water jets, 3D branching lightning, curling Surf, turbulent Twister and Fire Spin.
- `combat_vfx_sculpted.gd`: 14 additional individual compositions (leaves, stones, ward canopy, blizzard crystals, soil furrow, acid, air helices, pressure bells, folded aura, insect membranes, spectral ribbons, dark pulse, articulated metal and moon prism).
- [A03 originals and metadata](review-a03-r6/): 40 staged cast/contact JPGs for the 20 current iterations, plus [contact sheet](review-a03-r6/contact-sheet.jpg), [manifest](review-a03-r6/manifest.json) and test logs.
- [A05 ring correction](review-a05-r6/): 12 later sample captures with the obsolete gold torus suppressed for 3D casts.
- [A02 originals](review-a02-r6/): earlier six-move comparison evidence, retained.
- [Motion and CPU evidence checkpoint](review-a04-r6/): source-stamped staged 20-move video, metadata and CPU measurements. It is software-rendered evidence, not physical Android gameplay.

The current surfaces are editable GDScript procedural meshes in the actual game renderer. No Blender-authored attack file is claimed in these batches. Moxies remain pixel art. Gameplay statistics, range, status, AI, turns, controls and procedural topology remain their original rules.

## Current visual findings

The new geometry is an iteration toward the requested stylized cartoon realism. The current images still fall short of the final target. Several secondary-family effects are too small/faint; A05 removes the obsolete solid gold marker from 3D casts, revealing weak secondary impact compositions; Surf's side silhouette needs a more convincing water mass and foam; Twister needs better floor contrast; soil seams remain repetitive. Review in motion and fix these issues before copying them across more IDs. Sound identity, vegetation response, real-biome captures and Android performance remain pending.

The world reaction scheduler follows confirmed damage/status/healing result tiles with family/biome variations. A07 also binds four cell-contained response sites into the existing foliage, kelp and water shaders. This has material/expiry regression coverage; visible authored-biome captures remain pending. Full range/path surface interactions remain pending. It does not alter damage or terrain topology.

## Reproduce validation

Use the CI engine, Godot 4.4.1, or label a different engine version explicitly:

```sh
G=/path/to/Godot_v4.4.1-stable_linux.x86_64
P=my-forever-pet/godot-arcade
"$G" --headless --path "$P" --script res://test_combat_vfx_3d.gd
"$G" --headless --path "$P" --script res://test_combat_vfx_catalog.gd
"$G" --headless --path "$P" --script res://test_combat_vfx_world_reactions.gd
"$G" --headless --path "$P" --script res://test_combat_vfx_timeline.gd
GODOT="$G" python3 my-forever-pet/roadmap/combat-vfx/tools/check_wave_surface_cache.py
"$G" --headless --path "$P" --script res://benchmark_combat_vfx.gd -- --source=YOUR_SOURCE_SHA --output=/tmp/vfx-cpu.json
```

The cache comparison requires the published A03 commit `54020274511982ecdc38290b54e4190a7679cf48` in local Git history. It pins both R6 sources (A03 and A04), checks 128 hit/miss/direction/phase cases and hashes all five mesh attributes. It is a historical cache regression; R7 deliberately changes geometry. CPU timings measure mesh construction/submission in synthetic fixtures only. They exclude GPU, device FPS, thermals and battery.

## Historical revision 5

Revision 5 routed all 589 real IDs through 3D: six reference choreographies, twelve extra hero effects and 571 shared-form recipes. This technical migration did not complete 589 independent pieces of art. A previous six-effect approval belonged to revision 2 and is not approval of the new remaster.

The recovered full-catalog capture set was verified in the [A01 Actions artifact](https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46333571812): 589 IDs / 1,178 staged images. Artifact `15339346539` expires 2027-02-28. The earlier README's `review-catalog-r5` local gallery/download links were not present in the actual branch; current source-tree evidence is linked above. Do not treat an expiring artifact as a permanent backup.

Recipe generation remains reproducible with `export_combat_vfx_profiles.gd`, `tools/build_recipes.py` and `build_queue.py`. Shared technical modules are deliberate; per-ID seeded differences alone do not establish artistic uniqueness. The current AAA status fields distinguish that from individual redesign and approval.
