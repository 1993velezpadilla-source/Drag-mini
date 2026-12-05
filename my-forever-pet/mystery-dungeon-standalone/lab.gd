extends Node3D
# Standalone lab: real dungeon rules, independent presentation and save namespace.
const Rules=preload("res://dungeon_rules.gd")
const PixelArt=preload("res://pixel_pet_art.gd")
const Assembler=preload("res://wall_corner_assembler.gd")
const TILE=1.4
const ANGLES=[15.0,22.0,30.0,48.0,68.0,8.0]
const CAMERA_NAMES=["Ultra Low","Low 3D","Low","Classic","Tactical","Adventure 3D"]
const ADVENTURE_INDEX=5
const ADVENTURE_DISTANCE=3.15
const ADVENTURE_FOV=76.0
const HERO_SCREEN_Y=.42
const REQUIRED=["straight_long","straight_short","straight_tall","straight_roots","corner_convex_a","corner_convex_b","corner_concave"]
var run=Rules.new()
var seed_value:int=943
var angle_index:int=ADVENTURE_INDEX
var view_heading:int=0
var look_start:=Vector2.ZERO
var look_tracking:bool=false
var orbit_controls:HBoxContainer
var bottom_panel:PanelContainer
var cam:Camera3D
var sun_light:DirectionalLight3D
var world_environment:Environment
const WALL_HEIGHTS=[1.35,2.70,4.05]
var wall_height_multiplier:float=4.05
var wall_height_index:int=2
var wall_button:Button
var wall_nodes:Array[MultiMeshInstance3D]=[]
var wall_base_poses:Array=[]
var wall_layer_steps:Array[float]=[]
var wall_core_nodes:Array[MultiMeshInstance3D]=[]
var scenery:Node3D
var actors:Node3D
var hero:Sprite3D
var status:Label
var message:Label
var stairs_button:Button
var camera_button:Button
var calibration:Dictionary={}
var meshes:Dictionary={}
var ready_to_play:bool=false
var fixture_mode:bool=false
var last_facing:int=0
var placement_count:int=0

func _ready()->void:
	fixture_mode="--test-fixture" in OS.get_cmdline_user_args()
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://socket-calibration-v04.json"))
	if data is Dictionary:calibration=data
	build_ui()
	if calibration.is_empty() or not load_modules():
		message.text="Missing Tripo wall kit. Copy the seven GLBs and textures into assets/."
		return
	build_world()
	ready_to_play=true
	restart(seed_value)

func world_pos(cell:Vector2i)->Vector3:
	return Vector3(cell.x*TILE,0,cell.y*TILE)

func load_modules()->bool:
	for name in REQUIRED:
		if fixture_mode:
			# Synthetic geometry is permitted exclusively in the explicit CI mode.
			var box:=BoxMesh.new()
			box.size=Vector3(.15,.15,.15)
			meshes[name]=[{"mesh":box,"local":Transform3D.IDENTITY}]
			continue
		var path:String="res://assets/"+name+".glb"
		if not ResourceLoader.exists(path):return false
		var packed:=load(path) as PackedScene
		if packed==null:return false
		var node:=packed.instantiate() as Node3D
		if node==null:return false
		add_child(node)
		var inv:=node.global_transform.affine_inverse()
		var parts:Array=[]
		var candidates:Array[Node]=node.find_children("*","MeshInstance3D",true,false)
		if node is MeshInstance3D:candidates.append(node)
		for c in candidates:
			var m:=c as MeshInstance3D
			if m.mesh!=null:parts.append({"mesh":m.mesh,"local":inv*m.global_transform})
		node.free()
		if parts.is_empty():return false
		meshes[name]=parts
		for part in parts:
			var core:=central_wall_mesh(part.mesh)
			if core.get_surface_count()>0:
				part["core"]=core
				print("KINDRIA_CORE_CLIP ",name," surfaces=",core.get_surface_count()," height=",core.get_aabb().size.y)
	return true

static func clip_wall_polygon(poly:Array,plane:float,keep_above:bool)->Array:
	var out:Array=[]
	for i in range(poly.size()):
		var a:Dictionary=poly[i]
		var b:Dictionary=poly[(i+1)%poly.size()]
		var inside_a:bool=a.p.y>=plane if keep_above else a.p.y<=plane
		var inside_b:bool=b.p.y>=plane if keep_above else b.p.y<=plane
		if inside_a:out.append(a)
		if inside_a!=inside_b:
			var t:float=(plane-a.p.y)/(b.p.y-a.p.y)
			out.append({"p":a.p.lerp(b.p,t),"n":a.n.lerp(b.n,t).normalized(),"uv":a.uv.lerp(b.uv,t)})
	return out

