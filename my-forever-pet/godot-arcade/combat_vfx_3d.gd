extends Node3D
# Original real-time mesh choreography for the first Android VFX remaster batch.
# Cast geometry consumes the existing normalized cast clock and never writes to combat state.
const MOVE_STYLE: Dictionary = {
	"eos_053": {"family":"fire", "outer":"#ed552d", "mid":"#ff9a39", "core":"#fff2a8"},
	"eos_308": {"family":"water", "outer":"#208fc4", "mid":"#64d8ee", "core":"#e4ffff"},
	"eos_129": {"family":"electric", "outer":"#7c4dff", "mid":"#68d7ff", "core":"#f5ffff"},
	"eos_182": {"family":"grass", "outer":"#386c42", "mid":"#7ec650", "core":"#d5f7a0"},
	"eos_028": {"family":"rock", "outer":"#655447", "mid":"#ac8f6e", "core":"#ead4aa"},
	"eos_234": {"family":"psychic", "outer":"#9f4aa8", "mid":"#dd76dc", "core":"#d4f8ff"}
}
const FAMILY_ORDER: Array[String] = ["fire", "water", "electric", "grass", "rock", "psychic"]
const MAX_CASTS_PER_FAMILY: int = 10
const MAX_VERTICES_PER_FAMILY: int = 3000
const MAX_VERTICES_PER_FRAME: int = 15000

var render_meshes: Dictionary = {}
var render_nodes: Dictionary = {}
var render_materials: Dictionary = {}
var active_mesh: ImmediateMesh
var active_vertex_count: int = 0
var frame_vertex_count: int = 0
var active_quality_scale: float = 1.0

static func is_remastered(id: String) -> bool:
	return MOVE_STYLE.has(id)

static func family_for_move(id: String) -> String:
	var style: Dictionary = MOVE_STYLE.get(id, {})
	return str(style.get("family", ""))

func _ready() -> void:
	_ensure_renderers()

func _ensure_renderers() -> void:
	for family in FAMILY_ORDER:
		if render_meshes.has(family):
			continue
		var mesh := ImmediateMesh.new()
		var node := MeshInstance3D.new()
		node.name = "KindriaVFX3D_" + family
		node.mesh = mesh
		node.material_override = _make_material(family)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		render_meshes[family] = mesh
		render_nodes[family] = node
		render_materials[family] = node.material_override

func _make_material(family: String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.72
	if family in ["fire", "electric", "psychic"]:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return material

func render_casts(casts: Array) -> Dictionary:
	_ensure_renderers()
	frame_vertex_count = 0
	var grouped: Dictionary = {}
	for family in FAMILY_ORDER:
		grouped[family] = []
	var dropped_casts: int = 0
	for value in casts:
		if not value is Dictionary:
			continue
		var burst: Dictionary = value
		if float(burst.get("age", 0.0)) <= 0.0:
			continue
		var id: String = str(burst.get("id", ""))
		var family: String = family_for_move(id)
		if family.is_empty():
			continue
		var entries: Array = grouped[family]
		if entries.size() >= MAX_CASTS_PER_FAMILY:
			dropped_casts += 1
			continue
		entries.append(burst)
		grouped[family] = entries
	var rendered_casts: int = 0
	var confirmed_impacts: int = 0
	var rendered_families: int = 0
	var rendered_surfaces: int = 0
	var maximum_family_vertices: int = 0
	for family in FAMILY_ORDER:
		var mesh: ImmediateMesh = render_meshes[family]
		var node: MeshInstance3D = render_nodes[family]
		mesh.clear_surfaces()
		var entries: Array = grouped[family]
		if entries.is_empty():
			node.hide()
			continue
		active_mesh = mesh
		active_vertex_count = 0
		active_quality_scale = clampf(1.0 / sqrt(float(entries.size())), 0.32, 1.0)
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, render_materials[family])
		for burst in entries:
			var duration: float = maxf(0.001, float(burst.get("duration", 0.3)))
			var age: float = maxf(0.0, float(burst.get("age", 0.0)))
			var t: float = clampf(age / duration, 0.0, 1.0)
			var profile: Dictionary = burst.get("profile", {})
			var impact: float = clampf(float(profile.get("impact", 0.5)), 0.01, 0.98)
			var targets: Array = burst.get("confirmed_targets", [])
			if t >= impact and not targets.is_empty():
				confirmed_impacts += 1
			_render_move(str(burst.get("id", "")), burst, t, impact, targets)
			rendered_casts += 1
		mesh.surface_end()
		node.visible = active_vertex_count > 0
		if active_vertex_count > 0:
			rendered_families += 1
			rendered_surfaces += 1
		maximum_family_vertices = maxi(maximum_family_vertices, active_vertex_count)
		frame_vertex_count += active_vertex_count
	active_mesh = null
	return {
		"cast_count": rendered_casts,
		"family_count": rendered_families,
		"surface_count": rendered_surfaces,
		"vertex_count": frame_vertex_count,
		"maximum_family_vertices": maximum_family_vertices,
		"confirmed_impacts": confirmed_impacts,
		"dropped_casts": dropped_casts
	}

