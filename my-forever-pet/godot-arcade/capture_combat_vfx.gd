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
var realtime: bool=false
var require_biome_assets: bool=false
var daylight_cycle:bool=false
const CAPTURE_DIRECTIONS: Dictionary={"N":Vector2i(0,-1),"NE":Vector2i(1,-1),"E":Vector2i(1,0),"SE":Vector2i(1,1),"S":Vector2i(0,1),"SW":Vector2i(-1,1),"W":Vector2i(-1,0),"NW":Vector2i(-1,-1)}
var capture_direction_name: String="E"
var capture_direction: Vector2i=Vector2i.RIGHT
var capture_biome: int=0
var move_ids: Array[String]=IDS.duplicate()

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		if arg=="--detail": detail=true
		if arg=="--stills": stills=true
		if arg=="--gallery":gallery=true
		if arg=="--realtime":realtime=true
		if arg=="--daylight-cycle":daylight_cycle=true
		if arg=="--fire-family":
			move_ids.clear()
			for id in VFX.MOVE_STYLE:
				if VFX.family_for_move(id)=="fire":move_ids.append(id)
		if arg=="--require-biome-assets":require_biome_assets=true
		if arg=="--catalog":move_ids.assign(VFX.MOVE_STYLE.keys())
		if arg.begins_with("--direction="):capture_direction_name=arg.trim_prefix("--direction=").to_upper()
		if arg.begins_with("--biome="):capture_biome=int(arg.trim_prefix("--biome="))
		if arg.begins_with("--moves="):
			move_ids.clear()
			for id in arg.trim_prefix("--moves=").split(",",false):move_ids.append(id)
	if not CAPTURE_DIRECTIONS.has(capture_direction_name) or capture_biome<0 or capture_biome>2:
		push_error("Invalid capture direction or biome");quit(2);return
	capture_direction=CAPTURE_DIRECTIONS[capture_direction_name]
	for id in move_ids:
		if not VFX.is_remastered(id):push_error("Unmigrated capture ID: "+id);quit(2);return
	call_deferred("capture")

func frames() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func review_tile_clear(view, tile:Vector2i)->bool:
	return view.run.cells.has(tile) and not view.run.loot.has(tile) and not view.run.traps.has(tile) and not view.run.player_traps.has(tile) and tile!=view.run.stairs

func source_on_open_tiles(view, preferred: Vector2i) -> Vector2i:
	var reach: int=3 if capture_direction==Vector2i.RIGHT and "eos_053" in move_ids else 1
	var best: Vector2i=Vector2i(-999,-999)
	var best_score: float=-INF
	for candidate in view.run.room_spawn_tiles():
		var clear: bool=true
		for step in range(0,reach+1):
			var tile:Vector2i=candidate+capture_direction*step
			if not view.run.cells.has(tile) or (not daylight_cycle and (not review_tile_clear(view,tile) or Vector2(tile-view.run.stairs).length_squared()<4.0)):
				clear=false;break
		if not clear:continue
		if capture_direction.x!=0 and capture_direction.y!=0:
			if not view.run.cells.has(candidate+Vector2i(capture_direction.x,0)) or not view.run.cells.has(candidate+Vector2i(0,capture_direction.y)):continue
		var open_count: int=0
		for y in range(-2,3):
			for x in range(-2,3):
				if view.run.cells.has(candidate+Vector2i(x,y)):open_count+=1
		var score: float=float(open_count)*100.0-Vector2(candidate).distance_to(Vector2(preferred))
		if score>best_score:best=candidate;best_score=score
	return best