static func central_wall_mesh(source:Mesh)->ArrayMesh:
	var result:=ArrayMesh.new()
	var bounds:AABB=source.get_aabb()
	var low:float=bounds.position.y+bounds.size.y*.25
	var high:float=bounds.position.y+bounds.size.y*.70
	for surface in range(source.get_surface_count()):
		var arr:Array=source.surface_get_arrays(surface)
		var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var uvs:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
		var indices:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if normals.size()!=vertices.size() or uvs.size()!=vertices.size():continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count:int=indices.size() if not indices.is_empty() else vertices.size()
		var emitted:int=0
		for i in range(0,count-2,3):
			var poly:Array=[]
			for k in range(3):
				var idx:int=indices[i+k] if not indices.is_empty() else i+k
				poly.append({"p":vertices[idx],"n":normals[idx],"uv":uvs[idx]})
			poly=clip_wall_polygon(poly,low,true)
			poly=clip_wall_polygon(poly,high,false)
			for k in range(1,poly.size()-1):
				var a:Vector3=poly[0].p
				var b:Vector3=poly[k].p
				var c:Vector3=poly[k+1].p
				if (b-a).cross(c-a).length_squared()<1e-20:continue
				for q in [poly[0],poly[k],poly[k+1]]:
					st.set_normal(q.n)
					st.set_uv(q.uv)
					st.add_vertex(q.p)
					emitted+=1
		if emitted>0:
			st.set_material(source.surface_get_material(surface))
			st.generate_tangents()
			st.index()
			st.commit(result)
	return result

func build_world()->void:
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	world_environment=env.environment
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#314a31")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e4e8dd")
	env.environment.ambient_light_energy=.32
	add_child(env)
	var sun:=DirectionalLight3D.new()
	sun_light=sun
	sun.rotation_degrees=Vector3(-52,-35,0)
	sun.light_color=Color("#fff7e6")
	sun.light_energy=.58
	sun.shadow_enabled=true
	add_child(sun)
	cam=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect=Camera3D.KEEP_WIDTH
	cam.size=11.8
	add_child(cam)
	cam.current=true

func restart(next_seed:int)->void:
	if not ready_to_play:return
	seed_value=next_seed
	run=Rules.new()
	run.setup(0,1,0,false,true,seed_value,0)
	run.reveal()
	rebuild_floor()
	refresh()

# Scale only world Y. The calibrated XZ sockets and gameplay grid remain intact.
static func height_adjusted(t:Transform3D,height:float)->Transform3D:
	return Transform3D(Basis.from_scale(Vector3(1,height,1))*t.basis,Vector3(t.origin.x,t.origin.y*height,t.origin.z))

func rebuild_floor()->void:
	if is_instance_valid(scenery):
		remove_child(scenery)
		scenery.queue_free()
	scenery=Node3D.new()
	add_child(scenery)
	build_terrain()
	wall_nodes.clear()
	wall_base_poses.clear()
	wall_layer_steps.clear()
	wall_core_nodes.clear()
	var placements:Array[Dictionary]=Assembler.plan(run.cells,seed_value+run.floor_number,calibration)
	placement_count=placements.size()
	var groups:Dictionary={}
	# Spatial chunks preserve frustum culling while sharing imported meshes.
	for p in placements:
		var t:Transform3D=p.transform
		var chunk:=Vector2i(floori(t.origin.x/11.2),floori(t.origin.z/11.2))
		var key:String="%s:%d:%d"%[p.asset,chunk.x,chunk.y]
		if not groups.has(key):groups[key]={"asset":p.asset,"poses":[]}
		groups[key].poses.append(t)
	for group in groups.values():
		for part in meshes[group.asset]:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=part.mesh
			mm.instance_count=group.poses.size()*3
			var poses:Array[Transform3D]=[]
			for i in range(group.poses.size()):
				var raw:Transform3D=group.poses[i]*part.local
				poses.append(raw)
				mm.set_instance_transform(i,height_adjusted(raw,1.35))
			var m:=MultiMeshInstance3D.new()
			m.multimesh=mm
			scenery.add_child(m)
			wall_nodes.append(m)
			wall_base_poses.append(poses)
			var bounds:AABB=part.mesh.get_aabb()
			var sample:Transform3D=height_adjusted(poses[0],1.35)
			var world_bounds:AABB=sample*bounds
			wall_layer_steps.append(maxf(.1,world_bounds.size.y*.82))
			var core_node:MultiMeshInstance3D=null
			if part.has("core"):
				var cm:=MultiMesh.new()
				cm.transform_format=MultiMesh.TRANSFORM_3D
				cm.mesh=part.core
				cm.instance_count=poses.size()*6
				cm.visible_instance_count=0
				core_node=MultiMeshInstance3D.new()
				core_node.multimesh=cm
				scenery.add_child(core_node)
			wall_core_nodes.append(core_node)
	apply_wall_layers()
	if is_instance_valid(actors):
		remove_child(actors)
		actors.queue_free()
	actors=Node3D.new()
	add_child(actors)
	hero=PixelArt.world_sprite(actors,0,1.25)

