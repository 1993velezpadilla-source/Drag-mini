extends SceneTree
const VFX = preload("res://combat_vfx_3d.gd")
const Rules = preload("res://dungeon_rules.gd")
const IDS: Array[String] = ["eos_053", "eos_308", "eos_129", "eos_182", "eos_028", "eos_234"]
const NAMES: Dictionary = {
	"eos_053":"Flamethrower",
	"eos_308":"Water Gun",
	"eos_129":"Thunderbolt",
	"eos_182":"Vine Whip",
	"eos_028":"Rock Throw",
	"eos_234":"Confusion"
}
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)
]

func _initialize() -> void:
	call_deferred("run_audit")

func _fixture(id: String, direction: Vector2i, age: float, confirmed: bool) -> Dictionary:
	var end := Vector3(float(direction.x) * 1.4, 0.58, float(direction.y) * 1.4)
	var middle := Vector3(end.x * 0.52, 0.90, end.z * 0.52)
	var results: Dictionary = {}
	var targets: Array[Vector3] = []
	var row: Dictionary = {"damage": 4 if confirmed else 0, "effects": 0, "heal": 0}
	results[direction] = row
	if confirmed:
		targets.append(end)
	return {
		"id": id,
		"duration": 0.30,
		"age": age,
		"profile": {"impact": 0.55},
		"points": [Vector3(0.0, 0.58, 0.0), middle, end],
		"results": results,
		"confirmed_targets": targets
	}

func _signature(mesh: ImmediateMesh) -> String:
	if mesh.get_surface_count() == 0:
		return ""
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var encoded: PackedStringArray = PackedStringArray()
	for i in range(vertices.size()):
		var p: Vector3 = vertices[i]
		var c: Color = colors[i]
		encoded.append("%d,%d,%d:%d,%d,%d,%d" % [
			roundi(p.x * 10000.0), roundi(p.y * 10000.0), roundi(p.z * 10000.0),
			roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0), roundi(c.a * 255.0)
		])
	return "|".join(encoded)

