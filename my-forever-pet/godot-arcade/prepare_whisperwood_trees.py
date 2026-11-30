"""Blender A35.1: normalize actual CC0 models for Godot review; preserve textures.
Usage: blender -b --python-exit-code 1 -P prepare_whisperwood_trees.py -- INTAKE OUTPUT
Candidates are deliberately not active gameplay assets before art/clearance approval.
"""
import bpy
import json
import sys
import pathlib
import math
import hashlib
from mathutils import Vector

source, out = map(lambda p:pathlib.Path(p).resolve(),sys.argv[sys.argv.index("--")+1:][:2])
out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((source/"provenance.json").read_text())
assert manifest["license"]=="CC0-1.0"
rows=[]
TRI_CAP=6500
# Photo-scanned ground assets must stay below tree height and fit exterior
# decoration footprints. The rock set is a review group, not a wall module.
GROUND_PROFILES={
    "root_cluster_01":(2.0,.65,3500),
    "tree_stump_02":(1.55,1.20,4000),
    "rock_moss_set_01":(2.05,1.55,6500),
}
def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
def mesh_objects():
    return [o for o in bpy.context.scene.objects if o.type=="MESH"]
def bounds(objects):
    bpy.context.view_layer.update()
    points=[o.matrix_world @ Vector(p) for o in objects for p in o.bound_box]
    return Vector(tuple(min(p[i] for p in points) for i in range(3))),Vector(tuple(max(p[i] for p in points) for i in range(3)))
def tris(objects):
    count=0
    for obj in objects:
        obj.data.calc_loop_triangles()
        count+=len(obj.data.loop_triangles)
    return count

for key,rel in sorted(manifest["tree_candidates"].items()):
    clear()
    bpy.ops.import_scene.gltf(filepath=str(source/"data"/rel))
    objects=mesh_objects()
    assert objects, key
    # Flatten transforms while preserving each imported mesh and material.
    for obj in objects:
        transform=obj.matrix_world.copy()
        obj.parent=None
        obj.matrix_world=transform
        obj.data=obj.data.copy()
    for obj in list(bpy.context.scene.objects):
        if obj.type!="MESH":
            bpy.data.objects.remove(obj,do_unlink=True)
    lo,hi=bounds(objects)
    size=hi-lo
    assert min(size)>0.001,key
    plant_profiles={"fern":(.84,.55,900),"flower":(.62,.48,700),"shrub":(1.08,.78,1300),"fungus":(.55,.36,650),"grass":(.70,.42,700)}
    family=manifest.get("plant_families",{}).get(key)
    width,height,cap=plant_profiles[family] if family else GROUND_PROFILES.get(key,(2.05,2.80,TRI_CAP))
    factor=min(width/max(size.x,size.y),height/size.z)
    pivot=Vector(((lo.x+hi.x)*.5,(lo.y+hi.y)*.5,lo.z))
    for obj in objects:
        from mathutils import Matrix
        obj.matrix_world=Matrix.Scale(factor,4) @ Matrix.Translation(-pivot) @ obj.matrix_world
    before=tris(objects)
    # Preserve source shapes if already affordable; otherwise bounded decimation.
    if before>cap:
        for obj in objects:
            bpy.context.view_layer.objects.active=obj
            mod=obj.modifiers.new("A35 mobile candidate","DECIMATE")
            mod.ratio=min(1.0,cap*.94/before)
            bpy.ops.object.modifier_apply(modifier=mod.name)
    after=tris(objects)
    assert 0<after<=cap,(key,before,after)
    lo,hi=bounds(objects)
    assert abs(lo.z)<.005 and max(hi.x-lo.x,hi.y-lo.y)<=width+.001 and hi.z<=height+.001,(key,lo,hi)
    path=out/("a35_"+key+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_yup=True)
    raw=path.read_bytes()
    assert raw[:4]==b"glTF" and len(raw)>1000,key
    rows.append({"id":key,"source":rel,"file":path.name,"triangles_source":before,"triangles_mobile":after,"bounds_blender":[list(lo),list(hi)],"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()})
    print("KINDRIA_A35_TREE",key,"triangles",after,"source",before)
(out/"trees.json").write_text(json.dumps({"source_commit":__import__("os").environ.get("GITHUB_SHA",""),"provenance":manifest,"art_approved":False,"active_gameplay":False,"candidates":rows},indent=2)+"\n")
print("KINDRIA_A35_TREE_INTAKE_PASS count=",len(rows))
