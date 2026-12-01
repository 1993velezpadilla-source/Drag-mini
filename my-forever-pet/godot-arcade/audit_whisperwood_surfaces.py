"""A44.13: independently certify generated native 4K surface masters.
Run after bake_whisperwood_surfaces.py. No artistic or Android approval implied.
"""
import hashlib
import json
import pathlib
import sys
import numpy as np
from PIL import Image

EXPECTED = {"leaf_surface.png", "leaf_normal.png", "water_surface.png", "water_normal.png"}

def audit(root, edge=4096):
    manifest = json.loads((root / "manifest.json").read_text())
    assert manifest["resolution"] == edge and not manifest["art_approved"]
    rows = manifest["files"]
    assert len(rows) == 4 and {row["file"] for row in rows} == EXPECTED
    assert {p.name for p in root.glob("*.png")} == EXPECTED
    report = []
    for row in sorted(rows, key=lambda r: r["file"]):
        path = root / row["file"]
        raw = path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        assert row["sha256"] == digest and row["bytes"] == len(raw) and row["edge"] == edge, path
        with Image.open(path) as image:
            assert image.format == "PNG" and image.mode == "RGB" and image.size == (edge, edge), path
            image.verify()
        with Image.open(path) as image:
            pixels = np.asarray(image)
            low = pixels.min(axis=(0, 1)).tolist()
            high = pixels.max(axis=(0, 1)).tolist()
            # A shallow water normal is physically valid when Z stays near 1.
            # Require meaningful X/Y slopes; Z is validated by the unit-vector
            # check rather than an arbitrary minimum contrast.
            channels = 2 if path.stem.endswith("_normal") else 3
            assert all(high[i]-low[i] >= 8 for i in range(channels)), (path, low, high)
            max_normal_error = None
            if path.stem.endswith("_normal"):
                # Decode all texels in stripes, not just a few selected pixels.
                max_normal_error = 0.0
                for y in range(0, edge, 64):
                    normal = pixels[y:y+64].astype(np.float32) / 127.5 - 1.0
                    error = np.abs(np.linalg.norm(normal, axis=2) - 1.0)
                    max_normal_error = max(max_normal_error, float(error.max()))
                    assert normal[:,:,2].min() >= -.004, path
                assert max_normal_error < .012, (path, max_normal_error)
            report.append({"file":path.name,"sha256":digest,"bytes":len(raw),
                           "width":edge,"height":edge,"channel_min":low,"channel_max":high,
                           "max_normal_error":max_normal_error})
    assert len({r["sha256"] for r in report}) == 4
    result = {"resolution":edge,"maps":report,"texels":4*edge*edge,
              "technical_pass":True,"art_approved":False,"physical_android":False}
    (root / "surface-audit.json").write_text(json.dumps(result, indent=2)+"\n")
    print(f"KINDRIA_A44_13_SURFACE_AUDIT_PASS maps=4 edge={edge} texels={4*edge*edge}")
    return result

if __name__ == "__main__":
    audit(pathlib.Path(sys.argv[1]))