# Capture the actual authored dungeon at seven local times, on the same
# layout, same camera and same ambient animation instant. Debug review only.
func capture_daylight(view, source:Vector2i, has_biome_meshes:bool)->void:
	if not OS.is_debug_build() or not has_biome_meshes or capture_biome!=0:
		push_error("Daylight review requires debug Godot and authored Whisperwood");quit(2);return
	var phases:Array[String]=["predawn","sunrise","morning","midday","afternoon","sunset","night"]
	var hours:Array[float]=[4.0,6.0,8.0,12.0,16.0,18.5,21.0]
	# Require both real effect families and validate every accepted bound.
	if not is_instance_valid(view.woods_atmosphere_batch):
		push_error("Missing authored Woods atmosphere batch");quit(2);return
	var mm:MultiMesh=view.woods_atmosphere_batch.multimesh
	var shafts:int=0
	var mist:int=0
	for i in range(mm.instance_count):
		if mm.get_instance_custom_data(i).r<.5:shafts+=1
		else:mist+=1
	if shafts<=0 or mist<=0 or mm.instance_count!=view.woods_atmosphere_slot_count(shafts,mist) or view.woods_atmosphere_bounds.size()!=mm.instance_count:
		push_error("Atmosphere batch coverage or budget mismatch");quit(2);return
	for bounds in view.woods_atmosphere_bounds:
		if not view.scenery_clear_of_floor(bounds) or view.obscures_vista_or_room(bounds):
			push_error("Atmosphere obstructs playable floor or scenic focus");quit(2);return
	if OS.get_environment("KINDRIA_A35_TREE_REVIEW")=="1":
		if view.woods_imported_tree_count<=0 or view.woods_imported_tree_count>view.WOODS_IMPORTED_TREE_CAP or view.woods_imported_tree_counts.size()<2:
			push_error("A35 imported tree placement coverage failed");quit(2);return
	if OS.get_environment("KINDRIA_A35_PROP_REVIEW")=="1":
		var props:Dictionary=view.woods_imported_prop_counts
		if props.size()!=2 or int(props.get("root_cluster_01",0))+int(props.get("tree_stump_02",0))>view.WOODS_IMPORTED_PROP_CAP:
			push_error("A35 imported prop placement coverage failed");quit(2);return
	if OS.get_environment("KINDRIA_A35_UNDERSTORY_REVIEW")=="1":
		var plants:Dictionary=view.woods_imported_understory_counts
		var total:int=0
		var families:Dictionary={}
		for id in plants:
			total+=int(plants[id])
			var family:String="rock" if str(id).begins_with("mossrock") else str(id).trim_prefix("under_").rstrip("0123456789")
			families[family]=true
		if total>view.WOODS_IMPORTED_UNDERSTORY_CAP or families.size()<4 or not families.has("rock"):
			push_error("A35 understory placement coverage failed");quit(2);return
	var camera_start:Transform3D=view.camera.global_transform
	var old_hour:String=OS.get_environment("KINDRIA_TEST_LOCAL_HOUR")
	var records:Array[Dictionary]=[]
	for i in range(hours.size()):
		OS.set_environment("KINDRIA_TEST_LOCAL_HOUR",str(hours[i]))
		view.refresh_daylight(true)
		view.update_exterior_world(0.0)
		view.update_living_ambient(0.0)
		await frames()
		await frames()
		if not is_equal_approx(view.daylight_last_sample,hours[i]) or view.camera.global_transform!=camera_start or view.run.player!=source:
			push_error("Daylight fixture drift or clock mismatch");quit(2);return
		var shot:Image=root.get_texture().get_image()
		var name:String="%02d-%s.png"%[i,phases[i]]
		if shot.save_png(output.path_join(name))!=OK:
			push_error("Daylight screenshot write failed");quit(2);return
		var air:Vector4=view.woods_atmosphere
		records.append({"phase":phases[i],"hour":hours[i],"file":name,"sun_energy":view.daylight_sun.light_energy,"ambient_energy":view.daylight_environment.ambient_light_energy,"night_life":air.x,"day_life":air.y,"dawn_mist":air.z,"canopy_daylight":air.w})
	if old_hour.is_empty():OS.unset_environment("KINDRIA_TEST_LOCAL_HOUR")
	else:OS.set_environment("KINDRIA_TEST_LOCAL_HOUR",old_hour)
	var manifest:=FileAccess.open(output.path_join("daylight.json"),FileAccess.WRITE)
	if manifest==null:
		push_error("Daylight manifest write failed");quit(2);return
	manifest.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"engine":Engine.get_version_info().string,"renderer":"gl_compatibility","seed":943,"source_cell":[source.x,source.y],"camera_position":[camera_start.origin.x,camera_start.origin.y,camera_start.origin.z],"authored_biome_meshes":has_biome_meshes,"physical_android":false,"art_approved":false,"atmosphere_shafts":shafts,"atmosphere_mist":mist,"forest_population":{"distant_groves":view.woods_distant_grove_count,"distant_grove_cap":view.WOODS_DISTANT_GROVE_CAP,"canopy_shadow_casters":view.woods_canopy_shadow_count,"canopy_shadow_cap":view.WOODS_CANOPY_SHADOW_CAP,"actual_tree_species":view.woods_actual_species,"tall":view.habitat_tall.size(),"understory":view.habitat_low.size(),"ambient_groups":view.exterior_groups.size(),"young_groves":view.woods_young_grove_count,"carpet":view.woods_carpet_count,"groundcover":view.woods_groundcover_count,"hero_waterfalls":view.woods_hero_vista_count,"secondary_waterfalls":view.woods_secondary_vista_count},"imported_tree_count":view.woods_imported_tree_count,"imported_tree_variants":view.woods_imported_tree_counts,"imported_prop_variants":view.woods_imported_prop_counts,"imported_understory_variants":view.woods_imported_understory_counts,"phases":records},"\t"))
	manifest.close()
	print("KINDRIA_DAYLIGHT_CAPTURE_PASS phases=",records.size()," fixed_camera=true physical_android=false")
	view.queue_free()
	await process_frame
	quit(0)