func build_terrain()->void:
	var low:=Vector2i(100000,100000)
	var high:=Vector2i(-100000,-100000)
	for p in run.cells:
		low=Vector2i(mini(low.x,p.x),mini(low.y,p.y))
		high=Vector2i(maxi(high.x,p.x),maxi(high.y,p.y))
	low-=Vector2i(10,10)
	high+=Vector2i(10,10)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var p:=Vector2i(x,z)
			var center:=world_pos(p)
			var tint:=Color(1,0,0) if run.cells.has(p) else Color(0,0,0)
			for q in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
				st.set_color(tint)
				st.set_normal(Vector3.UP)
				st.add_vertex(center+Vector3(q.x*TILE,-.015,q.y*TILE))
	var m:=MeshInstance3D.new()
	m.mesh=st.commit()
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
render_mode cull_disabled, specular_disabled;
varying vec3 wp;
float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+1.),f.x),f.y);}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
vec2 p=wp.xz;
float coarse=noise2(p*.48);
float grit=noise2(p*15.);
float patches=noise2(p*2.5);
vec3 path=mix(vec3(.14,.09,.042),vec3(.28,.19,.10),coarse*.68+patches*.32);
vec3 forest=mix(vec3(.035,.057,.022),vec3(.11,.16,.056),coarse*.65+patches*.35);
ALBEDO=mix(forest,path,COLOR.r)*(.82+.36*grit);
ROUGHNESS=.96;
}"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	m.material_override=mat
	scenery.add_child(m)

func adventure_forward()->Vector3:
	var d:Vector2i=Rules.DIR8[view_heading]
	return Vector3(d.x,0,d.y).normalized()

# Wall MultiMeshes lack physics bodies; use the gameplay floor mask.
func camera_floor_clear(p:Vector3)->bool:
	for off in [Vector2.ZERO,Vector2(.12,0),Vector2(-.12,0),Vector2(0,.12),Vector2(0,-.12)]:
		var cell:=Vector2i(roundi((p.x+off.x)/TILE),roundi((p.z+off.y)/TILE))
		if not run.cells.has(cell):return false
	return true

func adventure_camera()->void:
	cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	cam.keep_aspect=Camera3D.KEEP_WIDTH
	cam.fov=ADVENTURE_FOV
	cam.near=.04
	var center:=world_pos(run.player)
	var forward:=adventure_forward()
	var right:=forward.cross(Vector3.UP)
	var offset:Vector3=-forward*ADVENTURE_DISTANCE+right*.34
	var fraction:float=0.0
	for i in range(1,33):
		var t:float=float(i)/32.0
		if not camera_floor_clear(center+offset*t):break
		fraction=t
	var height:float=lerpf(2.25,1.48,fraction)
	cam.position=center+offset*fraction+Vector3.UP*height
	var target:Vector3=center+forward*lerpf(.35,2.15,fraction)+Vector3.UP*.64
	cam.look_at(target,Vector3.UP)

func rotate_view(step:int)->void:
	if angle_index!=ADVENTURE_INDEX:return
	view_heading=posmod(view_heading+step,8)
	if ready_to_play:camera_follow(true)

func input_direction(d:Vector2i)->bool:
	if angle_index==ADVENTURE_INDEX:
		var i:int=Rules.DIR8.find(d)
		if i<0:return false
		return move_direction(Rules.DIR8[posmod(i+view_heading,8)])
	return move_direction(d)

func update_adventure_lighting()->void:
	var adventure:bool=angle_index==ADVENTURE_INDEX
	world_environment.ambient_light_color=Color("#dce7e4") if adventure else Color("#e4e8dd")
	world_environment.ambient_light_energy=.48 if adventure else .32
	sun_light.light_color=Color("#fff9ef") if adventure else Color("#fff7e6")
	sun_light.light_energy=.48 if adventure else .58

