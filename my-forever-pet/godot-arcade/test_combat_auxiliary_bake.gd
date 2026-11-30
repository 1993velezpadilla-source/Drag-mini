extends SceneTree
# Exercise the actual surviving renderers with every attack routed to 3D.
const Dungeon=preload("res://dungeon_view.gd")
const Baker=preload("res://bake_combat_frames.gd")

func _initialize()->void:call_deferred("audit")

func audit()->void:
	var scene:=Node3D.new();root.add_child(scene)
	var view:=Dungeon.new()
	view.fx_secondary_pack_checked=true
	view.fx_secondary_capture=true
	view.combat_fx_setup(scene)
	view.fx_audio.clear()
	view.elapsed=3.25;view.run.charge_phase="gather";view.run.charged_move_id="eos_053"
	var before:Array=[view.elapsed,view.run.charge_phase,view.run.charged_move_id,view.run.turns,view.run.hp,view.run.player,view.run.attack_serial]
	var catalog:Dictionary=Dungeon.Rules.MOVE_LIBRARY.duplicate()
	catalog.merge(Dungeon.Rules.DEV_NATIVE_MOVES)
	var report:Dictionary=Baker.capture_auxiliary(view,scene,catalog)
	var failures:Array[String]=[]
	if report.status_palettes!=13 or report.charged_moves!=9 or report.charge_phases!=4:failures.append("surviving effect fixtures lost coverage")
	if view.fx_secondary_images.is_empty():failures.append("mesh-only combat produced an empty auxiliary pack")
	# Poison contact, rising droplets and burn smoke exercise independent branches.
	for spec in [["venom_splash","#c59bf7","#6838a9"],["drop","#c59bf7","#6838a9"],["bubble","#c59bf7","#6838a9"],["smoke","#ffd489","#bd492d"],["crystal","#e8faff","#65b8ec"],["earth_hole","#c7a777","#795638"],["slash","#ecfaff","#82b6cf"]]:
		var key:String=view.combat_secondary_key(spec[0],Color(spec[1]),Color(spec[2]))
		if not view.fx_secondary_images.has(key):failures.append("missing surviving texture: "+spec[0])
	if before!=[view.elapsed,view.run.charge_phase,view.run.charged_move_id,view.run.turns,view.run.hp,view.run.player,view.run.attack_serial]:failures.append("offline sampling mutated its fixture state")
	if not view.combat_bursts.is_empty() or view.fx_atlas_uploads!=0 or view.fx_frame_builds!=0:failures.append("auxiliary sampling restored sprite attacks")
	for id in catalog:
		if not Dungeon.CombatVFX3D.is_remastered(str(id)):failures.append("attack lost its 3D route: "+str(id))
	# Save and read the sampled raw payload through the production pack reader.
	var path:String="user://kindria-auxiliary-bake-test.bin"
	var writer:=FileAccess.open(path,FileAccess.WRITE)
	var reader:=Dungeon.new();reader.fx_secondary_pack_checked=true
	if writer==null:failures.append("could not open fixture payload")
	else:
		for key in view.fx_secondary_images:
			var image:Image=view.fx_secondary_images[key]
			reader.fx_secondary_entries[key]=[writer.get_position(),image.get_width(),image.get_height()]
			writer.store_buffer(image.get_data())
		writer.close()
		reader.fx_secondary_pack=FileAccess.open(path,FileAccess.READ)
		for key in view.fx_secondary_images:
			var image:Image=reader.secondary_pack_image(key)
			if image==null or image.get_data()!=view.fx_secondary_images[key].get_data():failures.append("raw pack round trip differed: "+key)
		reader.fx_secondary_pack=null
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("KINDRIA_AUXILIARY_BAKE palettes=",report.status_palettes," charged_moves=",report.charged_moves," phases=",report.charge_phases," textures=",view.fx_secondary_images.size()," sprite_attacks=0 failures=",failures.size())
	for failure in failures:push_error(failure)
	reader.free();scene.free();view.free()
	quit(0 if failures.is_empty() else 1)
