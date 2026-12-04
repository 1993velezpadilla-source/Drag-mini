extends SceneTree
# A44.53.9: isolated actual dungeon preview; no production activation.
# Existing procedural ground, lighting, actors and gameplay remain unchanged.
# All placed static scenery in this experiment is sourced from certified Tripo GLBs.
class TripoPreview extends "res://dungeon_view.gd":
	const SOURCE = "res://assets/whisperwood_recovered/models/"
	var placed:Dictionary={}
	var placements:Array[Dictionary]=[]
	var rejected:int=0
	func load_layout_history()->void:pass
	func save_layout_history()->void:pass
	func woods_boundary_foundation(points:Array[Vector3])->void:pass
	func backdrop_landmarks(wall_cells:Dictionary):pass
	func landscape_terraces(wall_cells:Dictionary):pass
	func fill_habitat_understory(wall_cells:Dictionary):pass
	func natural_boundary(points:Array[Vector3])->bool:return true
	func room_detail(wall_cells:Dictionary):pass
	func passage_thresholds():pass
	func interior_floor_detail():pass
	func fallback_scenery_points(cells:Dictionary,boundary:Dictionary,authored_understory:bool,seed_value:int)->Array[Vector3]:return []
	func woods_premium_cache_finalize()->void:pass
	func prop(parent:Node3D,name_value:String,at:Vector3)->Node3D:
		# Do not substitute legacy shrine/dais meshes in the experimental view.
		if name_value in ["dungeon_forest_dais","dungeon_forest_shrine"]:
			var marker:=Node3D.new()
			parent.add_child(marker)
			marker.position=at
			return marker
		return super.prop(parent,name_value,at)
	func build_exterior_world(wall_cells:Dictionary):
		exterior_distances.clear()
		var queue:Array[Vector2i]=[]
		for q in run.cells:
			exterior_distances[q]=0
			queue.append(q)
		var i:int=0
		while i<queue.size():
			var q:Vector2i=queue[i]
			i+=1
			var dist:int=exterior_distances[q]
			if dist>=9:continue
			for d in Rules.DIR:
				var next:Vector2i=q+d
				if exterior_distances.has(next):continue
				exterior_distances[next]=dist+1
				queue.append(next)
	func build_woods_groundcover(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array)->void:
		# This preview-only procedural terrain is not a replacement model.
		# Lift the dark exterior values, retaining height, color variation and
		# the separate walkable surface. No new or legacy scenery meshes.
		if is_instance_valid(exterior_surface):
			var shader:=Shader.new()
			shader.code="""shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=world_pos.xz;
	float broad=sin(p.x*.59+sin(p.y*.81))*cos(p.y*.61+sin(p.x*.53));
	float fine=sin(p.x*7.2+sin(p.y*6.4))*cos(p.y*8.1-sin(p.x*5.9));
	float moss=smoothstep(-.40,.52,broad*.77+fine*.23);
	vec3 soil=vec3(.17,.12,.063);
	vec3 green=vec3(.17,.30,.085);
	vec3 tint=mix(soil,green,moss);
	ALBEDO=mix(tint,clamp(COLOR.rgb*1.45,vec3(.08),vec3(.55)),.24);
	ROUGHNESS=.95;
	EMISSION=tint*.12;
}
"""
			var material:=ShaderMaterial.new()
			material.shader=shader
			exterior_surface.material_override=material
		# Deterministic candidate placement, using source bounds rather than pivots.
		var specs:Array=[
			["waterfall_01_single_a",[2,3,4,5],3,3.2,3.8],
			["tree_01_oak_a",[2,3,4,5,6],18,3.5,4.6],
			["wall_02_moss_flowers",[1,2],24,1.22,1.4],
			["rock_03_flat",[1,2,3],24,1.04,.70],
			["plant_04_fern_a",[1,2,3,4],36,1.12,1.05],
			["plant_01_broadleaf_a",[1,2,3,4],36,1.12,1.05],
			["plant_09_round_shrub",[1,2,3,4],36,1.15,1.1]
		]
		var candidates:Array[Vector2i]=[]
		for q in exterior_distances:candidates.append(q)
		for spec in specs:
			var id:String=spec[0]
			var parts:Array=rock_parts(SOURCE+id+".glb")
			placed[id]=0
			if parts.is_empty():
				push_error("TRIPO_PREVIEW_MISSING "+id)
				continue
			var ordered:Array[Vector2i]=woods_balanced_cells(candidates,spec[1])
			# Interleave camera-relevant neighborhoods instead of spending the
			# entire family quota in distant exterior sectors.
			var anchors:Array[Vector2i]=[run.player]
			for room in run.rooms:
				var center:Vector2i=room.get_center()
				if not anchors.has(center):anchors.append(center)
			var buckets:Array=[]
			for anchor in anchors:buckets.append([])
			for q in ordered:
				var nearest:int=0
				var distance:float=INF
				for i in range(anchors.size()):
					var d:float=Vector2(q-anchors[i]).length_squared()
					if d<distance:distance=d;nearest=i
				buckets[nearest].append(q)
			for i in range(buckets.size()):
				var anchor:Vector2i=anchors[i]
				buckets[i].sort_custom(func(a:Vector2i,b:Vector2i):return Vector2(a-anchor).length_squared()<Vector2(b-anchor).length_squared())
			ordered.clear()
			var longest:int=0
			for bucket in buckets:longest=maxi(longest,bucket.size())
			for i in range(longest):
				for bucket in buckets:
					if i<bucket.size():ordered.append(bucket[i])
			var poses:Array[Transform3D]=[]
			for q in ordered:
				if poses.size()>=int(spec[2]):break
				if run.cells.has(q):continue
				var local:Vector2i=q-low
				if local.x<1 or local.y<1 or local.x>=width-1 or local.y>=depth-1:continue
				var angle:float=float(posmod(q.x*23+q.y*19,16))*TAU/16.0
				var pose:=Transform3D(Basis(Vector3.UP,angle),Vector3.ZERO)
				var original:=measure_scenery(parts,pose)
				var size:Vector3=original.size
				if not size.is_finite() or minf(size.x,minf(size.y,size.z))<=.0001:continue
				var variation:float=.83+float(posmod(q.x*41+q.y*59+landscape_seed(),35))*.01
				var factor:float=minf(float(spec[3])/maxf(size.x,size.z),float(spec[4])/size.y)*variation
				pose.basis=pose.basis.scaled(Vector3.ONE*factor)
				var scaled:=measure_scenery(parts,pose)
				var center:=scaled.get_center()
				var ground:float=heights[local.y*width+local.x]
				pose.origin=Vector3(q.x*1.4-center.x,ground-.025-scaled.position.y,q.y*1.4-center.z)
				var bounds:=measure_scenery(parts,pose)
				if not scenery_clear_of_floor(bounds):
					rejected+=1
					continue
				var overlap:bool=false
				for item in placements:
					var existing:AABB=item.bounds
					if existing.grow(.04).intersects(bounds):overlap=true;break
				if overlap:continue
				poses.append(pose)
				placements.append({"asset":id,"bounds":bounds,"cell":[q.x,q.y]})
			batch_parts(parts,poses,false,false,false)
			placed[id]=poses.size()
			exterior_static_batches+=parts.size() if not poses.is_empty() else 0
	func build_woods_distant_canopy(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array)->void:pass
	func build_woods_canopy_links(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array)->void:pass
	func build_woods_water_ecosystem(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array)->void:pass
	func build_woods_rock_formations(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array,ecology:Dictionary)->void:pass
	func build_woods_botanical_architecture(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array,ecology:Dictionary)->void:pass
	func build_woods_gap_gardens(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array)->void:pass
	func build_woods_microdetails(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array,ecology:Dictionary)->void:pass
	func build_woods_enchanted_understory(low:Vector2i,width:int,depth:int,heights:PackedFloat32Array,ecology:Dictionary)->void:pass
	func build_woods_dragonflies()->void:pass

