extends SceneTree
# Real Godot SubViewport pixels, not root HUD screenshots or upscaled images.
const Dungeon=preload("res://dungeon_view.gd")
const Quality=preload("res://world_render_quality.gd")
class ReviewDungeon extends "res://dungeon_view.gd":
	func load_layout_history()->void:pass
	func save_layout_history()->void:pass
	func load_control_preferences()->void:pass
	func save_control_preferences()->void:pass
var output:String="user://woods-ultra"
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
	OS.set_environment("KINDRIA_TEST_LOCAL_HOUR","12")
	var view:=ReviewDungeon.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(0,1,0,false,true,943,0)
	view.set_process(false)
	await frames()
	await frames()
	if view.exterior_static_batches<=0 or view.habitat_tall.is_empty() or view.exterior_vistas.is_empty():
		push_error("Missing authored Whisperwood scenery");quit(2);return
	var sites:Dictionary={"spawn":view.run.player}
	var rooms:Array=view.run.rooms.duplicate()
	rooms.sort_custom(func(a:Rect2i,b:Rect2i):return a.get_area()>b.get_area())
	if rooms.is_empty():push_error("Missing rooms");quit(2);return
	sites["room"]=rooms[0].get_center()
	var distance:float=INF
	for room in rooms:
		var cell:Vector2i=room.get_center()
		for vista in view.exterior_vistas:
			var d:float=Vector2(cell-vista).length_squared()
			if d<distance:distance=d;sites["vista"]=cell
	for site in sites:
		var cell:Vector2i=sites[site]
		view.run.player=cell
		view.run.reveal()
		view.sync()
		view.pet.position=view.pos(cell)
		view.update_dungeon_camera(view.pos(cell),0.0,Vector3.ZERO,true)
		var camera_pose:Transform3D=view.camera.transform
		var camera_width:float=view.camera.size
		var variants:Array=[Vector2i(0,12),Vector2i(1,12),Vector2i(2,12)]
		if site=="vista":variants.append_array([Vector2i(2,6),Vector2i(2,21)])
		for variant in variants:
			var mode:int=variant.x
			var hour:int=variant.y
			OS.set_environment("KINDRIA_TEST_LOCAL_HOUR",str(hour))
			view.refresh_daylight(true)
			view.update_exterior_world(0.0)
			view.update_living_ambient(0.0)
			view.render_quality=mode
			view.apply_world_render_quality()
			await frames()
			await frames()
			var shot:Image=view.viewport.get_texture().get_image()
			var size:Vector2i=view.viewport.size
			if shot==null or shot.is_empty() or shot.get_size()!=size or view.camera.size!=camera_width or not view.camera.transform.is_equal_approx(camera_pose):
				push_error("Viewport capture or camera parity failed");quit(2);return
			if mode==2 and maxi(size.x,size.y)!=3840:
				push_error("Not a native 4K render target");quit(2);return
			if mode==1 and maxi(size.x,size.y)!=2560:
				push_error("Not a native 2K render target");quit(2);return
			var file:String="%s-mode%d-hour%02d.png"%[site,mode,hour]
			if shot.save_png(output.path_join(file))!=OK:
				push_error("Could not save raw viewport image");quit(2);return
			records.append({"site":site,"mode":mode,"hour":hour,"file":file,"width":size.x,"height":size.y,"camera_width":camera_width,"field_size":[view.area.size.x,view.area.size.y],"msaa":int(view.viewport.msaa_3d),"cell":[cell.x,cell.y]})
	var manifest:=FileAccess.open(output.path_join("capture.json"),FileAccess.WRITE)
	if manifest==null:quit(2);return
	manifest.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"seed":943,"raw_subviewport":true,"resized_after_render":false,"staged_positions":true,"physical_android":false,"art_approved":false,"captures":records},"\t"))
	manifest.close()
	view.queue_free()
	await process_frame
	print("KINDRIA_A44_18_ULTRA_CAPTURE_PASS captures=",records.size())
	quit(0)
