"""Normalize original imported trees for art inspection; never simplify source meshes."""
import bpy,json,sys,pathlib,hashlib
from mathutils import Vector,Matrix
source,out=map(pathlib.Path,sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=False)
manifest=json.loads((source/"provenance.json").read_text())
rows=[]
def bounds(objects):
    bpy.context.view_layer.update()
    pts=[o.matrix_world @ Vector(p) for o in objects for p in o.bound_box]
    return Vector(tuple(min(p[i] for p in pts) for i in range(3))),Vector(tuple(max(p[i] for p in pts) for i in range(3)))
def triangles(objects):
    for o in objects:o.data.calc_loop_triangles()
    return sum(len(o.data.loop_triangles) for o in objects)
for key,rel in manifest["tree_candidates"].items():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(source/"data"/rel))
    objects=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    assert objects,key
    before=triangles(objects)
    materials={m.name for o in objects for m in o.data.materials if m}
    assert before>0 and len(materials)>=2
    lo,hi=bounds(objects)
    size=hi-lo
    assert min(size)>0.001
    scale=min(2.5/max(size.x,size.y),3.1/size.z)
    pivot=Vector(((lo.x+hi.x)*.5,(lo.y+hi.y)*.5,lo.z))
    for o in objects:
        world=o.matrix_world.copy()
        o.parent=None
        o.matrix_world=Matrix.Scale(scale,4) @ Matrix.Translation(-pivot) @ world
    for o in list(bpy.context.scene.objects):
        if o.type!="MESH":bpy.data.objects.remove(o,do_unlink=True)
    assert triangles(objects)==before
    path=out/(key+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_yup=True)
    assert path.stat().st_size>1000
    rows.append({"id":key,"file":path.name,"triangles_source":before,"triangles_review":before,"materials":sorted(materials),"bytes":path.stat().st_size,"sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    print("KINDRIA_A36_HIFI_MODEL",key,before,flush=True)
(out/"trees.json").write_text(json.dumps({"provenance":manifest,"candidates":rows,"active_gameplay":False,"art_approved":False},indent=2)+"\n")
