"""Render every authored forest GLB at full source detail, in two views.
Technical capture is not human artistic approval. Blender CPU Cycles.
"""
import bpy, hashlib, json, pathlib, sys
from mathutils import Vector

root,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[sys.argv.index("--")+1:])
out.mkdir(parents=True,exist_ok=True)
audit=json.loads((root/"catalog-audit.json").read_text())["assets"]
assets={n:r for n,r in audit.items() if n.startswith("dungeon_forest_")}
required={"wall","rock_0","rock_1","rock_2","span","dais","vista","secondary_vista",
          "habitat","oak_habitat","tall_habitat","spreading_habitat","exterior","landmark",
          "young_grove","distant_grove","distant_spreading","groundcover","carpet",
          "understory","fern_understory","moss_understory","cluster","shrine","detail",
          "corner","terrace","floor_detail","threshold","life"}
assert required <= {n.removeprefix("dungeon_forest_") for n in assets}
assert set(assets)=={p.stem for p in root.glob("dungeon_forest_*.glb")}
assert len({r["sha256"] for r in assets.values()})==len(assets)

def aim(obj,target):
    obj.rotation_euler=(target-obj.location).to_track_quat("-Z","Y").to_euler()

def light(scene,name,offset,target,power,color,size):
    lamp=bpy.data.lights.new(name,"AREA")
    lamp.energy=power;lamp.color=color;lamp.shape="DISK";lamp.size=size
    obj=bpy.data.objects.new(name,lamp);scene.collection.objects.link(obj)
    obj.location=target+Vector(offset);aim(obj,target)

rows=[]
for name,row in sorted(assets.items()):
    path=root/(name+".glb")
    assert row["technical_pass"] and hashlib.sha256(path.read_bytes()).hexdigest()==row["sha256"]
    bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(path))
    scene=bpy.context.scene
    points=[obj.matrix_world@Vector(corner) for obj in scene.objects if obj.type=="MESH" for corner in obj.bound_box]
    assert points,name
    lo=Vector(tuple(min(p[i] for p in points) for i in range(3)))
    hi=Vector(tuple(max(p[i] for p in points) for i in range(3)))
    center=(lo+hi)*.5
    extent=max(hi-lo)
    assert extent>0,name
    scene.render.engine="CYCLES";scene.cycles.device="CPU"
    scene.cycles.samples=24;scene.cycles.use_denoising=False
    scene.render.resolution_x=480;scene.render.resolution_y=480
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.film_transparent=False
    scene.world=bpy.data.worlds.new("neutral art review")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value=(.28,.34,.40,1)
    bg.inputs["Strength"].default_value=.42
    bpy.ops.mesh.primitive_plane_add(size=extent*30,location=(center.x,center.y,lo.z-.025*extent))
    plane=bpy.context.object
    mat=bpy.data.materials.new("neutral stage");mat.diffuse_color=(.12,.15,.14,1)
    plane.data.materials.append(mat)
    camera=bpy.data.cameras.new("asset review")
    camera.type="ORTHO";camera.ortho_scale=extent*1.85
    obj=bpy.data.objects.new("asset review",camera)
    scene.collection.objects.link(obj);scene.camera=obj
    light(scene,"key",(extent*1.1,-extent*1.7,extent*2.5),center,180*extent**2,(1,.86,.70),extent*1.8)
    light(scene,"fill",(-extent*1.8,-extent*.5,extent*1.4),center,75*extent**2,(.66,.83,1),extent*2)
    light(scene,"rim",(extent*.5,extent*1.9,extent*2.1),center,130*extent**2,(.9,1,.80),extent*1.5)
    views=[]
    for label,direction in [("gameplay",(0,-11.3,7.6)),("reverse",(5.5,7.0,4.5))]:
        obj.location=center+Vector(direction).normalized()*extent*4
        aim(obj,center)
        shot=out/(name+"-"+label+".png")
        scene.render.filepath=str(shot);bpy.ops.render.render(write_still=True)
        assert shot.stat().st_size>1000,shot
        views.append({"view":label,"file":shot.name,"sha256":hashlib.sha256(shot.read_bytes()).hexdigest()})
    rows.append({"asset":name,"source_sha256":row["sha256"],"triangles":row["triangles"],
                 "bounds":[list(lo),list(hi)],"views":views,"art_status":"pending_review"})
    print("KINDRIA_AUTHORED_ART_CAPTURE",name,flush=True)
(out/"art-review.json").write_text(json.dumps({"assets":rows,"art_approved":False,"physical_android":False},indent=2))
print("KINDRIA_AUTHORED_ART_CAPTURE_PASS models="+str(len(rows)),flush=True)