func camera_follow(immediate:bool=false)->void:
	if immediate:update_adventure_lighting()
	if angle_index==ADVENTURE_INDEX:
		adventure_camera()
		return
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.near=.05
	var a:float=deg_to_rad(ANGLES[angle_index])
	var back:=Vector3(0,sin(a),cos(a))
	var screen_up:=Vector3(0,cos(a),-sin(a))
	var view_size:=get_viewport().get_visible_rect().size
	var height:float=cam.size*view_size.y/maxf(view_size.x,1.0)
	var focus:=world_pos(run.player)+Vector3(0,.625,0)-screen_up*((.5-HERO_SCREEN_Y)*height)
	var desired:=focus+back*16.0
	if immediate:cam.position=desired
	else:cam.position=cam.position.lerp(desired,.24)
	cam.look_at(cam.position-back*16.0,Vector3.UP)

func _process(_dt:float)->void:
	if ready_to_play:camera_follow()

func refresh()->void:
	hero.position=world_pos(run.player)+Vector3(0,.625,0)
	hero.texture=PixelArt.adventure_frame(last_facing,"idle")
	# Only the visible region is represented; no enemy AI is run by rendering.
	for node in actors.get_children():
		if node!=hero:
			actors.remove_child(node)
			node.queue_free()
	for e in run.enemies:
		var p:Vector2i=e.pos
		if not run.revealed.has(p) or Vector2(p-run.player).length()>8:continue
		var enemy:=Sprite3D.new()
		enemy.texture=PixelArt.enemy_pixel_texture(str(e.get("species","sporeling")),0,"idle",0)
		enemy.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
		enemy.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		enemy.pixel_size=1.15/48.0
		enemy.position=world_pos(p)+Vector3(0,.575,0)
		actors.add_child(enemy)
	if run.revealed.has(run.stairs):
		var marker:=Label3D.new()
		marker.text="STAIRS"
		marker.font_size=36
		marker.pixel_size=.012
		marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		marker.position=world_pos(run.stairs)+Vector3(0,.22,0)
		actors.add_child(marker)
	status.text="Whisperwood  B%d/%d   HP %d/%d   Turn %d"%[run.floor_number,run.floor_count,run.hp,run.max_hp,run.turns]
	message.text=run.message if not run.message.is_empty() else "Find the stairs"
	stairs_button.disabled=run.player!=run.stairs or not run.stairs_available() or run.finished
	if run.finished:message.text="Expedition complete" if run.success else "Expedition ended — New Seed"
	camera_follow(true)

func move_direction(d:Vector2i)->bool:
	if not ready_to_play or run.finished:return false
	var i:int=Rules.DIR8.find(d)
	if i<0:return false
	last_facing=i
	var accepted:bool=run.move(run.player+d)
	if accepted:refresh()
	return accepted

func strike()->void:
	if not ready_to_play or run.finished:return
	run.attack(false)
	refresh()

func descend()->void:
	if not ready_to_play:return
	var before:int=run.floor_number
	if run.descend():
		if run.floor_number!=before:rebuild_floor()
		refresh()

func apply_wall_layers()->void:
	var layers:int=clampi(roundi(wall_height_multiplier/1.35),1,3)
	for j in range(wall_nodes.size()):
		var mm:MultiMesh=wall_nodes[j].multimesh
		var poses:Array=wall_base_poses[j]
		var core_node:MultiMeshInstance3D=wall_core_nodes[j]
		if is_instance_valid(core_node):
			var cm:MultiMesh=core_node.multimesh
			var repeats:int=(layers-1)*2
			for i in range(poses.size()):
				var t:Transform3D=height_adjusted(poses[i],1.35)
				var full:AABB=t*mm.mesh.get_aabb()
				var core:AABB=t*cm.mesh.get_aabb()
				var step:float=core.size.y*.94
				for k in range(repeats):
					var ct:Transform3D=t
					ct.origin.y+=full.position.y-core.position.y+k*step
					cm.set_instance_transform(k*poses.size()+i,ct)
				t.origin.y+=repeats*step
				mm.set_instance_transform(i,t)
			cm.visible_instance_count=repeats*poses.size()
			mm.visible_instance_count=poses.size()
			continue
		for layer in range(layers):
			for i in range(poses.size()):
				var t:Transform3D=height_adjusted(poses[i],1.35)
				t.origin.y+=layer*wall_layer_steps[j]
				mm.set_instance_transform(layer*poses.size()+i,t)
		mm.visible_instance_count=layers*poses.size()

