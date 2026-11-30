"""Render actual normalized tree candidates, not AI concept images.
Blender: -b -t 4 --python-exit-code 1 -P review_whisperwood_trees.py -- CANDIDATES
"""
import bpy, math, json, pathlib, sys
from mathutils import Vector
root=pathlib.Path(sys.argv[sys.argv.index("--")+1]).resolve()
data=json.loads((root/"trees.json").read_text())
out=root/"previews"
out.mkdir(exist_ok=True)
def aim(obj,target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
def light(name,location,power,color,size,target):
    lamp=bpy.data.lights.new(name,"AREA")
    lamp.energy=power;lamp.color=color;lamp.shape="DISK";lamp.size=size
    obj=bpy.data.objects.new(name,lamp)
    bpy.context.scene.collection.objects.link(obj)
    obj.location=location;aim(obj,target)
for row in data["candidates"]:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(root/row["file"]))
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.device="CPU"
    # Ubuntu Blender is compiled without OpenImageDenoiser.
    scene.cycles.samples=24
    scene.cycles.use_denoising=False
    scene.render.resolution_x=320;scene.render.resolution_y=400
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.film_transparent=False
    scene.world=bpy.data.worlds.new("neutral forest preview")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value=(.28,.34,.40,1)
    bg.inputs["Strength"].default_value=.42
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.02))
    plane=bpy.context.object
    mat=bpy.data.materials.new("neutral stage")
    mat.diffuse_color=(.12,.15,.14,1)
    plane.data.materials.append(mat)
    camera=bpy.data.cameras.new("orthographic review")
    camera.type="ORTHO";camera.ortho_scale=4.0
    obj=bpy.data.objects.new("orthographic review",camera)
    scene.collection.objects.link(obj)
    obj.location=(3.4,-5.5,4.4);aim(obj,(0,0,1.38));scene.camera=obj
    light("warm key",(1,-4,6),650,(1,.84,.65),4,(0,0,1.2))
    light("cool fill",(-4,-1,3),250,(.63,.83,1),5,(0,0,1.2))
    light("rim",(1,4,5),500,(.9,1,.76),3,(0,0,1.6))
    path=out/(row["id"]+".png")
    scene.render.filepath=str(path)
    bpy.ops.render.render(write_still=True)
    assert path.stat().st_size>1000
    print("KINDRIA_A35_TREE_RENDER",row["id"],flush=True)
print("KINDRIA_A35_REVIEW_PASS",len(data["candidates"]),flush=True)
