# REA Portable combat research — execution record

Date: 2026-12-01
Tool branch: tools/kindria-rea-portable
Workflow source: https://github.com/1993velezpadilla-source/Drag-mini/commit/7e69158147678eaea6f8a1b5ce352037b059ade3
Successful execution: https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46685353780
Job: 142777696652
Evidence artifact: https://github.com/1993velezpadilla-source/Drag-mini/actions/runs/46685353780/artifacts/15509465367
Artifact digest: sha256:63eada5594df22de1d43215cfc75c494bd1cde19905c1ea32932b46d73ae5744
Artifact size: 20069 bytes. GitHub expiration: 2027-03-01.

Confirmed from the GitHub job status:
- Download certified portable archive: success.
- Restore and verify checksum: success.
- REA version, Ghidra doctor and three function analyses of self-authored ELF: success.
- Evidence upload: success.
- Authorized game input analysis: skipped (no input supplied).

The fixture tests room_target, impact_event and charge_phase. This confirms the analysis pipeline executes. It does not establish correctness of the commercial games or actual Kindria runtime. No proprietary binaries were obtained or analyzed. No simulation or VFX code modified.

## Next input handoff
For each legitimately acquired and authorized research binary, identify title, platform, release/region, hash, format, known symbol/address, and artifact path. Use workflow kindria-rea-combat-research.yml on tools/kindria-rea-portable with authorized_run_id, authorized_artifact, binary_path, function_name. The workflow analyzes rather than executes the target; raw Nintendo DS ROM containers or Switch encrypted containers may need lawful, format-appropriate preparation before Ghidra can interpret executable sections. Do not publish proprietary binaries or extracted proprietary assets in the project. Keep technical observations distinct from original Kindria implementation. 