func cycle_wall_height()->void:
	wall_height_index=(wall_height_index+1)%WALL_HEIGHTS.size()
	wall_height_multiplier=WALL_HEIGHTS[wall_height_index]
	if is_instance_valid(wall_button):wall_button.text="Walls ×%d"%(wall_height_index+1)
	if ready_to_play:
		apply_wall_layers()
		camera_follow(true)

func cycle_angle()->void:
	angle_index=(angle_index+1)%ANGLES.size()
	wall_height_index=2 if angle_index==ADVENTURE_INDEX else 0
	wall_height_multiplier=WALL_HEIGHTS[wall_height_index]
	if is_instance_valid(wall_button):wall_button.text="Walls ×%d"%(wall_height_index+1)
	if ready_to_play:apply_wall_layers()
	update_camera_label()
	if ready_to_play:camera_follow(true)

func update_camera_label()->void:
	if is_instance_valid(camera_button):
		camera_button.text="Adventure 3D" if angle_index==ADVENTURE_INDEX else "%s %d°"%[CAMERA_NAMES[angle_index],int(ANGLES[angle_index])]
	if is_instance_valid(orbit_controls):orbit_controls.visible=angle_index==ADVENTURE_INDEX
	if is_instance_valid(bottom_panel):bottom_panel.offset_top=-284 if angle_index==ADVENTURE_INDEX else -228

func make_button(parent:Node,label_text:String,action:Callable)->Button:
	var btn:=Button.new()
	btn.text=label_text
	btn.custom_minimum_size=Vector2(76,52)
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

func build_ui()->void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=PanelContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var top:=VBoxContainer.new()
	panel.add_child(top)
	status=Label.new()
	status.text="Mystery Dungeon Standalone V0.9.8"
	top.add_child(status)
	message=Label.new()
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	top.add_child(message)
	var bottom:=PanelContainer.new()
	bottom_panel=bottom
	layer.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top=-228
	var controls:=VBoxContainer.new()
	bottom.add_child(controls)
	var actions:=HBoxContainer.new()
	controls.add_child(actions)
	camera_button=make_button(actions,"Camera",cycle_angle)
	camera_button.focus_mode=Control.FOCUS_NONE
	update_camera_label()
	wall_button=make_button(actions,"Walls ×3",cycle_wall_height)
	wall_button.custom_minimum_size.x=60
	make_button(actions,"New Seed",func():restart(seed_value+1))
	stairs_button=make_button(actions,"Stairs",descend)
	stairs_button.disabled=true
	orbit_controls=HBoxContainer.new()
	controls.add_child(orbit_controls)
	make_button(orbit_controls,"Look Left",func():rotate_view(-1))
	make_button(orbit_controls,"Look Right",func():rotate_view(1))
	update_camera_label()
	var pad:=GridContainer.new()
	pad.columns=3
	pad.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	controls.add_child(pad)
	var dirs=[Vector2i(-1,-1),Vector2i.UP,Vector2i(1,-1),Vector2i.LEFT,Vector2i.ZERO,Vector2i.RIGHT,Vector2i(-1,1),Vector2i.DOWN,Vector2i(1,1)]
	var labels=["↖","↑","↗","←","Strike","→","↙","↓","↘"]
	for i in range(dirs.size()):
		var d:Vector2i=dirs[i]
		if d==Vector2i.ZERO:make_button(pad,labels[i],strike)
		else:make_button(pad,labels[i],func():input_direction(d))

func _unhandled_input(event:InputEvent)->void:
	if angle_index!=ADVENTURE_INDEX:
		look_tracking=false
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			look_start=event.position
			look_tracking=true
		else:
			if look_tracking:
				var dx:float=event.position.x-look_start.x
				if absf(dx)>48.0:
					rotate_view(clampi(roundi(dx/90.0),-3,3) if absf(dx)>=90.0 else (1 if dx>0 else -1))
			look_tracking=false

func _unhandled_key_input(event:InputEvent)->void:
	if not event is InputEventKey or not event.pressed or event.echo:return
	var dirs={KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN,KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_Q:Vector2i(-1,-1),KEY_E:Vector2i(1,-1),KEY_Z:Vector2i(-1,1),KEY_C:Vector2i(1,1)}
	if dirs.has(event.keycode):input_direction(dirs[event.keycode])
	elif event.keycode==KEY_A:rotate_view(-1)
	elif event.keycode==KEY_D:rotate_view(1)
	elif event.keycode==KEY_SPACE:strike()
	elif event.keycode==KEY_ENTER:descend()
