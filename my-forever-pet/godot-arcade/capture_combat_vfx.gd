extends SceneTree
# Reproducible developer review, using Dungeon's actual terrain, actors and cast pipeline.
# Confirmed-hit fixtures are staged; this is not a phone recording or live-play certification.
const Dungeon = preload("res://dungeon_view.gd")
const VFX = preload("res://combat_vfx_3d.gd")
const Rules = preload("res://dungeon_rules.gd")
const IDS: Array[String] = ["eos_053","eos_308","eos_129","eos_182","eos_028","eos_234"]
class ReviewDungeon extends "res://dungeon_view.gd":
	func load_layout_history() -> void:
		pass
	func save_layout_history() -> void:
		pass
var output: String = "user://vfx-review"
var detail: bool = false
var stills: bool = false
var gallery: bool=false
var move_ids: Array[String]=IDS.duplicate()

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		if arg=="--detail": detail=true
		if arg=="--stills": stills=true
		if arg=="--gallery":gallery=true
		if arg=="--catalog":move_ids.assign(VFX.MOVE_STYLE.keys())
		if arg.begins_with("--moves="):
			move_ids.clear()
			for id in arg.trim_prefix("--moves=").split(",",false):move_ids.append(id)
	for id in move_ids:
		if not VFX.is_remastered(id):push_error("Unmigrated capture ID: "+id);quit(2);return
	call_deferred("capture")

func frames() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func capture() -> void:
	DisplayServer.window_set_size(Vector2i(540,960))
	root.size=Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(output)
	var view= ReviewDungeon.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(0,1,0,false,true,943,0)
	view.set_process(false)
	view.run.enable_dev_sandbox()
	# Arrange a reproducible test encounter; game data and combat timing remain unchanged.
	var room: Rect2i=view.run.rooms[0]
	for candidate in view.run.rooms:
		if candidate.get_area()>room.get_area():room=candidate
	var source: Vector2i=room.position+Vector2i(1,room.size.y/2)
	view.run.player=source
	view.run.enemies.clear()
	view.run.reveal()
	view.sync()
	view.facing=Vector2i.RIGHT
	for i in range(3):
		view._process(0.016)
		await frames()
	var overlay:=CanvasLayer.new()
	root.add_child(overlay)
	var panel:=PanelContainer.new()
	panel.position=Vector2(12,168)
	panel.custom_minimum_size=Vector2(516,70)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#101a29e8")
	style.border_color=Color("#ba9b68")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left=14;style.content_margin_top=8;style.content_margin_bottom=8
	panel.add_theme_stylebox_override("panel",style)
	overlay.add_child(panel)
	var label:=Label.new()
	label.add_theme_font_size_override("font_size",18)
	panel.add_child(label)
	var metadata: Dictionary={"engine":Engine.get_version_info().string,"renderer":"gl_compatibility","visual_revision":VFX.VISUAL_REVISION,"gallery_crops":gallery,"staged_confirmed_hits":true,"physical_android":false,"detail_camera":detail,"authored_biome_meshes":ResourceLoader.exists("res://assets/dungeon_forest_understory.glb"),"playback":"0.25x","moves":[]}
	var index: int=0
	for id in move_ids:
		view.combat_bursts.clear()
		view.delayed_combat_fx.clear()
		view.retired_impacts.clear()
		view.run.enemies.clear()
		view.combat_vfx_3d.impact_visuals.clear()
		view.combat_vfx_world.clear()
		view.set_combat_facing(Vector2i.RIGHT)
		var profile: Dictionary=view.combat_profile(id)
		var record: Dictionary=Rules.dev_move_record(id)
		var self_cast: bool=str(profile.pattern)=="self"
		var target: Vector2i=source if self_cast else source+Vector2i.RIGHT*(3 if id=="eos_053" and room.size.x>=5 else 1)
		view.run.enemies.append(view.run.make_enemy(source+Vector2i.RIGHT if self_cast else target,100,0,20001))
		view.sync()
		label.text=str(record.name)+"  /  "+str(VFX.MOVE_STYLE[id].design).replace("_"," ").to_upper()+"\n"+("DETAIL CAMERA" if detail else "GAME CAMERA")+" · STAGED "+("EFFECT" if str(record.category)=="status" else "HIT")+" · 0.25× REVIEW"
		var results: Dictionary={} if id=="eos_254" else {target:{"damage":0 if str(record.category)=="status" else 8,"hits":0 if str(record.category)=="status" else 1,"effects":1 if str(record.category)=="status" else 0,"heal":0}}
		var event: Dictionary={"fx":id,"from":source,"to":target,"tiles":[target],"path":[target],"results":results}
		view.begin_player_cast_pose(event)
		view.combat_fx_spawn(event)
		var duration: float=view.combat_bursts[-1].duration
		var peak: float=profile.impact
		var first: int=index
		var samples: int=2 if gallery else 4 if stills else ceili(duration*24.0/0.25)
		var previous: float=0.0
		for i in range(samples):
			var normalized: float=[peak*0.65,peak+0.05][i] if gallery else [0.15,maxf(0.16,peak-0.03),peak+0.05,0.90][i] if stills else minf(0.999,float(i+1)*0.25/24.0/duration)
			view._process((normalized-previous)*duration)
			previous=normalized
			if detail:
				view.camera.size=6.4
				var focus: Vector3=view.pos(source).lerp(view.pos(target),0.45)
				view.camera.position=focus+view.DUNGEON_CAMERA_OFFSET
				view.camera.look_at(focus)
			await frames()
			var shot: Image=root.get_texture().get_image()
			var error: int=shot.get_region(Rect2i(0,225,540,300)).save_jpg(output.path_join(id+("-cast.jpg" if i==0 else "-contact.jpg")),0.94) if gallery else shot.save_png(output.path_join("frame_%04d.png"%index))
			if error!=OK:
				push_error("VFX capture write failed: "+str(error));quit(2);return
			if not gallery and ((stills and i==2) or (not stills and i==clampi(roundi(peak*float(samples))+2,0,samples-1))):shot.save_png(output.path_join(id+".png"))
			index+=1
		metadata.moves.append({"id":id,"name":record.name,"design":VFX.MOVE_STYLE[id].design,"family":record.type,"category":record.category,"duration":duration,"impact_fraction":peak,"first_frame":first,"frames":samples})
		for i in range(6):view._process(0.1)
		if metadata.moves.size()%24==0:print("KINDRIA_VFX_CAPTURE_PROGRESS moves=",metadata.moves.size()," total=",move_ids.size())
	var file:=FileAccess.open(output.path_join("capture.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(metadata,"\t"));file.close()
	view.queue_free()
	await process_frame
	print("KINDRIA_VFX_DUNGEON_CAPTURE_PASS moves=",move_ids.size()," frames=",index," staged=true physical_android=false")
	quit(0)