func _render_move(id: String, burst: Dictionary, t: float, impact: float, targets: Array) -> void:
	var points: Array = burst.get("points", [])
	if points.size() < 2:
		return
	match id:
		"eos_053":
			_draw_fire(points, t, impact, targets)
		"eos_308":
			_draw_water(points, t, impact, targets)
		"eos_129":
			_draw_electric(points, t, impact, targets, id.hash())
		"eos_182":
			_draw_grass(points, t, impact, targets)
		"eos_028":
			_draw_rock(points, t, impact, targets)
		"eos_234":
			_draw_psychic(points, t, impact, targets)

func _travel(t: float, impact: float) -> float:
	return clampf(t / maxf(0.01, impact), 0.0, 1.0)

func _impact_age(t: float, impact: float) -> float:
	return clampf((t - impact) / maxf(0.02, 1.0 - impact), 0.0, 1.0)

func _travel_alpha(t: float, impact: float) -> float:
	if t <= impact:
		return 1.0
	return clampf(1.0 - _impact_age(t, impact) * 4.0, 0.0, 1.0)

func _alpha_color(value: Color, alpha: float) -> Color:
	return Color(value.r, value.g, value.b, value.a * clampf(alpha, 0.0, 1.0))

func _color(id: String, key: String, alpha: float = 1.0) -> Color:
	var config: Dictionary = MOVE_STYLE.get(id, {})
	return _alpha_color(Color(str(config.get(key, "#ffffff"))), alpha)

