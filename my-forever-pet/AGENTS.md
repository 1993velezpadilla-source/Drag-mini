# Kindria — mandatory Work/Chat persistence and handoff protocol
Adopted 2026-11-29 at the user's request. Applies to all future Kindria development, including the Combat VFX 3D Remaster.

## Durable checkpoints (required)
- At the beginning of each session, read this protocol, the current roadmap, the latest durable handoff and the actual branch HEAD. Reconcile discrepancies; never restart completed work or assume a previous chat's claims are published.
- After every coherent batch, before starting the next batch, and before concluding or approaching a session limit, commit and push source changes, tests, manifests and updated progress records to the active authorized GitHub branch. Verify the remote commit and relevant CI status; do not call local-only work published.
- Save original screenshots, frame captures, contact sheets, MP4 proofs and APKs in persistent storage (prefer a private Google Drive Kindria folder for large visual files; use GitHub Actions artifacts or approved release storage as an alternative when Drive is unavailable). Never rely solely on a temporary Work filesystem or sandbox link. Use durable backups for artifacts with expiration dates.
- Organize by phase/revision/batch/source commit; maintain a manifest with filenames, move IDs, counts, SHA-256 where practical, file sizes, storage links, and source commit. Verify uploads and access, and ensure expected files are present and readable before claiming saved. Do not make files public without approval. Do not embed credentials.
- Record a handoff in the roadmap directory at each checkpoint: date, branch, commit SHA, completed and pending IDs, actual test results and failures, CI links, storage links, next step, and known blockers. Separate implementation, artistic approval, and physical Android validation. Explicitly label local-only, unverified, or missing artifacts.
- If storage/upload is blocked, preserve what is possible, document the blocker and provide the user an actionable way to export the files; do not falsely report a backup or continue accumulating unbacked-up large batches.
- A new session must resume from the most recent verified checkpoint. Chat/Work reports alone do not establish a published commit or accessible artifact.

## Combat VFX remaster recovery priority
- Locate the reported full-catalog captures (589 moves, 1,178 images, execution and impact) from the prior Work session if accessible; validate the actual count and move IDs. If unavailable, mark missing and regenerate from verified implementation, not invented imagery.
- Publish the original captures and a single labeled MP4 slideshow grouped by all 18 elemental families. Record the source commit, manifest and durable links. A slideshow is not animation footage.
- The prior six-move pilot proof is not evidence of full-catalog completion. Distinguish reports from actual repository and artifact verification; do not claim all 589 are visually approved or Android-certified without evidence.
