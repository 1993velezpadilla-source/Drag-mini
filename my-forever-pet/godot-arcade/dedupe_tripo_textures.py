"""Externalize identical GLB textures, preserving source geometry.
Candidates require a separate Godot import audit before activation.
Usage: python3 dedupe_tripo_textures.py SOURCE_MODELS OUTPUT_MODELS
"""
import copy
import hashlib
import json
import sys
from pathlib import Path
from optimize_whisperwood_glb import unpack_glb, pack_glb

def digest(data):
    return hashlib.sha256(data).hexdigest()

def convert(raw, textures):
    doc, blob = unpack_glb(raw)
    assert len(doc["buffers"]) == 1 and "uri" not in doc["buffers"][0]
    views = doc["bufferViews"]
    safe_extensions = {"KHR_materials_specular", "KHR_materials_ior", "KHR_materials_clearcoat",
                       "KHR_materials_transmission", "KHR_materials_unlit",
                       "KHR_materials_emissive_strength", "KHR_texture_transform"}
    assert set(doc.get("extensionsUsed", [])) <= safe_extensions, doc.get("extensionsUsed")
    assert all(v.get("buffer", 0) == 0 and not v.get("extensions") for v in views)
    image_views = set()
    image_refs = []
    for image in doc.get("images", []):
        i = image["bufferView"]
        v = views[i]
        start = v.get("byteOffset", 0)
        payload = blob[start:start+v["byteLength"]]
        assert len(payload) == v["byteLength"] and payload
        mime = image["mimeType"]
        ext = {"image/png": ".png", "image/jpeg": ".jpg"}[mime]
        name = digest(payload) + ext
        p = textures / name
        if p.exists():
            assert p.read_bytes() == payload
        else:
            p.write_bytes(payload)
        image_views.add(i)
        image.pop("bufferView")
        image.pop("mimeType")
        image["uri"] = "textures/" + name
        image_refs.append(dict(uri=image["uri"], bytes=len(payload), sha256=digest(payload)))
    remap = {}
    new_views = []
    new_blob = bytearray()
    original_geometry = []
    for i, v in enumerate(views):
        if i in image_views:
            continue
        start = v.get("byteOffset", 0)
        payload = blob[start:start+v["byteLength"]]
        assert len(payload) == v["byteLength"]
        original_geometry.append(payload)
        new_blob.extend(b"\0" * ((-len(new_blob)) % 4))
        item = copy.deepcopy(v)
        item["byteOffset"] = len(new_blob)
        remap[i] = len(new_views)
        new_views.append(item)
        new_blob.extend(payload)
    for a in doc.get("accessors", []):
        if "bufferView" in a:
            a["bufferView"] = remap[a["bufferView"]]
        for kind in ("indices", "values"):
            if kind in a.get("sparse", {}):
                s = a["sparse"][kind]
                s["bufferView"] = remap[s["bufferView"]]
    doc["bufferViews"] = new_views
    doc["buffers"][0]["byteLength"] = len(new_blob)
    out = pack_glb(doc, bytes(new_blob))
    checked, checked_blob = unpack_glb(out)
    for expected, v in zip(original_geometry, checked["bufferViews"], strict=True):
        start = v.get("byteOffset", 0)
        assert checked_blob[start:start+v["byteLength"]] == expected
    for image in checked["images"]:
        assert (textures.parent/image["uri"]).is_file()
    return out, image_refs, digest(b"".join(original_geometry))

def main():
    src, dst = (Path(p).resolve() for p in sys.argv[1:3])
    assert src != dst and not dst.is_relative_to(src) and not src.is_relative_to(dst)
    assert not dst.exists() or not any(dst.iterdir())
    textures = dst/"textures"
    textures.mkdir(parents=True)
    paths = sorted(src.glob("*.glb"))
    assert len(paths) == 86
    expected = {row["name"]: row["triangles"] for row in json.loads((src.parent/"recovery.json").read_text())["models"]}
    assert set(expected) == {p.stem for p in paths}
    rows = []
    for path in paths:
        raw = path.read_bytes()
        out, images, geom = convert(raw, textures)
        (dst/path.name).write_bytes(out)
        rows.append(dict(file=path.name, source_sha256=digest(raw),
                         geometry_sha256=geom, bytes=len(out), original_bytes=len(raw), triangles=expected[path.stem],
                         sha256=digest(out), images=images))
        print("TRIPO_SHARED_TEXTURE_MODEL",path.name,len(raw),len(out),flush=True)
    original = sum(r["original_bytes"] for r in rows)
    meshes = sum(r["bytes"] for r in rows)
    texture_bytes = sum(p.stat().st_size for p in textures.iterdir())
    report = dict(status="EXTERNAL_TEXTURE_CANDIDATES_ONLY", models=rows,
                  original_bytes=original, mesh_bytes=meshes,
                  unique_textures=len(list(textures.iterdir())), texture_bytes=texture_bytes,
                  total_bytes=meshes+texture_bytes, art_approved=False)
    assert report["total_bytes"] < original
    (dst.parent/"shared-texture-report.json").write_text(json.dumps(report,indent=2)+"\n")
    print("TRIPO_SHARED_TEXTURE_PASS",len(rows),original,report["total_bytes"],report["unique_textures"],flush=True)

if __name__ == "__main__":
    main()