func _path_at(points: Array, progress: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1:
		return points[0]
	var p: float = clampf(progress, 0.0, 1.0)
	var segment_count: int = points.size() - 1
	var scaled: float = p * float(segment_count)
	var index: int = mini(segment_count - 1, floori(scaled))
	var local_t: float = scaled - float(index)
	var a: Vector3 = points[index]
	var b: Vector3 = points[index + 1]
	return a.lerp(b, local_t)

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	if active_mesh == null or active_vertex_count + 3 > MAX_VERTICES_PER_FAMILY or frame_vertex_count + active_vertex_count + 3 > MAX_VERTICES_PER_FRAME:
		return
	for vertex in [a, b, c]:
		active_mesh.surface_set_color(color)
		active_mesh.surface_add_vertex(vertex)
	active_vertex_count += 3

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(a, b, c, color)
	_tri(a, c, d, color)

func _ribbon_segment(a: Vector3, b: Vector3, width: float, outer: Color, core: Color = Color.TRANSPARENT) -> void:
	var direction: Vector3 = b - a
	if direction.length_squared() < 0.000001:
		return
	direction = direction.normalized()
	var side: Vector3 = direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = direction.cross(Vector3.RIGHT)
	if side.length_squared() < 0.0001:
		side = Vector3.FORWARD
	side = side.normalized() * width * 0.5
	var up: Vector3 = direction.cross(side.normalized()).normalized() * width * 0.5
	_quad(a - side - up, a + side - up, b + side - up, b - side - up, outer)
	_quad(a - side + up, a + side + up, b + side + up, b - side + up, outer)
	if core.a > 0.0:
		var thin: Vector3 = side.normalized() * width * 0.16
		_quad(a - thin, a + thin, b + thin, b - thin, core)

func _draw_tube(points: Array, progress: float, radius: float, color: Color, clock: float, phase: float, wobble: float, steps: int = 14, sides: int = 5) -> void:
	if progress <= 0.001 or radius <= 0.001:
		return
	var quality_steps: int = maxi(3, roundi(float(steps) * active_quality_scale))
	var quality_sides: int = maxi(3, roundi(float(sides) * active_quality_scale))
	var sample_count: int = clampi(ceili(float(quality_steps) * progress), 2, quality_steps)
	var previous: Array[Vector3] = []
	for i in range(sample_count + 1):
		var along: float = progress * float(i) / float(sample_count)
		var before: float = maxf(0.0, along - 0.01)
		var after: float = minf(1.0, along + 0.01)
		var tangent: Vector3 = (_path_at(points, after) - _path_at(points, before)).normalized()
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.FORWARD
		var axis_x: Vector3 = tangent.cross(Vector3.UP)
		if axis_x.length_squared() < 0.0001:
			axis_x = tangent.cross(Vector3.RIGHT)
		axis_x = axis_x.normalized().rotated(tangent, clock * 0.7 + along * TAU * 1.2 + phase)
		var axis_z: Vector3 = tangent.cross(axis_x).normalized()
		var wave: float = clock * 13.0 + along * TAU * 3.0 + phase
		var center: Vector3 = _path_at(points, along)
		center += Vector3(cos(wave) * wobble, sin(wave * 0.72) * wobble * 0.48, sin(wave) * wobble)
		var local_radius: float = radius * (0.62 + 0.38 * sin(PI * float(i) / float(sample_count)))
		var ring: Array[Vector3] = []
		for side_index in range(quality_sides):
			var angle: float = TAU * float(side_index) / float(quality_sides)
			ring.append(center + (axis_x * cos(angle) + axis_z * sin(angle)) * local_radius)
		if not previous.is_empty():
			for side_index in range(quality_sides):
				var next: int = (side_index + 1) % quality_sides
				_quad(previous[side_index], previous[next], ring[next], ring[side_index], color)
		previous = ring

func _ring(center: Vector3, radius: float, thickness: float, normal: Vector3, color: Color, segments: int = 20, aspect: float = 1.0, spin: float = 0.0) -> void:
	var axis_x: Vector3 = normal.normalized().cross(Vector3.UP)
	if axis_x.length_squared() < 0.0001:
		axis_x = Vector3.RIGHT
	axis_x = axis_x.normalized()
	var axis_y: Vector3 = normal.normalized().cross(axis_x).normalized()
	var previous_outer := Vector3.ZERO
	var previous_inner := Vector3.ZERO
	var quality_segments: int = maxi(8, roundi(float(segments) * active_quality_scale))
	for i in range(quality_segments + 1):
		var angle: float = TAU * float(i) / float(quality_segments) + spin
		var radial: Vector3 = axis_x * cos(angle) + axis_y * sin(angle) * aspect
		var outer: Vector3 = center + radial * radius
		var inner: Vector3 = center + radial * maxf(0.0, radius - thickness)
		if i > 0:
			var next_angle: float = TAU * float(i) / float(quality_segments) + spin
			var next_radial: Vector3 = axis_x * cos(next_angle) + axis_y * sin(next_angle) * aspect
			var next_outer: Vector3 = center + next_radial * radius
			var next_inner: Vector3 = center + next_radial * maxf(0.0, radius - thickness)
			_quad(previous_inner, previous_outer, next_outer, next_inner, color)
		previous_outer = outer
		previous_inner = inner

func _octahedron(center: Vector3, radius: float, color: Color, spin: float = 0.0) -> void:
	var top: Vector3 = center + Vector3.UP * radius
	var bottom: Vector3 = center - Vector3.UP * radius
	var ring: Array[Vector3] = [
		center + Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, spin),
		center + Vector3(0.0, 0.0, radius).rotated(Vector3.UP, spin),
		center + Vector3(-radius, 0.0, 0.0).rotated(Vector3.UP, spin),
		center + Vector3(0.0, 0.0, -radius).rotated(Vector3.UP, spin)
	]
	for i in range(4):
		var next: int = (i + 1) % 4
		_tri(top, ring[i], ring[next], color)
		_tri(bottom, ring[next], ring[i], color.darkened(0.34))

