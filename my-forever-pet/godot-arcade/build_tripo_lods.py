"""Generate Tripo-only LOD candidates from certified source GLBs.
Run with Blender:
  blender -b --factory-startup --python-exit-code 1 --python build_tripo_lods.py -- SOURCE_DIR OUTPUT_DIR
Source files are never overwritten. Output requires independent Godot and visual approval.
"""
import bpy
import bmesh
import hashlib
import json
import math
import shutil
import sys
from pathlib import Path
from mathutils import Vector

TIERS = (("near", .25, 20000), ("mid", .08, 5000), ("far", .025, 1200))
EXPECTED_COUNT = 86
EXPECTED_TRIANGLES = 4972822

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.import_scene.gltf(filepath=str(path))
    if "FINISHED" not in result:
        raise RuntimeError(f"Import failed: {path}")
    objects = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objects:
        raise ValueError(f"No meshes: {path}")
    return objects

def triangles(objects):
    total = 0
    for obj in objects:
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total

def bounds(objects):
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(corner)
               for obj in objects for corner in obj.bound_box]
    lo = [min(v[i] for v in corners) for i in range(3)]
    hi = [max(v[i] for v in corners) for i in range(3)]
    if not all(math.isfinite(v) for v in lo + hi):
        raise ValueError("Nonfinite bounds")
    return lo, hi

def signature(objects):
    return {m.name for obj in objects for m in obj.data.materials if m is not None}

def validate_uv(objects):
    if not all(o.data.uv_layers and o.data.materials for o in objects):
        raise ValueError("Missing UV or material")

def check_bounds(original, reduced):
    lo, hi = original
    scale = max(hi[i] - lo[i] for i in range(3))
    if scale <= 0:
        raise ValueError("Degenerate source")
    delta = max(abs(x-y) for a,b in zip(original,reduced) for x,y in zip(a,b))
    if delta > scale * .05:
        raise ValueError(f"LOD bounds drift {delta/scale:.3%}")
    return delta / scale

def build(src, dst):
    src, dst = src.resolve(), dst.resolve()
    if dst == src or dst.is_relative_to(src) or src.is_relative_to(dst):
        raise ValueError("Use separate source and output directories")
    paths = sorted(src.glob("*.glb"))
    if len(paths) != EXPECTED_COUNT:
        raise ValueError(f"Expected {EXPECTED_COUNT} originals, got {len(paths)}")
    if dst.exists() and any(dst.iterdir()):
        raise ValueError("Output directory must be empty")
    dst.mkdir(parents=True, exist_ok=True)
    records = []
    original_total = 0
    for path in paths:
        original = load(path)
        validate_uv(original)
        count = triangles(original)
        original_total += count
        original_bounds = bounds(original)
        materials = signature(original)
        source_hash = sha(path)
        for tier, fraction, cap in TIERS:
            target = min(cap, max(4, int(count * fraction)))
            ratio = min(1., target / count)
            out = dst / f"{path.stem}__{tier}.glb"
            previous = None
            stalled = 0
            for attempt in range(1, 9):
                objects = load(path)
                for obj in objects:
                    obj.data = obj.data.copy()
                    bpy.ops.object.select_all(action="DESELECT")
                    obj.select_set(True)
                    bpy.context.view_layer.objects.active = obj
                    if stalled >= 2:
                        # Clean coincident vertices and degenerate edges on a fresh
                        # copy; do not delete disconnected visible components.
                        bm = bmesh.new()
                        bm.from_mesh(obj.data)
                        extent = max(obj.dimensions)
                        distance = max(1e-9, extent * (1e-6 if stalled < 4 else 1e-5))
                        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=distance)
                        bmesh.ops.dissolve_degenerate(bm, edges=list(bm.edges), dist=distance)
                        bm.to_mesh(obj.data)
                        bm.free()
                        obj.data.update()
                    mod = obj.modifiers.new("Tripo source LOD", "DECIMATE")
                    mod.decimate_type = "COLLAPSE"
                    mod.ratio = ratio
                    mod.use_collapse_triangulate = True
                    bpy.ops.object.modifier_apply(modifier=mod.name)
                validate_uv(objects)
                if signature(objects) != materials:
                    raise ValueError(f"Material slots changed: {path.name}/{tier}")
                result = bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB",
                                                   export_animations=False)
                if "FINISHED" not in result:
                    raise ValueError(f"Export failed: {out}")
                restored = load(out)
                validate_uv(restored)
                reduced = triangles(restored)
                if signature(restored) != materials:
                    raise ValueError(f"Material names changed after export: {out.name}")
                if 0 < reduced <= cap and reduced < count:
                    break
                if reduced <= 0:
                    raise ValueError(f"Empty LOD: {out.name}")
                print("TRIPO_LOD_RETRY", out.name, attempt, reduced, cap, flush=True)
                stalled = stalled + 1 if reduced == previous else 0
                previous = reduced
                ratio *= min(.90, (cap / reduced) * .95)
            else:
                out.unlink(missing_ok=True)
                raise ValueError(f"LOD cannot meet hard cap after topology cleanup: {out.name} {reduced}/{count}")
            fallback = None
            try:
                drift = check_bounds(original_bounds, bounds(restored))
            except ValueError:
                # A distant silhouette may lose a protruding branch or leaf.
                # Reuse the same source's already validated intermediate LOD
                # instead of accepting drift or substituting a legacy model.
                if tier != "far":
                    raise
                mid = next(r for r in reversed(records)
                           if r["source"] == path.name and r["tier"] == "mid")
                shutil.copyfile(dst / mid["file"], out)
                restored = load(out)
                validate_uv(restored)
                if signature(restored) != materials:
                    raise ValueError(f"Fallback materials changed: {out.name}")
                reduced = triangles(restored)
                if reduced != mid["triangles"] or reduced > 5000:
                    raise ValueError(f"Fallback geometry changed: {out.name}")
                drift = check_bounds(original_bounds, bounds(restored))
                fallback = "mid_same_source_bounds"
                print("TRIPO_LOD_QUALITY_FALLBACK", out.name, reduced, flush=True)
            records.append({"source": path.name, "source_sha256": source_hash,
                            "source_triangles": count, "tier": tier, "file": out.name,
                            "sha256": sha(out), "triangles": reduced,
                            "bounds_drift": drift, "attempts": attempt, "requested_cap": cap,
                            "effective_cap": 5000 if fallback else cap,
                            "quality_fallback": fallback, "material_names": sorted(materials)})
            print("TRIPO_LOD_CANDIDATE", out.name, count, reduced, flush=True)
        if sha(path) != source_hash:
            raise ValueError(f"Source mutated: {path}")
    if original_total != EXPECTED_TRIANGLES or len(records) != EXPECTED_COUNT * len(TIERS):
        raise ValueError("Source geometry or output inventory differs")
    (dst / "lod_candidates.json").write_text(json.dumps({
        "schema": 1, "status": "BLENDER_CANDIDATES_ONLY",
        "source_triangles": original_total, "source_count": EXPECTED_COUNT,
        "requires": ["Godot import", "visual comparison", "mobile performance", "runtime coverage"],
        "quality_fallback_count": sum(r["quality_fallback"] is not None for r in records),
        "records": records}, indent=2) + "\n")
    print("TRIPO_LOD_CANDIDATES_PASS", len(records), flush=True)

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--")+1:]
    if len(args) != 2:
        raise SystemExit("Expected SOURCE_DIR OUTPUT_DIR")
    build(Path(args[0]), Path(args[1]))
