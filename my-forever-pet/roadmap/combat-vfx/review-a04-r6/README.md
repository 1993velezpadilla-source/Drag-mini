# A04 — source-stamped motion and CPU evidence

[Watch 20 staged in-engine move iterations](motion-20.mp4) — 988 source frames, 540x960, 24 fps, 41.17 seconds, 0.25x playback. Render source `54020274511982ecdc38290b54e4190a7679cf48`. Metadata and the per-file SHA256 manifest are beside this file. The new cache preserves all five mesh attributes bit for bit in 128 tested cases against that source.

This is a staged combat review captured by Godot 4.7.2 GL Compatibility / Mesa llvmpipe. The scene did not have authored biome meshes. It is not physical Android gameplay and does not certify device performance. No AI-generated imagery is included.

Four move sequences were inspected at 20%, 50% and 78% of the cast, alongside the 20-move contact review. Twister forms, travels and collapses; Surf has a recognizable curl but still reads thin at the side; ward panels form around the caster but need stronger seams; Gyro Ball and several other impacts are too small or disappear behind the old gold marker. All 20 individual iterations still require art revision. No final AAA approval.

CPU reports measure synthetic mesh assembly/submission only (96 samples, 16 warmups per case). They were recorded with another software capture active, so load and scheduling varied. Raw before/after reports are retained without claiming a controlled speedup. Surf median CPU submission was 13.358 ms before repeated grid evaluation was removed, and 6.966 ms in the cached observation. The 32-cast/32-ground-wave median was 30.258 ms and 28.262 ms respectively. These values still justify further budget and device work; they are not Android FPS or performance passes.

`benchmark_combat_vfx.gd` reproduces the CPU probe. `tools/check_wave_surface_cache.py` checks exact cached/uncached buffer equivalence against the published A03 source. Neither test establishes artistic quality.