func _leaf(center: Vector3, direction: Vector3, length: float, width: float, light: Color, dark: Color) -> void:
	var axis: Vector3 = direction.normalized()
	if axis.length_squared() < 0.0001:
		axis = Vector3.UP
	var side: Vector3 = axis.cross(Vector3.FORWARD)
	if side.length_squared() < 0.0001:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized() * width * 0.5
	var back: Vector3 = center - axis * length * 0.5
	var tip: Vector3 = center + axis * length * 0.5
	_tri(back, center + side, tip, dark)
	_tri(tip, center - side, back, light)
	_ribbon_segment(back, tip, 0.012, _color("eos_182", "outer", light.a), light)

func _draw_fire(points: Array, t: float, impact: float, targets: Array) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var clock: float = t * 2.8
	_draw_tube(points, progress, 0.20, _color("eos_053", "outer", alpha), clock, 0.2, 0.055, 16, 6)
	_draw_tube(points, progress, 0.125, _color("eos_053", "mid", alpha), clock, 1.0, 0.035, 16, 6)
	_draw_tube(points, progress, 0.055, _color("eos_053", "core", alpha), clock, 2.1, 0.018, 16, 5)
	for i in range(7):
		var f: float = float(i + 1) / 8.0
		if f > progress:
			continue
		var p: Vector3 = _path_at(points, f)
		var lift: float = 0.08 + f * 0.18 + maxf(0.0, t - impact) * 0.52
		p += Vector3(cos(clock + f * 17.0) * 0.13, lift, sin(clock + f * 17.0) * 0.13)
		_octahedron(p, 0.045 + 0.018 * sin(clock * 4.0 + f * 11.0), _color("eos_053", "mid", alpha), clock + f)
	if not targets.is_empty() and t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 3):
			var target: Vector3 = target_value
			for i in range(5):
				var side: float = float(i - 2) * 0.12
				var flame_path: Array = [
					target + Vector3(side, 0.06, 0.0),
					target + Vector3(side * 0.6, 0.20 + age * 0.18, side * 0.3),
					target + Vector3(side * 0.25, 0.42 + age * 0.28, side * 0.5)
				]
				var tongue_color: Color = _color("eos_053", "mid", 1.0 - age)
				_draw_tube(flame_path, 1.0, 0.055 - age * 0.018, tongue_color, clock + float(i), float(i) * 0.2, 0.025, 5, 4)

func _draw_water(points: Array, t: float, impact: float, targets: Array) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var clock: float = t * 3.1
	_draw_tube(points, progress, 0.125, _color("eos_308", "outer", alpha), clock, 0.0, 0.045, 16, 6)
	_draw_tube(points, progress, 0.064, _color("eos_308", "mid", alpha), clock, 1.2, 0.025, 16, 6)
	_draw_tube(points, progress, 0.027, _color("eos_308", "core", alpha), clock, 2.3, 0.012, 16, 5)
	for i in range(6):
		var f: float = float(i + 1) / 7.0
		if f > progress:
			continue
		var p: Vector3 = _path_at(points, f)
		p += Vector3(cos(clock * 1.8 + f * 13.0) * 0.12, 0.10 + sin(clock + f * 8.0) * 0.10, sin(clock * 1.8 + f * 13.0) * 0.12)
		_octahedron(p, 0.035, _color("eos_308", "core", alpha), clock + f)
	if not targets.is_empty() and t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 3):
			var target: Vector3 = target_value
			var fade: float = 1.0 - age
			for ring_index in range(3):
				var radius: float = 0.18 + age * (0.75 + float(ring_index) * 0.28)
				_ring(Vector3(target.x, 0.08 + float(ring_index) * 0.035, target.z), radius, 0.055, Vector3.UP, _color("eos_308", "mid", fade * 0.82), 20, 0.72, clock + float(ring_index))
			for i in range(8):
				var angle: float = TAU * float(i) / 8.0 + clock
				var flight: float = sin(age * PI) * 0.55 + age * 0.18
				var drop: Vector3 = target + Vector3(cos(angle) * age * 0.72, flight, sin(angle) * age * 0.72)
				_octahedron(drop, 0.052 * fade + 0.012, _color("eos_308", "core", fade), angle)

