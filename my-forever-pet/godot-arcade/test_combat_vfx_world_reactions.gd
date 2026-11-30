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
	renderer.render_casts([], [])
	if renderer.world_reaction_node.visible or renderer.world_reaction_mesh.get_surface_count() != 0:
		failures.append("stale world reaction geometry remained visible")
	renderer.queue_free()
	if failures.is_empty():
		print("KINDRIA_VFX_WORLD_REACTIONS_PASS families=18 biomes=3 cap=32 tile_cap=24 vertex_budget=2400 failures=0")
		quit(0)
	else:
		print("KINDRIA_VFX_WORLD_REACTIONS_FAIL failures=", failures)
		quit(1)