func run_audit() -> void:
	var failures: Array[String] = []
	var renderer = VFX.new()
	get_root().add_child(renderer)
	await process_frame
	var zero_age_stats: Dictionary = renderer.render_casts([_fixture("eos_053", Vector2i(1,0), 0.0, false)])
	if int(zero_age_stats.get("cast_count",0)) != 0 or int(zero_age_stats.get("surface_count",0)) != 0 or int(zero_age_stats.get("vertex_count",0)) != 0:
		failures.append("zero-age cast opened an empty mesh surface")
	for family in renderer.render_nodes:
		if renderer.render_nodes[family].visible or renderer.render_meshes[family].get_surface_count() != 0:
			failures.append("zero-age cast left an empty surface visible: " + str(family))
	var source_text := FileAccess.get_file_as_string("res://combat_vfx_3d.gd")
	for forbidden in ["Sprite3D", "AnimatedSprite", "ImageTexture", "Image.create", "Texture2D"]:
		if source_text.contains(forbidden):
			failures.append("renderer contains image-based path: " + forbidden)
	var expected: Dictionary = {
		"eos_053":{"type":"fire", "category":"special", "pattern":"line", "reach":10, "power":18, "pp":12},
		"eos_308":{"type":"water", "category":"special", "pattern":"corner_front", "reach":1, "power":5, "pp":17},
		"eos_129":{"type":"electric", "category":"special", "pattern":"radius", "reach":1, "power":18, "pp":10},
		"eos_182":{"type":"grass", "category":"physical", "pattern":"front", "reach":1, "power":6, "pp":18},
		"eos_028":{"type":"rock", "category":"physical", "pattern":"front", "reach":1, "power":5, "pp":16},
		"eos_234":{"type":"psychic", "category":"special", "pattern":"front", "reach":1, "power":5, "pp":22}
	}
	var gameplay_before: Dictionary = {}
	var casts: Array[Dictionary] = []
	var families: Dictionary = {}
	for id in IDS:
		if not VFX.is_remastered(id):
			failures.append("move not routed to mesh remaster: " + id)
		var family: String = VFX.family_for_move(id)
		if family.is_empty() or families.has(family):
			failures.append("move family is missing or shared: " + id)
		families[family] = true
		var record: Dictionary = Rules.MOVE_LIBRARY.get(id, {})
		if record.is_empty() or str(record.get("name", "")) != NAMES[id]:
			failures.append("runtime catalog identity changed: " + id)
		for field in expected[id]:
			if record.get(field) != expected[id][field]:
				failures.append("runtime gameplay data changed: " + id + "." + field)
		gameplay_before[id] = record.duplicate(true)
		casts.append(_fixture(id, Vector2i(1, -1), 0.18, true))
	var original: Dictionary = casts[0].duplicate(true)
	var batch_stats: Dictionary = renderer.render_casts(casts)
	if int(batch_stats.get("cast_count", 0)) != IDS.size():
		failures.append("representative cast count")
	if int(batch_stats.get("family_count", 0)) != IDS.size() or int(batch_stats.get("surface_count", 0)) != IDS.size():
		failures.append("family renderer grouping")
	if int(batch_stats.get("confirmed_impacts", 0)) != IDS.size():
		failures.append("confirmed impact timing")
	if int(batch_stats.get("vertex_count", 0)) <= 0 or int(batch_stats.get("maximum_family_vertices", 0)) > 6000:
		failures.append("mobile mesh vertex budget")
	if casts[0] != original:
		failures.append("renderer mutated the cast event")
	var signatures: Dictionary = {}
	for id in IDS:
		var family: String = VFX.family_for_move(id)
		var mesh: ImmediateMesh = renderer.render_meshes[family]
		if mesh.get_surface_count() != 1:
			failures.append("missing live mesh surface: " + family)
			continue
		var signature: String = _signature(mesh)
		if signatures.has(signature):
			failures.append("move choreography is not visually distinct: " + id)
		signatures[signature] = id
	for id in IDS:
		if Rules.MOVE_LIBRARY[id] != gameplay_before[id]:
			failures.append("renderer altered move catalog: " + id)
	var eight_way: Array[Dictionary] = []
	for direction in DIRECTIONS:
		eight_way.append(_fixture("eos_053", direction, 0.12, false))
	var direction_stats: Dictionary = renderer.render_casts(eight_way)
	if int(direction_stats.get("cast_count", 0)) != 8 or int(direction_stats.get("family_count", 0)) != 1 or int(direction_stats.get("vertex_count", 0)) <= 0:
		failures.append("eight-direction path rendering")
	if int(direction_stats.get("maximum_family_vertices", 0)) > 3000 or int(direction_stats.get("vertex_count", 0)) > 15000:
		failures.append("crowded mesh budgets")
	var impact_stats: Dictionary = renderer.render_casts([
		_fixture("eos_053", Vector2i(1, 0), 0.27, true),
		_fixture("eos_053", Vector2i(-1, 0), 0.27, false)
	])
	if int(impact_stats.get("confirmed_impacts", 0)) != 1:
		failures.append("miss displayed a confirmed impact")
	if int(impact_stats.get("cast_count", 0)) != 2:
		failures.append("simultaneous cast handling")
	var boundary_stats: Dictionary = renderer.render_casts([
		_fixture("eos_234", Vector2i(0, 1), 0.165, true),
		_fixture("eos_234", Vector2i(1, 0), 0.165, false)
	])
	if int(boundary_stats.get("confirmed_impacts", 0)) != 1:
		failures.append("impact was displayed outside confirmed result timing")
	var crowded: Array[Dictionary] = []
	for i in range(12):
		crowded.append(_fixture("eos_308", DIRECTIONS[i % DIRECTIONS.size()], 0.12, false))
	var crowd_stats: Dictionary = renderer.render_casts(crowded)
	if int(crowd_stats.get("cast_count", 0)) != 10 or int(crowd_stats.get("dropped_casts", 0)) != 2:
		failures.append("cast-pool saturation behavior")
	if int(crowd_stats.get("maximum_family_vertices", 0)) > 3000 or int(crowd_stats.get("vertex_count", 0)) > 15000:
		failures.append("crowded cast mesh budget")
	renderer.render_casts([])
	for family in renderer.render_nodes:
		if renderer.render_nodes[family].visible:
			failures.append("stale geometry left visible: " + str(family))
	renderer.queue_free()
	if failures.is_empty():
		print("KINDRIA_COMBAT_VFX_3D_PASS moves=6 families=6 directions=8 image_paths=0 gameplay_changes=0")
		quit(0)
	else:
		print("KINDRIA_COMBAT_VFX_3D_FAIL failures=", failures)
		quit(1)