func _electric_noise(seed_value: int, index: int, phase: int) -> float:
	var value: float = sin(float(seed_value) * 12.9898 + float(index) * 78.233 + float(phase) * 37.719) * 43758.5453
	return (value - floorf(value)) * 2.0 - 1.0

func _bolt(start: Vector3, finish: Vector3, seed_value: int, clock: float, color: Color, width: float, branches: int) -> void:
	var direction: Vector3 = finish - start
	if direction.length_squared() < 0.0001:
		return
	var axis: Vector3 = direction.normalized()
	var side: Vector3 = axis.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var phase: int = floori(clock * 24.0)
	var bolt_points: Array[Vector3] = []
	var segments: int = maxi(3, roundi(8.0 * active_quality_scale))
	for i in range(segments + 1):
		var f: float = float(i) / float(segments)
		var p: Vector3 = start.lerp(finish, f)
		if i > 0 and i < segments:
			p += side * _electric_noise(seed_value, i, phase) * 0.22
			p += Vector3.UP * _electric_noise(seed_value + 17, i, phase) * 0.18
		bolt_points.append(p)
	for i in range(segments):
		_ribbon_segment(bolt_points[i], bolt_points[i + 1], width, color, _color("eos_129", "core", color.a))
	for branch in range(branches):
		var branch_slots: int = maxi(1, segments - 1)
		var index: int = 1 + posmod(branch * 3 + seed_value, branch_slots)
		var origin: Vector3 = bolt_points[index]
		var branch_end: Vector3 = origin + side * _electric_noise(seed_value + branch * 7, index, phase) * 0.42 + Vector3.UP * (0.12 + absf(_electric_noise(seed_value + 41, index, phase)) * 0.40)
		_ribbon_segment(origin, branch_end, width * 0.62, color, _color("eos_129", "core", color.a))

func _draw_electric(points: Array, t: float, impact: float, targets: Array, seed_value: int) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var source: Vector3 = points[0]
	var main_target: Vector3 = _path_at(points, progress)
	var destinations: Array = targets.slice(0, 6) if not targets.is_empty() and t >= impact else [main_target]
	var clock: float = t * 4.0
	for i in range(destinations.size()):
		var destination: Vector3 = destinations[i]
		_bolt(source, destination + Vector3.UP * 0.24, seed_value + i * 31, clock, _color("eos_129", "mid", alpha), 0.075, 3)
	if t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 6):
			var target: Vector3 = target_value
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0 + clock
				var end: Vector3 = target + Vector3(cos(angle) * (0.22 + age * 0.18), 0.62 + sin(angle * 2.0) * 0.12, sin(angle) * (0.22 + age * 0.18))
				_ribbon_segment(target + Vector3.UP * 0.08, end, 0.052 * (1.0 - age), _color("eos_129", "mid", 1.0 - age), _color("eos_129", "core", 1.0 - age))

