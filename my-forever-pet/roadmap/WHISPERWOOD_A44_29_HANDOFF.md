# Whisperwood A44.29 — checkpoint

Date: 2026-12-01. Branch: `feature/kindria-v27-1-validation`.

Source commit: `1d87336d8b82d112928922528eac746715c938be` (remote read-back verified). Previous A44.28: `d213ffa89d98cdb19923958ec62ce5f618cf0c11`.

## Implemented
- Static bark-only shader on eligible untextured opaque per-pixel materials; preserve existing textured, normal-mapped, special and other mesh surfaces. Cache copied meshes per source and shader materials per original resource. No mesh topology or placement changes.
- Model-local filtered bark grooves, per-instance pigment, dampness and moss coloration from up to four existing waterfall landing points, dawn mist updated with local time. No extra lights or texture downloads.
- A44.25–28 preceding commits add airborne microclimate, player-relative forest depth, leaf transmission, and procedural stone surface response.

## Evidence / limits
- 30,603 sampled scalar combinations, zero detected bound failures (wetness, moss, roughness, specular). This is an in-chat numerical check, not Godot regression or a persisted executable test suite.
- No PR-triggered CI runs returned for source SHA at time of check. Engine compile, shader compatibility, eligible-material count, actual 4K capture, artistic approval and physical Android test remain pending. No new screenshots, APK or other binary artifacts produced; no storage links to report.
- Check shader binding, mesh surface material eligibility and single/multi-surface batches in actual engine; verify original appearance of excluded materials. Do not assert visual quality or compatibility until captured.

## Next
Prioritize engine validation of A44.24–29 and actual fixed-seed forest captures. Then refine waterfall rock surfaces using actual material names; preserve original PBR maps and placement constraints.
