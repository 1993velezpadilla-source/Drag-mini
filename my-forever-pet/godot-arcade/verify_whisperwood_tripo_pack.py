"""A44.52 asset intake preflight, not runtime visual certification.

Run on the recovered 85-model pack after extracting it under
assets/whisperwood_recovered/models. No substitute assets are generated.
"""
import argparse
import hashlib
import json
import struct
from pathlib import Path
from urllib.parse import unquote, urlsplit

EXPECTED = 85
REQUIRED = {
    "tree_01_oak_a", "plant_04_fern_a", "plant_01_broadleaf_a",
    "plant_09_round_shrub", "wall_02_moss_flowers", "rock_03_flat",
    "waterfall_01_single_a",
}


def read_model(path):
    raw = path.read_bytes()
    if path.suffix.lower() == ".glb":
        if len(raw) < 20:
            raise ValueError("truncated GLB")
        magic, version, size, chunk_size, chunk_type = struct.unpack_from("<5I", raw)
        if (magic, version, size, chunk_type) != (0x46546C67, 2, len(raw), 0x4E4F534A):
            raise ValueError("invalid GLB header")
        if chunk_size > len(raw) - 20:
            raise ValueError("truncated GLB JSON")
        model = json.loads(raw[20:20+chunk_size])
    else:
        model = json.loads(raw)
    if model.get("asset", {}).get("version") != "2.0":
        raise ValueError("glTF 2.0 required")
    if not any(p.get("attributes", {}).get("POSITION") is not None
               for mesh in model.get("meshes", []) for p in mesh.get("primitives", [])):
        raise ValueError("no mesh positions")
    return model, hashlib.sha256(raw).hexdigest()


def verify(root):
    root = root.resolve()
    models = root / "models"
    paths = sorted(p for p in models.rglob("*") if p.is_file() and p.suffix.lower() in (".glb", ".gltf"))
    errors = []
    if len(paths) != EXPECTED:
        errors.append(f"Expected {EXPECTED} recovered models, found {len(paths)}")
    stems = [p.stem for p in paths]
    if len(set(stems)) != len(stems):
        errors.append("Duplicate model names")
    for name in sorted(REQUIRED):
        if not (models / (name + ".gltf")).is_file():
            errors.append("Existing runtime path missing: models/" + name + ".gltf")
    records = []
    for path in paths:
        try:
            if not path.resolve().is_relative_to(root):
                raise ValueError("model escapes pack")
            model, digest = read_model(path)
            dependencies = {}
            for entry in model.get("buffers", []) + model.get("images", []):
                uri = entry.get("uri")
                if uri is None or uri.startswith("data:"):
                    continue
                parsed = urlsplit(uri)
                if parsed.scheme or parsed.netloc or parsed.query or parsed.fragment:
                    raise ValueError("external URI not allowed: " + uri)
                dep = (path.parent / unquote(parsed.path)).resolve()
                if not dep.is_relative_to(root) or not dep.is_file() or not dep.stat().st_size:
                    raise ValueError("missing or invalid dependency: " + uri)
                dependencies[dep.relative_to(root).as_posix()] = hashlib.sha256(dep.read_bytes()).hexdigest()
            records.append({"path": path.relative_to(root).as_posix(), "sha256": digest,
                            "dependencies": dependencies})
        except (ValueError, OSError, KeyError, TypeError, struct.error) as exc:
            errors.append(str(path.relative_to(root)) + ": " + str(exc))
    return {"status": "PASS_INTAKE" if not errors else "BLOCKED",
            "model_count": len(paths), "records": records, "errors": errors,
            "limitations": "File structure and dependency inventory only; does not prove provenance, import, visual coverage or zero legacy placements."}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack", nargs="?", type=Path,
                        default=Path(__file__).parent / "assets/whisperwood_recovered")
    args = parser.parse_args()
    report = verify(args.pack)
    print(json.dumps(report, indent=2))
    raise SystemExit(0 if report["status"] == "PASS_INTAKE" else 1)
