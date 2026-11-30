extends SceneTree
# A39.10: actual normal gameplay camera, multiple deterministic layouts.
# Staged camera positions, not a live playthrough; no quality overrides.
const Dungeon=preload("res://dungeon_view.gd")
class ReviewDungeon extends "res://dungeon_view.gd":
	func load_layout_history()->void:pass
	func save_layout_history()->void:pass

var output:String="user://woods-composition"
var records:Array[Dictionary]=[]

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	call_deferred("capture")

func frames()->void:
	await process_frame
	await RenderingServer.frame_post_draw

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
	manifest.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"normal_camera":true,"staged_positions":true,"art_approved":false,"physical_android":false,"captures":records},"\t"))
	manifest.close()
	print("KINDRIA_A39_COMPOSITION_PASS captures=",records.size())
	quit(0)
