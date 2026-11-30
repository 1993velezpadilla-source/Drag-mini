# A39.1 — Quality-first visibility architecture

Decision (2026-11-30): prioritize premium visual appearance over arbitrary Android art ceilings. Preserve original full-detail sources and improve efficiency before reducing visible quality. Existing caps are regression baselines, not final artistic limits. Raise them deliberately when the art requires it. No silent downgrade of visible geometry, texture quality, effects, density, or lighting.

## Reference audit
- Explorers of Sky: reduced corridor vision (1–2 tiles on dark floors); this is tactical information visibility, not evidence of a 3D renderer. https://bulbapedia.bulbagarden.net/wiki/Darkness
- Rescue Team DX: current-room look-around and corridor visibility can affect room-range moves. https://bulbapedia.bulbagarden.net/wiki/Pokemon_Mystery_Dungeon%3A_Rescue_Team_DX and https://mysterydungeonwiki.com/wiki/Rescue_Team_DX%3AThe_Range_of_Moves
- Godot 4.4 automatically performs view-frustum culling; MultiMesh culls the batch, not individual instances. Spatial subdivision improves granularity. https://docs.godotengine.org/en/4.4/tutorials/performance/optimizing_3d_performance.html and https://docs.godotengine.org/en/4.4/tutorials/performance/using_multimesh.html
- Visibility ranges are available for artist-controlled HLOD; not a requirement to use lower-detail art. https://docs.godotengine.org/en/4.4/tutorials/3d/visibility_ranges.html
- No claim of access to Rescue Team DX proprietary rendering implementation.

## Current Kindria audit, source 15ab3f6
- Orthographic camera, KEEP_WIDTH 10.4 world units; tile pitch 1.4 = roughly 7.43 tile widths. Vertical coverage depends on actual viewport aspect ratio, camera angle and object height. Offset (0,7.6,11.3). Combat shake and contact shift also move the camera. Never cull based on a simple player tile circle.
- Rules.reveal() permanently records tiles within distance 5 and all cells in the current room/side chamber. The view uses this exploration dictionary for enemies, loot and minimap. This is accumulated discovery, not a separate current tactical sight field. Do not change combat information rules, AI, minimap or move ranges as a side effect of graphics work.
- exterior_chunks groups scenery in 8.4 world-unit bins (six tiles). batch_exterior_parts uses spatial MultiMeshes, including shadowed and non-shadowed groups; Godot culls each batch. Other batch calls may still span a whole floor.
- Shader-driven foliage and water use shared materials. GPU movement can extend beyond static mesh bounds; A39.1 adds conservative extra cull margin to animated Woods exterior batches. This intentionally favors visibility preservation over maximal culling. Actual animated-edge screenshots and measurements remain pending.
- Existing ambient range checks and finite FX pools are separate from render visibility. Preserve world clocks when an object is offscreen. Do not stop enemy turns, status effects, attacks, audio, or procedural generation based on the camera.
- Exterior scenery placement currently checks floor bounds and room/vista sight rays. Those checks protect readability; they are not render culling.

## Next engineering gates, in order
1. Capture reference full-quality frames at fixed seeds, room edges, corridors, camera transitions, all seven time phases and combat movement; include waterfall, tree and shadow edge cases.
2. Measure actual draw calls, visible primitives and CPU/GPU frame times. Compare spatial batches and static/animated bounds, including offscreen casters whose shadows remain visible. Keep conservative bounds and test aspect ratios. No manual distance cutoff, hidden rooms or fog to disguise missing scenery.
3. Only if needed, subdivide whole-floor batches without changing transforms/materials or simulation. Verify no missing geometry, popping, shadow disappearance or shader timing changes.
4. Consider artist-controlled distant LOD only if reference comparison shows visually equivalent appearance. Never use tactical fog as a performance mask. Keep original quality near the camera and preserve complete background silhouettes.
5. Art approval before any quality reduction. Android profiling later is informational; no claim of a measured gain before tests. No change to camera width or gameplay sight without separate approval.

A39.1 is a source audit and conservative culling-bound correction, not a complete optimization benchmark or artistic sign-off.