func _draw_grass(points: Array, t: float, impact: float, targets: Array) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var clock: float = t * 3.4
	_draw_tube(points, progress, 0.055, _color("eos_182", "outer", alpha), clock, 0.3, 0.11, 17, 5)
	_draw_tube(points, progress, 0.032, _color("eos_182", "mid", alpha), clock, 1.8, 0.085, 17, 5)
	for i in range(8):
		var f: float = float(i + 1) / 9.0
		if f > progress:
			continue
		var center: Vector3 = _path_at(points, f)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		center += Vector3(side * 0.10, 0.08 + 0.10 * sin(f * PI), -side * 0.04)
		var leaf_color: Color = _color("eos_182", "core" if i % 3 == 0 else "mid", alpha)
		_leaf(center, Vector3(side * 0.55, 0.28, 0.42), 0.24, 0.11, leaf_color, _color("eos_182", "outer", alpha))
	if not targets.is_empty() and t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 3):
			var target: Vector3 = target_value
			for i in range(6):
				var angle: float = TAU * float(i) / 6.0
				var root_path: Array = [
					target + Vector3(cos(angle) * 0.08, 0.05, sin(angle) * 0.08),
					target + Vector3(cos(angle) * (0.16 + age * 0.2), 0.11, sin(angle) * (0.16 + age * 0.2)),
					target + Vector3(cos(angle) * (0.24 + age * 0.32), 0.08, sin(angle) * (0.24 + age * 0.32))
				]
				_draw_tube(root_path, 1.0, 0.024, _color("eos_182", "mid", 1.0 - age), clock + angle, angle, 0.0, 4, 4)
				_leaf(root_path[-1], Vector3(cos(angle), 0.42, sin(angle)), 0.21, 0.09, _color("eos_182", "core", 1.0 - age), _color("eos_182", "outer", 1.0 - age))

func _rock_mesh(center: Vector3, scale_value: float, spin: float, alpha: float) -> void:
	var local: Array[Vector3] = [
		Vector3(0.05, 1.0, 0.02), Vector3(-0.08, -0.82, 0.04),
		Vector3(1.0, 0.0, 0.12), Vector3(0.08, 0.02, 0.86),
		Vector3(-0.92, -0.04, -0.08), Vector3(-0.06, 0.08, -1.0)
	]
	var world: Array[Vector3] = []
	for vertex in local:
		var shaped: Vector3 = Vector3(vertex.x * 0.18, vertex.y * 0.16, vertex.z * 0.17) * scale_value
		world.append(center + shaped.rotated(Vector3.UP, spin).rotated(Vector3.FORWARD, spin * 0.34))
	var faces: Array[Vector3i] = [
		Vector3i(0, 2, 3), Vector3i(0, 3, 4), Vector3i(0, 4, 5), Vector3i(0, 5, 2),
		Vector3i(1, 3, 2), Vector3i(1, 4, 3), Vector3i(1, 5, 4), Vector3i(1, 2, 5)
	]
	var shades: Array[Color] = [
		_alpha_color(Color("#d0ad7d"), alpha), _alpha_color(Color("#b99468"), alpha), _alpha_color(Color("#8c7257"), alpha), _alpha_color(Color("#c9a779"), alpha),
		_alpha_color(Color("#7e6754"), alpha), _alpha_color(Color("#a58662"), alpha), _alpha_color(Color("#75614f"), alpha), _alpha_color(Color("#b08d66"), alpha)
	]
	for i in range(faces.size()):
		var face: Vector3i = faces[i]
		_tri(world[face.x], world[face.y], world[face.z], shades[i])

func _draw_rock(points: Array, t: float, impact: float, targets: Array) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var center: Vector3 = _path_at(points, progress)
	center.y += sin(progress * PI) * 0.74 + 0.14
	_rock_mesh(center, 1.0, t * 14.0, alpha)
	for i in range(5):
		var f: float = float(i + 1) / 7.0
		if f > progress:
			continue
		var chip: Vector3 = _path_at(points, f)
		chip += Vector3(cos(t * 9.0 + f * 20.0) * 0.11, sin(t * 12.0 + f * 16.0) * 0.12, sin(t * 9.0 + f * 20.0) * 0.11)
		_rock_mesh(chip, 0.34, -t * 19.0 + f, alpha * 0.82)
	if not targets.is_empty() and t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 3):
			var target: Vector3 = target_value
			var ground := Vector3(target.x, 0.07, target.z)
			for i in range(7):
				var angle: float = TAU * float(i) / 7.0
				var end: Vector3 = ground + Vector3(cos(angle) * (0.30 + age * 0.52), 0.03, sin(angle) * (0.30 + age * 0.52))
				_ribbon_segment(ground, end, 0.035 * (1.0 - age), _color("eos_028", "outer", 1.0 - age), _color("eos_028", "core", (1.0 - age) * 0.72))
				var chip: Vector3 = end + Vector3.UP * (0.12 + sin(age * PI) * 0.25)
				_rock_mesh(chip, 0.25 * (1.0 - age * 0.45), angle + age * 7.0, 1.0 - age)

