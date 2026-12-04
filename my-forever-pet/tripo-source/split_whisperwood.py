"""Recover disconnected source geometry, preserving every original triangle, normal and UV.

Do not assign semantic names or merge small islands without a reviewed mapping.
"""
import argparse
import copy
import hashlib
import json
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components


def recover(src, out):
    doc = json.loads((src / "decoded.gltf").read_text())
    binary = (src / "decoded.bin").read_bytes()
    out.mkdir(parents=True, exist_ok=False)
    (out / "textures").mkdir()
    (out / "models").mkdir()

    def data(i):
        view = doc["bufferViews"][i]
        start = view.get("byteOffset", 0)
        return memoryview(binary)[start:start+view["byteLength"]]

    positions = np.frombuffer(data(3), dtype="<f4").reshape(-1, 3)
    normals = np.frombuffer(data(4), dtype="i1").reshape(-1, 4)
    uv = np.frombuffer(data(5), dtype="<f4").reshape(-1, 2)
    faces = np.frombuffer(data(6), dtype="<u4").reshape(-1, 3)
    assert len(positions) == len(normals) == len(uv) == 2706806
    assert len(faces) == 4972822 and faces.max() < len(positions)
    assert np.isfinite(positions).all() and np.isfinite(uv).all()
    # Exact-position welding is used only for component labels. Export uses
    # original vertex indices, preserving seams, UVs and authored normals.
    welded, inverse = np.unique(positions, axis=0, return_inverse=True)
    inverse = inverse.reshape(-1).astype(np.int32)
    f = inverse[faces]
    a = np.concatenate((f[:, 0], f[:, 1], f[:, 2]))
    b = np.concatenate((f[:, 1], f[:, 2], f[:, 0]))
    graph = coo_matrix((np.ones(len(a), dtype=np.uint8), (a, b)),
                       shape=(len(welded), len(welded))).tocsr()
    del a, b
    count, labels = connected_components(graph, directed=False, return_labels=True)
    del graph
    face_labels = labels[f[:, 0]]
    assert np.array_equal(face_labels, labels[f[:, 1]]) and np.array_equal(face_labels, labels[f[:, 2]])
    del f, inverse, welded, labels
    ordering = np.argsort(face_labels, kind="stable")
    cuts = np.flatnonzero(np.diff(face_labels[ordering])) + 1
    groups = np.split(ordering, cuts)
    groups.sort(key=lambda g: (-len(g), int(g[0])))
    images = []
    for i, source in enumerate(doc["images"]):
        name = f"texture_{i:02d}" + (".jpg" if source["mimeType"] == "image/jpeg" else ".png")
        (out / "textures" / name).write_bytes(data(source["bufferView"]))
        images.append({"uri": "../textures/" + name, "name": source["name"]})
    mapping = json.loads((Path(__file__).parent / "component_map.json").read_text())
    assert len(groups) == mapping["components"] == 86
    assert len(groups[-1]) == mapping["additional_component"]["triangles"] == 3452
    aliases = mapping["existing_runtime_aliases"]
    records = []
    for i, group in enumerate(groups):
        name = aliases.get(str(i), f"component_{i:03d}")
        selected = faces[group]
        original, indices = np.unique(selected.reshape(-1), return_inverse=True)
        pos = positions[original].copy()
        lo, hi = pos.min(axis=0), pos.max(axis=0)
        center = (lo+hi)*.5
        center[1] = lo[1] # glTF Y-up; anchor on ground, preserve relative shape.
        pos -= center
        arrays = (pos.astype("<f4"), normals[original], uv[original].astype("<f4"),
                  indices.reshape(-1).astype("<u4"))
        views, accessors, chunks = [], [], []
        offset = 0
        for j, array in enumerate(arrays):
            pad = (-offset)%4
            chunks.append(bytes(pad))
            offset += pad
            raw = array.tobytes()
            view = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw),
                    "target": 34963 if j==3 else 34962}
            if j==1: view["byteStride"] = 4
            views.append(view)
            acc = copy.deepcopy(doc["accessors"][j])
            acc.update(bufferView=j, byteOffset=0, count=len(array))
            if j==0: acc.update(min=pos.min(axis=0).tolist(), max=pos.max(axis=0).tolist())
            accessors.append(acc)
            chunks.append(raw)
            offset += len(raw)
        payload = b"".join(chunks)
        model = {"asset": {"version": "2.0", "generator": "Kindria exact-source recovery"},
                 "extensionsUsed": ["KHR_mesh_quantization"], "extensionsRequired": ["KHR_mesh_quantization"],
                 "buffers": [{"uri": name+".bin", "byteLength": len(payload)}],
                 "bufferViews": views, "accessors": accessors, "images": images,
                 "textures": doc["textures"], "materials": doc["materials"],
                 "meshes": [{"primitives": [doc["meshes"][0]["primitives"][0]]}],
                 "nodes": [{"mesh": 0, "name": name}], "scenes": [{"nodes": [0]}], "scene": 0}
        model_path = out/"models"/(name+".gltf")
        model_path.write_text(json.dumps(model))
        (out/"models"/(name+".bin")).write_bytes(payload)
        records.append({"component_id":i,"name":name,"triangles":len(group),"vertices":len(original),
                        "source_min":lo.tolist(),"source_max":hi.tolist(),
                        "source_anchor":center.tolist(),"sha256":hashlib.sha256(payload).hexdigest()})
    assert sum(x["triangles"] for x in records) == len(faces)
    report = {"status":"COMPONENTS_RECOVERED_NOT_ART_APPROVED", "graph_components":count,
              "exported_components":len(records),"primary_components":85,"additional_components":1,"triangles":len(faces),"models":records}
    (out/"recovery.json").write_text(json.dumps(report,indent=2))
    print("WHISPERWOOD_TRIANGLE_CONSERVATION_PASS",len(faces),"components",len(records))
    return report


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("output",type=Path)
    args=p.parse_args()
    recover(args.source,args.output)
