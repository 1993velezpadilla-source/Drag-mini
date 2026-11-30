"""Split the CC0 Poly Haven moss-rock set into six independently usable meshes.
Only source geometry is used. Preserve UVs/materials, weld positions for component
detection only (never modify the actual UV seams), and fail if coverage is poor.
Blender --python-exit-code 1 -P ... -- SOURCE OUTPUT
"""
import bpy, bmesh, pathlib, json, sys, hashlib
from mathutils import Matrix, Vector

source,out=map(pathlib.Path,sys.argv[sys.argv.index("--")+1:][:2])
out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((source/"provenance.json").read_text())
assert manifest["license"]=="CC0-1.0"
rel=manifest["tree_candidates"]["rock_moss_set_01"]
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.gltf(filepath=str(source/"data"/rel))
objects=[o for o in bpy.context.scene.objects if o.type=="MESH"]
assert objects
# Snapshot matrices before changing any parent relationships.
worlds=[o.matrix_world.copy() for o in objects]
groups=[]
total_faces=0
for oi,obj in enumerate(objects):
    mesh=obj.data
    n=len(mesh.vertices)
    parents=list(range(n))
    def find(i):
        while parents[i]!=i:
            parents[i]=parents[parents[i]]
            i=parents[i]
        return i
    def union(a,b):
        a,b=find(a),find(b)
        if a!=b:parents[b]=a
    positions={}
    for v in mesh.vertices:
        # Imported UV islands can duplicate vertices at the same position.
        key=tuple(round(float(x),6) for x in v.co)
        if key in positions:union(v.index,positions[key])
        else:positions[key]=v.index
    for e in mesh.edges:union(*e.vertices)
    members={}
    for v in mesh.vertices:members.setdefault(find(v.index),set()).add(v.index)
    faces={}
    for p in mesh.polygons:
        k=find(p.vertices[0])
        faces[k]=faces.get(k,0)+1
    total_faces+=len(mesh.polygons)
    for k,indices in members.items():
        count=faces.get(k,0)
        if count:groups.append((count,oi,indices))
groups.sort(key=lambda g:(-g[0],g[1],min(g[2])))
assert len(groups)>=6,("Expected six rock components",len(groups))
selected=groups[:6]
coverage=sum(g[0] for g in selected)/total_faces
assert coverage>=.90,("Unexpected fragmented source",coverage)
# Preserve originals in memory but remove them from the export scene.
for obj in list(bpy.context.scene.objects):
    if obj not in objects:bpy.data.objects.remove(obj,do_unlink=True)
for obj in objects:
    obj.parent=None
    for col in list(obj.users_collection):col.objects.unlink(obj)
rows=[]
for i,(count,oi,indices) in enumerate(selected):
    obj=objects[oi].copy()
    obj.data=objects[oi].data.copy()
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world=worlds[oi]
    bm=bmesh.new();bm.from_mesh(obj.data);bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.index not in indices],context="VERTS")
    bm.to_mesh(obj.data);bm.free();obj.data.update()
    bpy.context.view_layer.update()
    points=[obj.matrix_world @ v.co for v in obj.data.vertices]
    lo=Vector(tuple(min(p[a] for p in points) for a in range(3)))
    hi=Vector(tuple(max(p[a] for p in points) for a in range(3)))
    size=hi-lo
    assert min(size)>.0001
    # Fit a 1.4-unit cell including arbitrary yaw, with conservative height.
    scale=min(.94/max(size.x,size.y),.90/size.z)
    pivot=Vector(((lo.x+hi.x)*.5,(lo.y+hi.y)*.5,lo.z))
    obj.matrix_world=Matrix.Scale(scale,4) @ Matrix.Translation(-pivot) @ obj.matrix_world
    bpy.context.view_layer.objects.active=obj;obj.select_set(True)
    obj.data.calc_loop_triangles();before=len(obj.data.loop_triangles)
    if before>1200:
        mod=obj.modifiers.new("Mobile rock budget","DECIMATE");mod.ratio=1120/before
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.data.calc_loop_triangles();after=len(obj.data.loop_triangles)
    assert 0<after<=1200
    bpy.context.view_layer.update()
    points=[obj.matrix_world @ v.co for v in obj.data.vertices]
    lo=Vector(tuple(min(p[a] for p in points) for a in range(3)))
    hi=Vector(tuple(max(p[a] for p in points) for a in range(3)))
    # Edge collapse can move extremal vertices; refit measured final geometry.
    final_size=hi-lo
    assert min(final_size)>.0001,(i,list(final_size))
    factor=min(1.0,.94/max(final_size.x,final_size.y),.90/final_size.z)
    final_pivot=Vector(((lo.x+hi.x)*.5,(lo.y+hi.y)*.5,lo.z))
    obj.matrix_world=Matrix.Scale(factor,4) @ Matrix.Translation(-final_pivot) @ obj.matrix_world
    bpy.context.view_layer.update()
    points=[obj.matrix_world @ v.co for v in obj.data.vertices]
    lo=Vector(tuple(min(p[a] for p in points) for a in range(3)))
    hi=Vector(tuple(max(p[a] for p in points) for a in range(3)))
    assert max(hi.x-lo.x,hi.y-lo.y)<=.941 and hi.z-lo.z<=.901 and abs(lo.z)<.015,(i,list(lo),list(hi))
    key="mossrock"+str(i+1);path=out/("a35_"+key+".glb")
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_yup=True)
    raw=path.read_bytes()
    rows.append({"id":key,"source":rel,"file":path.name,"triangles_source":before,"triangles_mobile":after,"bounds_blender":[list(lo),list(hi)],"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()})
    bpy.data.objects.remove(obj,do_unlink=True)
    print("KINDRIA_A35_ROCK",key,before,after,flush=True)
assert len({r["sha256"] for r in rows})==6
(out/"trees.json").write_text(json.dumps({"source_commit":__import__("os").environ.get("GITHUB_SHA",""),"provenance":manifest,"art_approved":False,"active_gameplay":False,"source_face_coverage":coverage,"candidates":rows},indent=2)+"\n")
print("KINDRIA_A35_ROCK_SPLIT_PASS",len(rows),coverage,flush=True)
