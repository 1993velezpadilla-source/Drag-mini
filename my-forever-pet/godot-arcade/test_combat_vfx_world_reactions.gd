extends SceneTree
const Scheduler = preload("res://combat_vfx_world_reactions.gd")
const Renderer = preload("res://combat_vfx_3d.gd")
const FAMILIES: Array[String] = [
	"fire", "water", "electric", "grass", "rock", "psychic", "ice", "ground",
	"poison", "flying", "normal", "fighting", "bug", "ghost", "dragon", "dark",
	"steel", "fairy"
]

func _initialize() -> void:
	call_deferred("run_audit")

func _results(row: Dictionary, count: int = 29) -> Dictionary:
	var output: Dictionary = {}
	for i in range(count):
		output[Vector2i(i, 2)] = row.duplicate(true)
	return output

func _signature(mesh: ArrayMesh) -> String:
	if mesh.get_surface_count() == 0:
		return ""
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var parts: PackedStringArray = PackedStringArray()
	for i in range(vertices.size()):
		var point: Vector3 = vertices[i]
		var tint: Color = colors[i]
		parts.append("%d,%d,%d:%d,%d,%d,%d" % [
			roundi(point.x * 1000.0), roundi(point.y * 1000.0), roundi(point.z * 1000.0),
			roundi(tint.r * 255.0), roundi(tint.g * 255.0), roundi(tint.b * 255.0), roundi(tint.a * 255.0)
		])
	return "|".join(parts)