func _diamond(center: Vector3, radius: float, spin: float, outer: Color, core: Color) -> void:
	var top: Vector3 = center + Vector3.UP * radius
	var bottom: Vector3 = center - Vector3.UP * radius * 0.72
	var side_a: Vector3 = center + Vector3(radius * cos(spin), 0.0, radius * sin(spin))
	var side_b: Vector3 = center - Vector3(radius * cos(spin), 0.0, radius * sin(spin))
	var forward_a: Vector3 = center + Vector3(-radius * sin(spin), 0.0, radius * cos(spin))
	var forward_b: Vector3 = center - Vector3(-radius * sin(spin), 0.0, radius * cos(spin))
	_tri(top, side_a, forward_a, core)
	_tri(top, forward_a, side_b, outer)
	_tri(top, side_b, forward_b, core)
	_tri(top, forward_b, side_a, outer)
	_tri(bottom, forward_a, side_a, outer.darkened(0.25))
	_tri(bottom, side_b, forward_a, core.darkened(0.15))
	_tri(bottom, forward_b, side_b, outer.darkened(0.25))
	_tri(bottom, side_a, forward_b, core.darkened(0.15))

func _draw_psychic(points: Array, t: float, impact: float, targets: Array) -> void:
	var progress: float = _travel(t, impact)
	var alpha: float = _travel_alpha(t, impact)
	var center: Vector3 = _path_at(points, progress)
	center += Vector3(0.0, 0.30 + sin(t * TAU * 2.0) * 0.10, 0.0)
	var axis: Vector3 = (points[-1] - points[0]).normalized()
	if axis.length_squared() < 0.0001:
		axis = Vector3.FORWARD
	_diamond(center, 0.22, t * 8.0, _color("eos_234", "outer", alpha), _color("eos_234", "core", alpha))
	_ring(center, 0.34, 0.026, axis, _color("eos_234", "mid", alpha), 22, 0.63, t * 5.0)
	_ring(center, 0.23, 0.018, Vector3.UP, _color("eos_234", "core", alpha * 0.82), 20, 0.78, -t * 6.0)
	for i in range(3):
		var angle: float = TAU * float(i) / 3.0 + t * 9.0
		var orbit: Vector3 = center + Vector3(cos(angle) * 0.40, sin(angle * 1.7) * 0.17, sin(angle) * 0.40)
		_diamond(orbit, 0.075, -t * 12.0 + angle, _color("eos_234", "mid", alpha), _color("eos_234", "core", alpha))
	if not targets.is_empty() and t >= impact:
		var age: float = _impact_age(t, impact)
		for target_value in targets.slice(0, 3):
			var target: Vector3 = target_value + Vector3.UP * 0.34
			for i in range(3):
				var axis_ring: Vector3 = Vector3(cos(float(i) * PI / 3.0 + t), 0.45, sin(float(i) * PI / 3.0 + t)).normalized()
				_ring(target, 0.22 + age * (0.52 + float(i) * 0.14), 0.032, axis_ring, _color("eos_234", "mid" if i % 2 == 0 else "core", 1.0 - age), 24, 0.62, t * (3.0 + float(i)))
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0 + t * 6.0
				var shard: Vector3 = target + Vector3(cos(angle) * (0.20 + age * 0.25), sin(age * PI) * 0.38, sin(angle) * (0.20 + age * 0.25))
				_diamond(shard, 0.09 * (1.0 - age * 0.5), angle, _color("eos_234", "outer", 1.0 - age), _color("eos_234", "core", 1.0 - age))
