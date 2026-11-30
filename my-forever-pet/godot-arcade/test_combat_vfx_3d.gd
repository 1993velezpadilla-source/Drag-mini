extends SceneTree
const VFX = preload("res://combat_vfx_3d.gd")
const Rules = preload("res://dungeon_rules.gd")
const Dungeon = preload("res://dungeon_view.gd")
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

func _signature(mesh: ArrayMesh) -> String:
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
	if int(batch_stats.get("vertex_count", 0)) <= 0 or int(batch_stats.get("vertex_count", 0)) > VFX.MAX_VERTICES_PER_FRAME or int(batch_stats.get("maximum_family_vertices", 0)) > VFX.MAX_VERTICES_PER_FAMILY:
		failures.append("mobile mesh vertex budget")
	if casts[0] != original:
		failures.append("renderer mutated the cast event")
	var signatures: Dictionary = {}
	for id in IDS:
		var family: String = VFX.family_for_move(id)
		var mesh: ArrayMesh = renderer.render_meshes[family]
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
	if int(direction_stats.get("maximum_family_vertices", 0)) > VFX.MAX_VERTICES_PER_FAMILY or int(direction_stats.get("vertex_count", 0)) > VFX.MAX_VERTICES_PER_FRAME:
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
	if int(crowd_stats.get("maximum_family_vertices", 0)) > VFX.MAX_VERTICES_PER_FAMILY or int(crowd_stats.get("vertex_count", 0)) > VFX.MAX_VERTICES_PER_FRAME:
		failures.append("crowded cast mesh budget")
	# Sample full lifetimes, including the first and terminal frames. Reject invalid
	# normals/vertices and missing shader attributes, not merely a nonempty mesh.
	for id in IDS:
		for direction in DIRECTIONS:
			for phase in [0.0,0.001,0.2,0.549,0.55,0.8,0.999,1.0,1.2]:
				var fixture: Dictionary = _fixture(id,direction,phase*0.30,true)
				var before: Dictionary = fixture.duplicate(true)
				var stats: Dictionary = renderer.render_casts([fixture])
				if fixture != before:failures.append("lifetime sample mutated event: "+id)
				if phase<=0.0 or phase>=1.0:
					if int(stats.vertex_count)!=0 or int(stats.surface_count)!=0:failures.append("expired or unstarted cast is visible: "+id)
				for family in renderer.render_meshes:
					var mesh: ArrayMesh = renderer.render_meshes[family]
					if mesh.get_surface_count()==0:continue
					var arrays: Array = mesh.surface_get_arrays(0)
					var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
					for attribute in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
						if arrays[attribute].size()!=positions.size():failures.append("incomplete shader vertex data: "+id)
					for position in positions:
						if not position.is_finite():failures.append("nonfinite vertex: "+id)
					for normal in arrays[Mesh.ARRAY_NORMAL]:
						if not normal.is_finite() or normal.length_squared()<0.5:failures.append("invalid shading normal: "+id)
	var malformed: Dictionary=_fixture("eos_053",Vector2i.RIGHT,0.1,true)
	malformed.points=[]
	if int(renderer.render_casts([malformed]).surface_count)!=0:failures.append("malformed path created a surface")
	# Confirmed result knowledge must not leak a hit before the existing impact clock.
	for id in IDS:
		for peak in [0.20,0.55,0.85]:
			var hit: Dictionary=_fixture(id,Vector2i(1,-1),(peak-0.001)*0.30,true)
			var miss: Dictionary=_fixture(id,Vector2i(1,-1),(peak-0.001)*0.30,false)
			hit.profile.impact=peak;miss.profile.impact=peak
			renderer.render_casts([hit])
			var before_hit: String=_signature(renderer.render_meshes[VFX.family_for_move(id)])
			renderer.render_casts([miss])
			if before_hit!=_signature(renderer.render_meshes[VFX.family_for_move(id)]):failures.append("early hit geometry: "+id)
			hit.age=(peak+0.03)*0.30;miss.age=(peak+0.03)*0.30
			renderer.render_casts([hit])
			var after_hit: String=_signature(renderer.render_meshes[VFX.family_for_move(id)])
			renderer.render_casts([miss])
			if after_hit==_signature(renderer.render_meshes[VFX.family_for_move(id)]):failures.append("confirmed hit/miss silhouettes are identical: "+id)
	# The rotated anisotropic water droplets need the ellipsoid gradient normal,
	# otherwise their sheen/Fresnel is wrong even though positions look valid.
	renderer.render_casts([])
	renderer.cast_limit=VFX.MAX_VERTICES_PER_FAMILY
	renderer.active_quality_scale=1.0
	var shape_size:=Vector3(0.09,0.31,0.055)
	var shape_center:=Vector3(0.3,0.8,-0.2)
	var shape_basis:=Basis.from_euler(Vector3(0.4,-0.3,0.8))
	renderer._globe(shape_center,shape_size,Color.WHITE,0.3,10,shape_basis)
	for i in range(renderer.vertices.size()):
		var local: Vector3=shape_basis.inverse()*(renderer.vertices[i]-shape_center)
		var expected_normal: Vector3=(shape_basis*(local/(shape_size*shape_size))).normalized()
		if expected_normal.dot(renderer.normals[i])<0.999:failures.append("ellipsoid inverse-transpose normal")
	renderer.render_casts([])
	# Replacing a preview target can leave an old freed entry until actor refresh.
	# The captured dungeon previously cast this freed Variant before checking it.
	var view= Dungeon.new()
	var retired_actor:=Node3D.new()
	view.actor_nodes["enemy:retired"]=retired_actor
	retired_actor.free()
	view.living_status_fx()
	var ledger: Dictionary={Vector2i(1,0):{"damage":0,"misses":1},Vector2i(0,1):{"damage":0,"blocked":1},Vector2i(-1,0):{"damage":3,"hits":1}}
	if view.combat_vfx_confirmed_targets(ledger).size()!=1:failures.append("miss/blocked ledger included as an impact target")
	# The retired gold torus must not cover remastered contact geometry.
	view.attack_fx=MeshInstance3D.new()
	for move_id in VFX.MOVE_STYLE:
		var pose: Dictionary=view.player_cast_sample(move_id,Vector2i.ZERO,Vector2i.RIGHT,0.0)
		var contact_age: float=float(pose.duration)*float(pose.impact)+0.001
		view.begin_player_cast_pose({"fx":move_id,"from":Vector2i.ZERO,"to":Vector2i.RIGHT,"results":{}},contact_age)
		if view.attack_fx.visible:failures.append("legacy gold ring covered 3D move: "+move_id)
	view.attack_fx.free()
	view.free()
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