func run_audit() -> void:
	var failures: Array[String] = []
	var ledger := Scheduler.new()
	var miss_results: Dictionary = _results({"damage": 0, "effects": 0, "heal": 0, "misses": 1}, 1)
	var miss_before: Dictionary = miss_results.duplicate(true)
	if ledger.queue_wave("miss_fixture", "water", 0, miss_results):
		failures.append("miss-only wave scheduled a world reaction")
	if ledger.queue_wave("blocked_fixture", "fire", 1, _results({"damage": 0, "effects": 0, "heal": 0, "blocked": 1}, 1)):
		failures.append("blocked-only wave scheduled a world reaction")
	if not ledger.is_empty() or miss_results != miss_before:
		failures.append("non-impact outcomes changed scheduler or ledger state")
	for index in range(FAMILIES.size()):
		var results: Dictionary = _results({"damage": 1, "effects": 0, "heal": 0})
		if not ledger.queue_wave("family_fixture_%02d" % index, FAMILIES[index], index % 3, results):
			failures.append("confirmed family reaction rejected: " + FAMILIES[index])
	if ledger.active_events().size() != FAMILIES.size():
		failures.append("18 family waves were not retained")
	var aligned_event: Dictionary = ledger.active_events()[0]
	var aligned_center: Vector3 = aligned_event.centers[0]
	if not is_equal_approx(aligned_center.x, 0.0) or not is_equal_approx(aligned_center.y, 0.025) or not is_equal_approx(aligned_center.z, 2.8):
		failures.append("reaction tile did not align to the dungeon's 1.4-unit grid")
	for event in ledger.active_events():
		if event.centers.size() != Scheduler.MAX_TILES_PER_WAVE:
			failures.append("per-wave tile cap was not enforced")
	var renderer = Renderer.new()
	get_root().add_child(renderer)
	await process_frame
	var signatures: Dictionary = {}
	for event in ledger.active_events():
		var stats: Dictionary = renderer.render_casts([], [event])
		var vertices: int = int(stats.get("world_reaction_vertices", 0))
		if vertices <= 0 or vertices > Renderer.MAX_WORLD_REACTION_VERTICES:
			failures.append("world mesh exceeded or missed its geometry budget")
		if int(stats.get("vertex_count", 0)) > Renderer.MAX_VERTICES_PER_FRAME:
			failures.append("combined frame geometry exceeded its cap")
		signatures[_signature(renderer.world_reaction_mesh)] = true
	if signatures.size() != FAMILIES.size():
		failures.append("elemental families rendered indistinguishable response geometry")
	var water_a: Dictionary = {"move_id": "water_identity_a", "family": "water", "biome": 0, "centers": [Vector3.ZERO], "age": 0.12, "duration": Scheduler.LIFETIME, "seed": 101}
	var water_b: Dictionary = {"move_id": "water_identity_b", "family": "water", "biome": 0, "centers": [Vector3.ZERO], "age": 0.12, "duration": Scheduler.LIFETIME, "seed": 211}
	var biome_water: Dictionary = {"move_id": "water_identity_a", "family": "water", "biome": 1, "centers": [Vector3.ZERO], "age": 0.12, "duration": Scheduler.LIFETIME, "seed": 101}
	renderer.render_casts([], [water_a])
	var signature_a: String = _signature(renderer.world_reaction_mesh)
	renderer.render_casts([], [water_b])
	var signature_b: String = _signature(renderer.world_reaction_mesh)
	renderer.render_casts([], [biome_water])
	var signature_biome: String = _signature(renderer.world_reaction_mesh)
	if signature_a == signature_b:
		failures.append("move-specific response variation was not applied")
	if signature_a == signature_biome:
		failures.append("biome response variation was not applied")
	var status_ledger: Dictionary = _results({"damage": 0, "effects": 1, "heal": 0}, 2)
	var status_before: Dictionary = status_ledger.duplicate(true)
	var heal_ledger: Dictionary = _results({"damage": 0, "effects": 0, "heal": 1}, 2)
	if not ledger.queue_wave("status_fixture", "psychic", 2, status_ledger):
		failures.append("confirmed status-only outcome was ignored")
	if not ledger.queue_wave("heal_fixture", "fairy", 0, heal_ledger):
		failures.append("confirmed healing outcome was ignored")
	if status_ledger != status_before:
		failures.append("scheduler mutated a status result ledger")
	var timing := Scheduler.new()
	timing.queue_wave("multi_hit_first", "electric", 0, _results({"damage": 2}, 1))
	timing.advance(0.17)
	timing.queue_wave("multi_hit_second", "electric", 0, _results({"damage": 2}, 1))
	if timing.active_events().size() != 2 or not is_equal_approx(float(timing.active_events()[0].age), 0.17):
		failures.append("multi-hit reaction timing did not follow dispatched waves")
	timing.advance(0.32)
	if timing.active_events().size() != 1 or timing.active_events()[0].move_id != "multi_hit_second":
		failures.append("staggered multi-hit reactions did not expire independently")
	var capped := Scheduler.new()
	for index in range(34):
		capped.queue_wave("cap_fixture_%02d" % index, "normal", index % 3, _results({"damage": 1}, 1))
	if capped.active_events().size() != Scheduler.MAX_ACTIVE_WAVES or capped.dropped_waves != 2:
		failures.append("active wave cap or overflow accounting failed")
	capped.advance(Scheduler.LIFETIME)
	if not capped.is_empty():
		failures.append("expired world reactions were retained")
	var tile_capped := Scheduler.new()
	var wide_results := _results({"damage": 1}, Scheduler.MAX_TILES_PER_WAVE + 5)
	tile_capped.queue_wave("tile_cap_fixture", "rock", 1, wide_results)
	if tile_capped.active_events()[0].centers.size() != Scheduler.MAX_TILES_PER_WAVE:
		failures.append("tile cap failed on a wide impact")
	# A25: the real light nodes are preallocated and bounded. No launch-only,
	# miss-only, other-biome, duplicate, or expired events may leak light.
	var fire_ledger := Scheduler.new()
	var pool_ids: Array[int] = []
	for light in renderer.woods_fire_lights:pool_ids.append(light.get_instance_id())
	if pool_ids.size()!=Renderer.WOODS_FIRE_LIGHT_CAP:failures.append("Whisperwood light pool size")
	var fire_ids: Array[String] = []
	for id in Renderer.MOVE_STYLE:
		if Renderer.family_for_move(id)=="fire":fire_ids.append(id)
	if fire_ids.size()!=23 or Renderer.WOODS_FIRE_LIGHT_PROFILES.size()!=fire_ids.size():failures.append("Fire light profile coverage")
	for id in fire_ids:
		fire_ledger.clear()
		fire_ledger.queue_wave(id,"fire",0,_results({"damage":1},1))
		var fire_stats: Dictionary = renderer.render_casts([],fire_ledger.active_events())
		if int(fire_stats.get("woods_fire_lights",0))!=1:failures.append("missing Fire light: "+id)
		if not renderer.woods_fire_lights[0].visible or renderer.woods_fire_lights[0].light_energy<=0.0:failures.append("inactive Fire light: "+id)
		var light_at: Vector3 = renderer.woods_fire_lights[0].position
		if absf(light_at.x)>0.001 or absf(light_at.z-2.8)>0.001:failures.append("misaligned Fire light: "+id)
		fire_ledger.advance(0.40)
		renderer.render_casts([],fire_ledger.active_events())
		if renderer.woods_fire_lights[0].light_energy>=0.45:failures.append("Fire light failed to decay: "+id)
		fire_ledger.advance(1.0)
		renderer.render_casts([],fire_ledger.active_events())
		if renderer.woods_fire_lights[0].visible or renderer.woods_fire_lights[0].light_energy!=0.0:failures.append("expired Fire light: "+id)
	fire_ledger.clear()
	fire_ledger.queue_wave("eos_053","fire",0,miss_results)
	if int(renderer.render_casts([],fire_ledger.active_events()).woods_fire_lights)!=0:failures.append("miss light")
	fire_ledger.queue_wave("eos_053","fire",1,_results({"damage":1},1))
	if int(renderer.render_casts([],fire_ledger.active_events()).woods_fire_lights)!=0:failures.append("other biome light")
	fire_ledger.clear()
	fire_ledger.queue_wave("eos_262","fire",0,_results({"damage":1},12))
	fire_ledger.queue_wave("eos_272","fire",0,_results({"damage":1},12))
	if int(renderer.render_casts([],fire_ledger.active_events()).woods_fire_lights)!=Renderer.WOODS_FIRE_LIGHT_CAP:failures.append("Fire light cap")
	var unique_sites: Dictionary = {}
	for light in renderer.woods_fire_lights:
		unique_sites[light.position]=true
		if light.omni_range<3.0:failures.append("stronger Fire light did not win")
	if unique_sites.size()!=Renderer.WOODS_FIRE_LIGHT_CAP:failures.append("duplicate Fire light sites")
	var after_ids: Array[int] = []
	for light in renderer.woods_fire_lights:after_ids.append(light.get_instance_id())
	if after_ids!=pool_ids:failures.append("Fire light nodes allocated during casts")
	renderer.render_casts([], [])
	for light in renderer.woods_fire_lights:
		if light.visible or light.light_energy!=0.0:failures.append("stale Fire light")
	# A26: pre-impact light follows the real cast path, without a hit ledger.
	var flight: Dictionary = {"id":"eos_262","age":0.10,"duration":0.8,"profile":{"impact":0.5},"points":[Vector3(0,0.6,0),Vector3(4.2,0.6,0)],"confirmed_targets":[]}
	var flight_stats: Dictionary = renderer.render_casts([flight],[],0)
	if int(flight_stats.woods_fire_lights)!=1 or int(flight_stats.world_reaction_vertices)!=0:failures.append("travel illumination created a false impact or missing light")
	var first_at: Vector3 = renderer.woods_fire_lights[0].position
	flight.age=0.25
	renderer.render_casts([flight],[],0)
	if renderer.woods_fire_lights[0].position.x<=first_at.x+0.2:failures.append("fire travel light did not advance")
	if int(renderer.render_casts([flight],[],1).woods_fire_lights)!=0:failures.append("fire travel light leaked to another biome")
	flight.age=0.50
	if int(renderer.render_casts([flight],[],0).woods_fire_lights)!=0:failures.append("miss gained post-impact light")
	flight.age=0.20;flight.id="eos_053"
	if int(renderer.render_casts([flight],[],0).woods_fire_lights)!=2:failures.append("long flame stream lost its secondary light")
	var crowded: Array = []
	for i in range(10):
		var copy: Dictionary = flight.duplicate(true)
		copy.points=[Vector3(float(i)*3.0,0.6,0),Vector3(float(i)*3.0+4.2,0.6,0)]
		crowded.append(copy)
	if int(renderer.render_casts(crowded,[],0).woods_fire_lights)>Renderer.WOODS_FIRE_LIGHT_CAP:failures.append("travel light cap exceeded")
	renderer.render_casts([],[],0)
	for light in renderer.woods_fire_lights:
		if light.visible:failures.append("stale travel light")
	print("KINDRIA_WOODS_FIRE_TRAVEL checks=7 failures=",failures.size())
	print("KINDRIA_WOODS_FIRE_LIGHTS profiles=",fire_ids.size()," cap=",pool_ids.size()," failures=",failures.size())
	if renderer.world_reaction_node.visible or renderer.world_reaction_mesh.get_surface_count() != 0:
		failures.append("stale world reaction geometry remained visible")
	renderer.queue_free()
	if failures.is_empty():
		print("KINDRIA_VFX_WORLD_REACTIONS_PASS families=18 biomes=3 cap=32 tile_cap=24 vertex_budget=2400 failures=0")
		quit(0)
	else:
		print("KINDRIA_VFX_WORLD_REACTIONS_FAIL failures=", failures)
		quit(1)
