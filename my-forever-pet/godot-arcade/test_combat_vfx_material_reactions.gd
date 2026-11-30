extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")
const World=preload("res://combat_vfx_world_reactions.gd")
func _initialize()->void:call_deferred("audit")
func audit()->void:
	var view=Dungeon.new()
	view.combat_vfx_world=World.new()
	var failures:Array[String]=[]
	# The staged capture and asset-loading frames can have no exterior materials.
	view.update_exterior_world(0.016)
	var materials:Array[ShaderMaterial]=[]
	for material_name in ["forest leaf shadow","sea grass","woodland turquoise stream","cascade pale highlights","woodland falling sheet","woodland falling foam"]:
		var original=StandardMaterial3D.new()
		original.resource_name=material_name
		materials.append(view.exterior_motion_material(original))
	var before:Array=[view.run.turns,view.run.hp,view.run.attack_serial,view.run.player]
	var missed:Dictionary={Vector2i.ZERO:{"misses":1},Vector2i.RIGHT:{"blocked":1}}
	view.combat_vfx_world.queue_wave("eos_219","water",0,missed)
	if not view.confirmed_material_sites().is_empty():failures.append("miss/blocked reached materials")
	var results:Dictionary={}
	for i in range(12):results[Vector2i(i,0)]={"damage":7}
	var ledger:Dictionary=results.duplicate(true)
	view.combat_vfx_world.queue_wave("eos_219","water",0,results)
	view.combat_vfx_world.queue_wave("eos_053","fire",0,results)
	view.update_exterior_world(0.0)
	var sites:Array=view.confirmed_material_sites()
	if sites.size()!=4:failures.append("site cap or overlapping-wave coalescing failed")
	var occupied:Dictionary={}
	for site in sites:
		var at:Vector3=site.at
		var cell:Vector2i=Vector2i(roundi(at.x/1.4),roundi(at.z/1.4))
		if not results.has(cell) or occupied.has(cell):failures.append("unconfirmed or duplicate cell")
		occupied[cell]=true
		if site.response.x>0.7:failures.append("response escaped confirmed cell")
	for material in materials:
		var pulses=material.get_shader_parameter("world_pulses")
		if pulses.size()!=4 or pulses[0]!=sites[0].pulse:failures.append("material missing confirmed bindings")
		if material.get_shader_parameter("world_responses")[0]!=sites[0].response:failures.append("material response mismatch")
	# In visible CI, force all six shader variants through the real GL compiler.
	if "--visible" in OS.get_cmdline_user_args():
		var stage=Node3D.new();root.add_child(stage)
		var camera=Camera3D.new();stage.add_child(camera)
		camera.position=Vector3(2.5,5,7);camera.look_at(Vector3(2.5,0,0));camera.current=true
		var sun=DirectionalLight3D.new();stage.add_child(sun);sun.rotation_degrees=Vector3(-50,-20,0)
		for i in range(materials.size()):
			var instance=MeshInstance3D.new();instance.mesh=SphereMesh.new()
			instance.position=Vector3(float(i),0,0);instance.material_override=materials[i];stage.add_child(instance)
		for frame in range(6):await process_frame
		await RenderingServer.frame_post_draw
		stage.queue_free()
	view.combat_vfx_world.advance(0.12)
	view.update_exterior_world(0.0)
	if not is_equal_approx(float(view.confirmed_material_sites()[0].pulse.z),0.25):failures.append("material clock drift")
	view.region=2
	if not view.confirmed_material_sites().is_empty():failures.append("old biome events leaked")
	view.region=0
	view.combat_vfx_world.advance(1.0)
	view.update_exterior_world(0.0)
	for material in materials:
		for pulse in material.get_shader_parameter("world_pulses"):
			if pulse!=Vector4.ZERO:failures.append("expired material retained a pulse")
	if ledger!=results or before!=[view.run.turns,view.run.hp,view.run.attack_serial,view.run.player]:failures.append("visual binding mutated gameplay")
	# Same tile, same age: a strong fire move must move foliage more than a
	# small projectile; a solar status ceremony must not imitate a blast.
	var amplitudes: Dictionary = {}
	for id in ["eos_262","eos_272","eos_223","eos_047"]:
		view.combat_vfx_world.clear()
		view.combat_vfx_world.queue_wave(id,"fire",0,{Vector2i.ZERO:{"effects":1} if id in ["eos_223","eos_047"] else {"damage":1}})
		var fire_sites: Array = view.confirmed_material_sites()
		if fire_sites.size()!=1:failures.append("missing Fire material site: "+id);continue
		var fire_response: Vector4 = fire_sites[0].response
		amplitudes[id]=absf(fire_response.y)
		if fire_response.x>0.68 and not is_equal_approx(fire_response.x,0.68):failures.append("Fire response escaped cell")
	if amplitudes.size()==4:
		if amplitudes.eos_272<=amplitudes.eos_262:failures.append("fire material intensity not differentiated")
		if amplitudes.eos_223>=amplitudes.eos_262 or amplitudes.eos_047>=amplitudes.eos_262:failures.append("status ceremony displaced foliage like a damaging attack")
	# Thermal channel is explicit, finite, localized and never a status or water effect.
	var thermal: Dictionary = {}
	for id in ["eos_262","eos_272","eos_223","eos_047","eos_219"]:
		view.combat_vfx_world.clear()
		var family: String = "water" if id=="eos_219" else "fire"
		view.combat_vfx_world.queue_wave(id,family,0,{Vector2i.ZERO:{"effects":1} if id in ["eos_223","eos_047"] else {"damage":1}})
		view.update_exterior_world(0.0)
		var heat_sites: Array = view.confirmed_material_sites()
		if heat_sites.size()!=1:failures.append("missing heat fixture: "+id);continue
		var heat_value: float = float(heat_sites[0].heat)
		thermal[id]=heat_value
		for i in range(2,6):
			var heat: Vector4 = materials[i].get_shader_parameter("woods_heat")
			if not is_equal_approx(heat.x,heat_value) or Vector3(heat.y,heat.z,heat.w)!=Vector3.ZERO:failures.append("incorrect Woods heat binding: "+id)
	if thermal.size()==5:
		if thermal.eos_262<=0.0 or thermal.eos_272<=thermal.eos_262:failures.append("heat intensity not differentiated")
		if thermal.eos_223!=0.0 or thermal.eos_047!=0.0 or thermal.eos_219!=0.0:failures.append("non-damaging or water heat")
	view.combat_vfx_world.clear()
	view.combat_vfx_world.queue_wave("eos_272","fire",0,{Vector2i.ZERO:{"damage":1}})
	view.combat_vfx_world.advance(0.24)
	view.update_exterior_world(0.0)
	var decayed: Vector4 = materials[2].get_shader_parameter("woods_heat")
	if decayed.x<=0.0 or decayed.x>=float(thermal.get("eos_272",0.0)):failures.append("heat did not decay")
	view.region=1
	view.update_exterior_world(0.0)
	if materials[2].get_shader_parameter("woods_heat")!=Vector4.ZERO:failures.append("heat crossed biome")
	view.region=0
	var emitter:=AudioStreamPlayer3D.new()
	view.add_child(emitter)
	emitter.position=Vector3(2.0,0.5,2.0)
	view.cascade_sounds.append(emitter)
	if view.woods_fire_surface_cue("env_ember",Vector3(2.4,0.08,2.0))!="env_steam":failures.append("near-water cue")
	if view.woods_fire_surface_cue("env_ember",Vector3(4.0,0.08,2.0))!="env_ember":failures.append("distant cue")
	if view.woods_fire_surface_cue("env_splash",Vector3(2.0,0.08,2.0))!="env_splash":failures.append("unrelated cue changed")
	view.region=1
	if view.woods_fire_surface_cue("env_ember",Vector3(2.0,0.08,2.0))!="env_ember":failures.append("steam cue crossed biome")
	view.region=0
	var hiss: AudioStreamWAV = view.combat_environment_sound("env_steam",0)
	if hiss==null or hiss.data.is_empty() or hiss.data==view.combat_environment_sound("env_ember",0).data:failures.append("missing distinct steam Foley")
	view.cascade_sounds.clear()
	view.combat_vfx_world.clear()
	view.update_exterior_world(0.0)
	for i in range(2,6):
		if materials[i].get_shader_parameter("woods_heat")!=Vector4.ZERO:failures.append("stale heat binding")
	print("KINDRIA_WOODS_THERMAL profiles=",thermal.size()," failures=",failures.size())
	print("KINDRIA_WOODS_FIRE_MATERIALS profiles=",amplitudes.size()," failures=",failures.size())
	view.free()
	print("KINDRIA_VFX_MATERIAL_REACTIONS materials=6 sites=4 failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
