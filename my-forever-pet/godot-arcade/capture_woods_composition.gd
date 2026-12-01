extends SceneTree
# A39.10: actual normal gameplay camera, multiple deterministic layouts.
# Staged camera positions, not a live playthrough; no quality overrides.
const Dungeon=preload("res://dungeon_view.gd")
class ReviewDungeon extends "res://dungeon_view.gd":
	func load_layout_history()->void:pass
	func save_layout_history()->void:pass

var output:String="user://woods-composition"
var records:Array[Dictionary]=[]
var geometry_reviews:Array[Dictionary]=[]

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	call_deferred("capture")

func frames()->void:
	await process_frame
	await RenderingServer.frame_post_draw

# A40.10: inspect actual runtime geometry, not only configured caps.
func audit_mesh(view:ReviewDungeon,name:String)->Dictionary:
	var node:MeshInstance3D=view.geometry.get_node_or_null(NodePath(name)) as MeshInstance3D
	var result:Dictionary={"present":node!=null,"triangles":0,"invalid_vertices":0,"unsafe_triangles":0,"moving_vertices":0}
	if node==null or node.mesh==null:return result
	var faces:PackedVector3Array=node.mesh.get_faces()
	var transform:Transform3D=node.transform
	result.triangles=faces.size()/3
	for i in range(0,faces.size()-2,3):
		var a:Vector3=transform*faces[i]
		var b:Vector3=transform*faces[i+1]
		var c:Vector3=transform*faces[i+2]
		if not a.is_finite() or not b.is_finite() or not c.is_finite():
			result.invalid_vertices+=1
			continue
		var bounds:=AABB(a,Vector3.ZERO).expand(b).expand(c)
		if not view.scenery_clear_of_floor(bounds):result.unsafe_triangles+=1
	for i in range(node.mesh.get_surface_count()):
		var arrays:Array=node.mesh.surface_get_arrays(i)
		if arrays.is_empty() or arrays[Mesh.ARRAY_TEX_UV]==null:continue
		var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
		if name in ["WoodsBotanicalArchitecture","WoodsWaterBankReeds","WoodsEnchantedUnderstory"]:
			for value in uv:
				if value.x>.001:result.moving_vertices+=1
	return result

func audit_forest(view:ReviewDungeon,seed_value:int)->Dictionary:
	var layers:Dictionary={}
	for name in ["WoodsMicrodetails","WoodsBotanicalArchitecture","WoodsWaterSurfaceFoam","WoodsWaterBankReeds","WoodsEnchantedUnderstory","WoodsOrganicBanks","WoodsBankRoots"]:
		layers[name]=audit_mesh(view,name)
	var dragonflies:int=0
	if is_instance_valid(view.woods_dragonflies):
		dragonflies=view.woods_dragonflies.multimesh.instance_count
	var pools:int=0
	for host in view.woods_water_hosts:
		if not view.woods_water_pool_faces(host).is_empty():pools+=1
	var overlap:int=0
	for cell in view.woods_botanical_cells:
		if view.woods_micro_cells.has(cell):overlap+=1
	return {"seed":seed_value,"layers":layers,"tree_hosts":view.woods_botanical_hosts.size(),"water_hosts":view.woods_water_hosts.size(),"verified_pools":pools,"dragonflies":dragonflies,"reserved_cell_overlap":overlap,"micro_cells":view.woods_micro_cells.size(),"botanical_cells":view.woods_botanical_cells.size()}

func capture()->void:
	DisplayServer.window_set_size(Vector2i(540,960))
	root.size=Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(output)
	for seed_value in [943,1837,4093]:
		var view=ReviewDungeon.new()
		root.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.setup(0,1,0,false,true,seed_value,0)
		view.set_process(false)
		if view.exterior_static_batches<=0 or view.habitat_tall.is_empty() or view.habitat_low.is_empty():
			push_error("Missing authored forest layers");quit(2);return
		geometry_reviews.append(audit_forest(view,seed_value))
		var sites:Dictionary={}
		var rooms:Array=view.run.rooms.duplicate()
		rooms.sort_custom(func(a:Rect2i,b:Rect2i):return a.get_area()>b.get_area())
		if rooms.is_empty():
			push_error("Missing rooms");quit(2);return
		var start:Vector2i=view.run.player
		sites["spawn"]=start
		var room:Rect2i=rooms[0]
		sites["room"]=room.get_center()
		var edge:Vector2i=room.get_center()
		var edge_score:float=-INF
		var corridor:Vector2i=start
		var corridor_score:float=-INF
		for q in view.run.cells:
			if room.has_point(q):
				var score:float=Vector2(q-room.get_center()).length_squared()
				if score>edge_score:edge_score=score;edge=q
			var in_room:bool=false
			for r in rooms:
				if r.has_point(q):in_room=true;break
			if not in_room:
				var score:float=-Vector2(q-start).length_squared()
				if score>corridor_score:corridor_score=score;corridor=q
		sites["room_edge"]=edge
		if corridor_score>-INF:sites["corridor"]=corridor
		# Select the room center closest to the accepted scenic feature.
		if not view.exterior_vistas.is_empty():
			var nearest:Vector2i=room.get_center()
			var dist:float=INF
			for r in rooms:
				var q:Vector2i=r.get_center()
				for vista in view.exterior_vistas:
					var d:float=Vector2(q-vista).length_squared()
					if d<dist:dist=d;nearest=q
			sites["vista"]=nearest
		for label in sites:
			var cell:Vector2i=sites[label]
			if not view.run.cells.has(cell):continue
			view.run.player=cell
			view.run.reveal()
			view.sync()
			view.pet.position=view.pos(cell)
			for hour in [6.0,12.0,21.0]:
				OS.set_environment("KINDRIA_TEST_LOCAL_HOUR",str(hour))
				view.refresh_daylight(true)
				view.update_exterior_world(.016)
				view.update_living_ambient(.016)
				view.update_dungeon_camera(view.pos(cell),0.0,Vector3.ZERO,true)
				await frames()
				await frames()
				var file:String="%d-%s-%02d.png"%[seed_value,label,int(hour)]
				var shot:Image=root.get_texture().get_image()
				if shot.save_png(output.path_join(file))!=OK:
					push_error("Failed composition capture");quit(2);return
				records.append({"seed":seed_value,"site":label,"cell":[cell.x,cell.y],"hour":hour,"file":file,"camera_width":view.camera.size,"tall":view.habitat_tall.size(),"understory":view.habitat_low.size(),"groundcover":view.woods_groundcover_count,"vistas":view.exterior_vistas.size()})
		view.queue_free()
		await process_frame
	var manifest:=FileAccess.open(output.path_join("composition.json"),FileAccess.WRITE)
	if manifest==null:quit(2);return
	manifest.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"normal_camera":true,"staged_positions":true,"art_approved":false,"physical_android":false,"captures":records,"a40_geometry":geometry_reviews},"\t"))
	manifest.close()
	print("KINDRIA_A40_GEOMETRY_REVIEW ",JSON.stringify(geometry_reviews))
	print("KINDRIA_A39_COMPOSITION_PASS captures=",records.size())
	quit(0)