func capture() -> void:
	DisplayServer.window_set_size(Vector2i(540,960))
	root.size=Vector2i(540,960)
	DirAccess.make_dir_recursive_absolute(output)
	var view= ReviewDungeon.new()
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(capture_biome,1,0,false,true,943,0)
	view.set_process(false)
	var biome_mesh_path:String="res://assets/dungeon_"+["forest","reef","star"][capture_biome]+"_understory.glb"
	var has_biome_meshes:bool=ResourceLoader.exists(biome_mesh_path) and view.exterior_static_batches>0
	if require_biome_assets and not has_biome_meshes:
		push_error("Authored biome meshes were required but not instantiated: "+biome_mesh_path);quit(2);return
	if require_biome_assets and capture_biome<2 and view.exterior_motion_materials.is_empty():
		push_error("Authored foliage/water materials were required but not bound");quit(2);return
	if not view.run.enable_dev_sandbox():push_error("VFX review requires developer sandbox");quit(2);return
	# Strip unrelated floor props exclusively from the staged combat review.
	# Leave real gameplay and seven-phase environment reviews untouched.
	var removed_loot:int=0
	var removed_traps:int=0
	if not daylight_cycle:
		removed_loot=view.run.loot.size()
		removed_traps=view.run.traps.size()+view.run.player_traps.size()
		view.run.loot.clear()
		view.run.traps.clear()
		view.run.player_traps.clear()
		view.run.revealed_player_traps.clear()
		view.run.allies.clear()
	# Arrange a reproducible test encounter on existing playable terrain.
	var room: Rect2i=view.run.rooms[0]
	for candidate in view.run.rooms:
		if candidate.get_area()>room.get_area():room=candidate
	var source: Vector2i=room.position+Vector2i(1,room.size.y/2)
	if capture_direction!=Vector2i.RIGHT:source=room.position+Vector2i(room.size.x/2,room.size.y/2)
	source=source_on_open_tiles(view,source)
	if source==Vector2i(-999,-999):push_error("No existing floor tiles support the capture fixture");quit(2);return
	view.run.player=source
	view.run.enemies.clear()
	view.run.reveal()
	view.sync()
	view.facing=capture_direction
	for i in range(3):
		view._process(0.016)
		await frames()
	if daylight_cycle:
		await capture_daylight(view,source,has_biome_meshes)
		return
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
	var metadata: Dictionary={"engine":Engine.get_version_info().string,"renderer":"gl_compatibility","visual_revision":VFX.VISUAL_REVISION,"gallery_crops":gallery,"staged_confirmed_hits":true,"physical_android":false,"detail_camera":detail,"authored_biome_meshes":has_biome_meshes,"playback":"1x" if realtime else "0.25x","moves":[]}
	metadata["exterior_static_batches"]=view.exterior_static_batches
	metadata["material_kinds"]=view.exterior_motion_materials.keys()
	metadata["source_commit"]=OS.get_environment("GITHUB_SHA")
	metadata["clean_combat_stage"]=true
	metadata["removed_loot_props"]=removed_loot
	metadata["removed_trap_props"]=removed_traps
	metadata["verified_clear_encounters"]=0
	metadata["import_gpu_compression"]=ProjectSettings.get_setting("rendering/textures/vram_compression/compress_with_gpu",true)
	metadata["confirmed_material_site_samples"]=0
	metadata["woods_fire_light_samples"]=0
	metadata["woods_fire_travel_samples"]=0
	metadata["woods_fire_contact_samples"]=0
	metadata["biome"]=capture_biome;metadata["direction"]=capture_direction_name;metadata["source_cell"]=[source.x,source.y]
	var index: int=0
	for id in move_ids:
		view.combat_bursts.clear()
		view.delayed_combat_fx.clear()
		view.retired_impacts.clear()
		view.run.enemies.clear()
		view.combat_vfx_3d.impact_visuals.clear()
		view.combat_vfx_world.clear()
		view.set_combat_facing(capture_direction)
		var profile: Dictionary=view.combat_profile(id)
		var record: Dictionary=Rules.dev_move_record(id)
		var self_cast: bool=str(profile.pattern)=="self"
		var target: Vector2i=source if self_cast else source+capture_direction*(3 if capture_direction==Vector2i.RIGHT and id=="eos_053" and room.size.x>=5 else 1)
		var enemy_cell:Vector2i=source+capture_direction if self_cast else target
		if not review_tile_clear(view,source) or not review_tile_clear(view,target) or not review_tile_clear(view,enemy_cell) or enemy_cell==source:
			push_error("Capture fixture intersects floor prop or invalid tile: "+id);quit(2);return
		view.run.enemies.append(view.run.make_enemy(enemy_cell,100,0,20001))
		view.sync()
		# Verify the actual scene graph as well as the logical cell occupancy.
		for actor_key in view.actor_nodes:
			if str(actor_key).begins_with("loot:") or str(actor_key).begins_with("trap:") or str(actor_key).begins_with("owntrap:"):
				push_error("Unrelated prop remained in combat review: "+str(actor_key));quit(2);return
		if not view.actor_nodes.has("enemy:20001"):
			push_error("Missing staged enemy actor: "+id);quit(2);return
		metadata["verified_clear_encounters"]+=1
		label.text=str(record.name)+"  /  "+VFX.art_design_for_move(id).replace("_"," ").to_upper()+"\n"+("DETAIL CAMERA" if detail else "GAME CAMERA")+" · STAGED "+("EFFECT" if str(record.category)=="status" else "HIT")+(" · 1× REVIEW" if realtime else " · 0.25× REVIEW")
		var results: Dictionary={} if id=="eos_254" else {target:{"damage":0 if str(record.category)=="status" else 8,"hits":0 if str(record.category)=="status" else 1,"effects":1 if str(record.category)=="status" else 0,"heal":0}}
		var event: Dictionary={"fx":id,"from":source,"to":target,"tiles":[target],"path":[target],"results":results}
		view.begin_player_cast_pose(event)
		view.combat_fx_spawn(event)
		var duration: float=view.combat_bursts[-1].duration
		var peak: float=profile.impact
		var first: int=index
		var speed: float=1.0 if realtime else 0.25
		var review_duration: float=duration+0.48 if realtime else duration
		var samples: int=2 if gallery else 4 if stills else ceili(review_duration*24.0/speed)
		var move_light_samples: int=0
		var move_travel_samples: int=0
		var move_contact_samples: int=0
		# Select the first captured frame at or after contact rather than a fixed delayed offset.
		var contact_frame:int=1 if gallery else 2 if stills else clampi(ceili(peak*duration*24.0/speed)-1,0,samples-1)
		var contact_normalized:float=-1.0
		var previous: float=0.0
		for i in range(samples):
			var normalized: float=[peak*0.65,peak+0.05][i] if gallery else [0.15,maxf(0.16,peak-0.03),peak+0.05,0.90][i] if stills else minf(review_duration/duration if realtime else 0.999,float(i+1)*speed/24.0/duration)
			view._process((normalized-previous)*duration)
			previous=normalized
			metadata["confirmed_material_site_samples"]+=view.confirmed_material_sites().size()
			for light in view.combat_vfx_3d.woods_fire_lights:
				if light.visible and light.light_energy>0.0:
					move_light_samples+=1
					metadata["woods_fire_light_samples"]+=1
					if normalized<peak:
						move_travel_samples+=1
						metadata["woods_fire_travel_samples"]+=1
					elif not view.confirmed_material_sites().is_empty():
						move_contact_samples+=1
						metadata["woods_fire_contact_samples"]+=1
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
			if i==contact_frame:
				contact_normalized=normalized
				if not gallery and shot.save_png(output.path_join(id+".png"))!=OK:
					push_error("Contact still write failed: "+id);quit(2);return
			index+=1
		if contact_normalized<0.0:
			push_error("Missing contact frame: "+id);quit(2);return
		metadata.moves.append({"contact_frame":contact_frame,"contact_normalized":contact_normalized,"id":id,"name":record.name,"design":VFX.art_design_for_move(id),"family":record.type,"category":record.category,"duration":duration,"impact_fraction":peak,"first_frame":first,"frames":samples,"target_cell":[target.x,target.y],"enemy_cell":[enemy_cell.x,enemy_cell.y],"prop_overlap":false,"woods_fire_light_samples":move_light_samples,"woods_fire_travel_samples":move_travel_samples,"woods_fire_contact_samples":move_contact_samples})
		for i in range(6):view._process(0.1)
		if metadata.moves.size()%24==0:print("KINDRIA_VFX_CAPTURE_PROGRESS moves=",metadata.moves.size()," total=",move_ids.size())
	if int(metadata.verified_clear_encounters)!=move_ids.size():
		push_error("Clean combat encounter coverage incomplete");quit(2);return
	print("KINDRIA_CLEAN_COMBAT_STAGE_PASS moves=",metadata.verified_clear_encounters," removed_loot=",removed_loot," removed_traps=",removed_traps)
	var file:=FileAccess.open(output.path_join("capture.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(metadata,"\t"));file.close()
	view.queue_free()
	await process_frame
	print("KINDRIA_VFX_DUNGEON_CAPTURE_PASS moves=",move_ids.size()," frames=",index," staged=true physical_android=false")
	quit(0)