func _initialize()->void:
	call_deferred("capture")
func capture()->void:
	DisplayServer.window_set_size(Vector2i(540,960))
	root.size=Vector2i(540,960)
	var output:String="/tmp/tripo-map-preview"
	DirAccess.make_dir_recursive_absolute(output)
	OS.set_environment("KINDRIA_TEST_LOCAL_HOUR","12")
	var view:=TripoPreview.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(0,1,0,false,true,943,0)
	view.set_process(false)
	var total:int=0
	for id in view.placed:
		total+=int(view.placed[id])
	if view.placed.size()!=7 or total<75:
		push_error("No Tripo preview placements")
		quit(2)
		return
	for item in view.placements:
		if not view.scenery_clear_of_floor(item.bounds):
			push_error("Tripo preview overlaps gameplay")
			quit(2)
			return
	var sites:Array[Vector2i]=[view.run.player]
	for room in view.run.rooms:
		if sites.size()>=3:break
		if not sites.has(room.get_center()):sites.append(room.get_center())
	var captures:Array[String]=[]
	var camera_neighborhoods:Array[Dictionary]=[]
	for i in range(sites.size()):
		var cell:Vector2i=sites[i]
		var local_count:int=0
		var local_trees:int=0
		for item in view.placements:
			var q:=Vector2i(int(item.cell[0]),int(item.cell[1]))
			if Vector2(q-cell).length()<=5.0:
				local_count+=1
				if item.asset=="tree_01_oak_a":local_trees+=1
		camera_neighborhoods.append({"cell":[cell.x,cell.y],"radius_tiles":5,"models":local_count,"trees":local_trees})
		view.run.player=cell
		view.run.reveal()
		view.sync()
		view.pet.position=view.pos(cell)
		view.refresh_daylight(true)
		view.update_dungeon_camera(view.pos(cell),0.0,Vector3.ZERO,true)
		for frame in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		var filename:String="tripo-map-%02d.png"%i
		if root.get_texture().get_image().save_png(output.path_join(filename))!=OK:
			quit(2)
			return
		captures.append(filename)
	var manifest:=FileAccess.open(output.path_join("preview.json"),FileAccess.WRITE)
	manifest.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"placed":view.placed,"total":total,"floor_overlap":0,"rejected":view.rejected,"captures":captures,"camera_neighborhoods":camera_neighborhoods,"terrain":"existing procedural surface; preview-only moss/soil material","shrine_dais":"placeholder in preview only","art_approved":false,"android_certified":false}, "\t"))
	manifest.close()
	print("TRIPO_MAP_PREVIEW_PASS ",total," captures=",captures.size()," types=",view.placed)
	quit(0)
