extends Node3D
# Authored combat geometry. Only reads the existing cast clock and confirmed results.
# Meshes are batched by material family; no effect nodes are spawned during a cast.
const VISUAL_REVISION: int = 9
const Accents = preload("res://combat_vfx_accents.gd")
const Catalog = preload("res://combat_vfx_catalog.gd")
const Phenomena = preload("res://combat_vfx_phenomena.gd")
const Sculpted = preload("res://combat_vfx_sculpted.gd")
const WATER_SHADER = preload("res://combat_vfx_water.gdshader")
const SURFACE_SHADER = preload("res://combat_vfx_surface.gdshader")
const FIRE_SHADER = preload("res://combat_vfx_fire.gdshader")
const ELECTRIC_SHADER = preload("res://combat_vfx_electric.gdshader")
const PSYCHIC_SHADER = preload("res://combat_vfx_psychic.gdshader")
const Recipes = preload("res://combat_vfx_recipes.gd")
const MOVE_STYLE: Dictionary = Recipes.MOVES
const FAMILY_ORDER: Array[String] = ["fire", "water", "electric", "grass", "rock", "psychic", "ice", "ground", "poison", "flying", "normal", "fighting", "bug", "ghost", "dragon", "dark", "steel", "fairy"]
const MAX_CASTS_PER_FAMILY: int = 10
const MAX_VERTICES_PER_FAMILY: int = 7200
const MAX_VERTICES_PER_FRAME: int = 24000
const REFERENCE_IDS: Array[String]=["eos_053","eos_308","eos_129","eos_182","eos_028","eos_234"]
const IMPACT_VISUAL_LIFETIME: float=0.14
const AUTHORED_IMPACT_LIFETIMES: Dictionary={"eos_219":0.24,"eos_162":0.20,"lib_fairy_3":0.24,"eos_053":0.34,"eos_291":0.38,"eos_262":0.22,"eos_157":0.40,"eos_278":0.44,"eos_230":0.36,"eos_292":0.28,"eos_276":0.32,"eos_522":0.26,"eos_517":0.42,"eos_272":0.48,"eos_041":0.40,"eos_519":0.46,"eos_524":0.48,"lib_fire_2":0.43,"alt_nova_wisp":0.36,"lib_fire_3":0.44,"lib_fire_1":0.19,"nova_bolt":0.33,"eos_052":0.31,"eos_149":0.37,"eos_047":0.36,"eos_223":0.48}
const MAX_WORLD_REACTION_VERTICES: int = 2400
const MAX_IMPACT_VISUALS: int=32
# Whisperwood only. Four pooled, shadowless lights; no per-hit node allocation.
const WOODS_FIRE_LIGHT_CAP: int = 4
const WOODS_FIRE_LIGHT_PROFILES: Dictionary = {
	"eos_053":Vector3(1.35,2.65,0.62), "eos_291":Vector3(1.10,2.10,0.80),
	"eos_262":Vector3(0.48,1.10,0.34), "eos_157":Vector3(1.70,2.75,0.62),
	"eos_278":Vector3(1.65,2.80,0.35), "eos_230":Vector3(0.85,2.55,0.38),
	"eos_292":Vector3(0.82,1.35,0.56), "eos_276":Vector3(0.95,1.70,0.64),
	"eos_522":Vector3(0.65,1.25,0.56), "eos_517":Vector3(1.75,2.70,0.55),
	"eos_272":Vector3(2.00,3.30,0.45), "eos_041":Vector3(1.85,2.90,0.85),
	"eos_519":Vector3(1.15,2.25,0.25), "eos_524":Vector3(1.45,2.35,0.75),
	"lib_fire_2":Vector3(1.30,2.40,0.57), "alt_nova_wisp":Vector3(0.75,1.80,0.70),
	"lib_fire_3":Vector3(0.90,1.90,0.35), "lib_fire_1":Vector3(0.42,1.00,0.50),
	"nova_bolt":Vector3(1.15,2.00,0.70), "eos_052":Vector3(0.95,1.65,0.44),
	"eos_149":Vector3(1.10,2.00,0.90), "eos_047":Vector3(0.40,1.15,0.24),
	"eos_223":Vector3(1.15,2.65,1.25)
}
var woods_fire_lights: Array[OmniLight3D] = []
var impact_visuals: Array[Dictionary]=[]
var dropped_impact_visuals: int=0
var queued_impact_visuals: int=0
var catalog_renderer = Catalog.new()
var phenomena_renderer = Phenomena.new()
var sculpted_renderer = Sculpted.new()
var render_meshes: Dictionary = {}
var render_nodes: Dictionary = {}
var render_materials: Dictionary = {}
var world_reaction_mesh: ArrayMesh
var world_reaction_node: MeshInstance3D
var world_reaction_material: StandardMaterial3D
var frame_vertex_count: int = 0
var active_vertex_count: int = 0
var active_quality_scale: float = 1.0
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var phases := PackedVector2Array()
var cast_phase: float = 0.0
var cast_limit: int = 0
var cast_layer: float = 1.0
var icon_camera_position:=Vector3(0,2,7)
var icon_camera_valid: bool=false

static func is_remastered(id: String) -> bool:
	return MOVE_STYLE.has(id)

static func family_for_move(id: String) -> String:
	return str(MOVE_STYLE.get(id, {}).get("family", ""))

static func art_design_for_move(id: String) -> String:
	if Phenomena.ART_DESIGNS.has(id): return str(Phenomena.ART_DESIGNS[id])
	if Sculpted.SCULPTED_DESIGNS.has(id): return str(Sculpted.SCULPTED_DESIGNS[id])
	return str(MOVE_STYLE.get(id, {}).get("design", ""))

static func uses_catalog(id: String) -> bool:
	return is_remastered(id) and not id in REFERENCE_IDS

func has_pending_impacts() -> bool:
	return not impact_visuals.is_empty()

func advance_impacts(dt: float) -> void:
	for i in range(impact_visuals.size()-1,-1,-1):
		impact_visuals[i].age+=maxf(0.0,dt)
		if float(impact_visuals[i].age)>=float(impact_visuals[i].duration):impact_visuals.remove_at(i)

func queue_confirmed_impact(burst: Dictionary, targets: Array, elapsed: float, wave_index: int = 0, critical: bool = false) -> void:
	# Cosmetic dissipation only: the actual ledger dispatch, actor clock and
	# turn/input clocks are unchanged. Keep waves visible long enough to fold.
	var life: float=float(AUTHORED_IMPACT_LIFETIMES.get(str(burst.id),IMPACT_VISUAL_LIFETIME))
	if targets.is_empty() or elapsed>=life or str(MOVE_STYLE.get(str(burst.id),{}).get("form",""))=="splash":return
	if impact_visuals.size()>=MAX_IMPACT_VISUALS:
		impact_visuals.pop_front();dropped_impact_visuals+=1
	queued_impact_visuals+=1
	impact_visuals.append({"id":burst.id,"age":maxf(0.0,elapsed),"duration":life,
		"profile":burst.profile,"points":burst.points,"confirmed_targets":targets.duplicate(),"mesh_impact_only":true,"mesh_wave_index":wave_index,"mesh_critical":critical})

func queue_reaction(at: Vector3, direction: Vector3, terminal: bool, elapsed: float) -> void:
	var life: float=0.46 if terminal else 0.24
	if elapsed>=life:return
	if impact_visuals.size()>=MAX_IMPACT_VISUALS:
		impact_visuals.pop_front();dropped_impact_visuals+=1
	var forward: Vector3=direction.normalized() if direction.length_squared()>0.001 else Vector3.FORWARD
	impact_visuals.append({"id":"basic_strike","age":maxf(0.0,elapsed),"duration":life,
		"profile":{"impact":0.5},"points":[at-forward*0.3,at],"confirmed_targets":[at],"mesh_impact_only":true,"mesh_terminal":terminal})

func _ready() -> void:
	_ensure_renderers()

func _ensure_renderers() -> void:
	for family in FAMILY_ORDER:
		if render_meshes.has(family):
			continue
		var mesh := ArrayMesh.new()
		var material := ShaderMaterial.new()
		material.shader = PSYCHIC_SHADER if family in ["psychic","ghost"] else ELECTRIC_SHADER if family == "electric" else FIRE_SHADER if family == "fire" else WATER_SHADER if family == "water" else SURFACE_SHADER
		material.set_shader_parameter("family", FAMILY_ORDER.find(family))
		var node := MeshInstance3D.new()
		node.name = "KindriaVFX3D_" + family
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.hide()
		add_child(node)
		render_meshes[family] = mesh
		render_nodes[family] = node
		render_materials[family] = material
	if not is_instance_valid(world_reaction_node):
		world_reaction_mesh = ArrayMesh.new()
		world_reaction_material = StandardMaterial3D.new()
		world_reaction_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		world_reaction_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		world_reaction_material.vertex_color_use_as_albedo = true
		world_reaction_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		world_reaction_material.render_priority = 1
		world_reaction_node = MeshInstance3D.new()
		world_reaction_node.name = "KindriaVFX3D_WorldReaction"
		world_reaction_node.mesh = world_reaction_mesh
		world_reaction_node.material_override = world_reaction_material
		world_reaction_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_reaction_node.hide()
		add_child(world_reaction_node)
	if woods_fire_lights.is_empty():
		for i in range(WOODS_FIRE_LIGHT_CAP):
			var light := OmniLight3D.new()
			light.name = "WhisperwoodFireLight_%d" % i
			light.shadow_enabled = false
			light.omni_attenuation = 1.65
			light.light_specular = 0.28
			light.light_energy = 0.0
			light.hide()
			add_child(light)
			woods_fire_lights.append(light)

# Pick the strongest confirmed, unexpired fire sites. Coalesce coincident
# targets and reuse the same four nodes. No lighting for misses or other biomes.
func _update_woods_fire_lights(events: Array, casts: Array = [], biome: int = -1) -> int:
	var sites: Array[Dictionary] = []
	for value in events:
		if not value is Dictionary:continue
		var event: Dictionary = value
		if int(event.get("biome",-1))!=0 or str(event.get("family",""))!="fire":continue
		var id: String = str(event.get("move_id",""))
		if not WOODS_FIRE_LIGHT_PROFILES.has(id):continue
		var duration: float = float(event.get("duration",0.0))
		var age: float = float(event.get("age",0.0))
		if duration<=0.0 or age<0.0 or age>=duration:continue
		var p: float = age/duration
		var profile: Vector3 = WOODS_FIRE_LIGHT_PROFILES[id]
		var flicker: float = 0.92+0.08*sin(age*39.0+float(int(event.get("seed",0))%19))
		var envelope: float = (0.70+0.30*smoothstep(0.0,0.10,p))*(1.0-smoothstep(0.18,1.0,p))
		var energy: float = profile.x*envelope*flicker
		var tint: Color = Color("#ff9d4e")
		if id in ["eos_041","eos_149","eos_223","nova_bolt"]:tint=Color("#ffdc9a")
		elif id in ["eos_519","eos_524","eos_047"]:tint=Color("#ff7638")
		for value_at in event.get("centers",[]):
			if not value_at is Vector3:continue
			var at: Vector3 = value_at
			var candidate: Dictionary = {"at":at,"energy":energy,"range":profile.y,"height":profile.z,"tint":tint}
			_offer_woods_light(sites,candidate)
	# A travelling flame illuminates the scenery even if the eventual attack
	# misses. It cannot create a confirmed impact light or ground reaction.
	if biome==0:
		for burst in casts:
			if not burst is Dictionary or bool(burst.get("mesh_impact_only",false)):continue
			var id: String = str(burst.get("id",""))
			if not WOODS_FIRE_LIGHT_PROFILES.has(id):continue
			var duration: float = float(burst.get("duration",0.0))
			var age: float = float(burst.get("age",0.0))
			var path: Array = burst.get("points",[])
			if duration<=0.0 or age<=0.0 or path.size()<2:continue
			var peak: float = clampf(float(burst.get("profile",{}).get("impact",0.55)),0.01,0.98)
			var phase: float = float(burst.get("mesh_visual_phase",age/duration))
			if phase>=peak or phase<=0.0:continue
			var progress: float = phase/peak
			var profile: Vector3 = WOODS_FIRE_LIGHT_PROFILES[id]
			var envelope: float = smoothstep(0.0,0.12,progress)*(1.0-smoothstep(0.76,1.0,progress))
			var energy: float = profile.x*0.48*envelope*(0.94+0.06*sin(age*44.0))
			if energy<=0.01:continue
			var tint: Color = Color("#ff9d4e")
			if id in ["eos_041","eos_149","eos_223","nova_bolt"]:tint=Color("#ffdc9a")
			var head: Vector3 = _point(path,progress)
			var radius: float = profile.y*0.78
			if id in ["eos_272","eos_041","eos_519","alt_nova_wisp","lib_fire_3","eos_223"]:
				head=path[0]
				radius*=0.65+0.35*progress
				if id=="eos_223":head+=Vector3.UP*(0.15+progress*0.85)
			_offer_woods_light(sites,{"at":head,"energy":energy,"range":radius,"height":0.0,"tint":tint})
			if id in ["eos_053","lib_fire_2"] and progress>0.32:
				var mid: Vector3 = _point(path,progress*0.45)
				_offer_woods_light(sites,{"at":mid,"energy":energy*0.65,"range":radius*0.80,"height":0.0,"tint":tint})
	for i in range(woods_fire_lights.size()):
		var light: OmniLight3D = woods_fire_lights[i]
		if i>=sites.size():
			light.light_energy=0.0
			light.hide()
			continue
		var site: Dictionary = sites[i]
		light.position=Vector3(site.at)+Vector3.UP*float(site.height)
		light.omni_range=float(site.range)
		light.light_color=site.tint
		light.light_energy=float(site.energy)
		light.show()
	return sites.size()

func _offer_woods_light(sites: Array[Dictionary], candidate: Dictionary) -> void:
	var energy: float = float(candidate.energy)
	var at: Vector3 = candidate.at
	for i in range(sites.size()):
		var old_at: Vector3 = sites[i].at
		if old_at.distance_squared_to(at)<0.36:
			if energy>float(sites[i].energy):sites[i]=candidate
			return
	if sites.size()<WOODS_FIRE_LIGHT_CAP:
		sites.append(candidate)
		return
	var weakest: int = 0
	for i in range(1,sites.size()):
		if float(sites[i].energy)<float(sites[weakest].energy):weakest=i
	if energy>float(sites[weakest].energy):sites[weakest]=candidate

func render_casts(casts: Array, world_reactions: Array = [], biome: int = -1) -> Dictionary:
	_ensure_renderers()
	var camera: Camera3D=get_viewport().get_camera_3d() if is_inside_tree() else null
	icon_camera_valid=is_instance_valid(camera)
	if icon_camera_valid:icon_camera_position=to_local(camera.global_position)
	frame_vertex_count = 0
	var grouped: Dictionary = {}
	for family in FAMILY_ORDER:
		grouped[family] = []
	var dropped: int = 0
	var visual_inputs: Array=impact_visuals.duplicate()
	visual_inputs.append_array(casts)
	for value in visual_inputs:
		if not value is Dictionary:
			continue
		var age: float = float(value.get("age", 0.0))
		var duration: float = float(value.get("duration", 0.0))
		var points: Array = value.get("points", [])
		if age < 0.0 or (age==0.0 and not bool(value.get("mesh_impact_only",false))) or duration <= 0.0 or age >= duration or points.size() < 2:
			continue
		var family: String = family_for_move(str(value.get("id", "")))
		if family.is_empty():
			continue
		if grouped[family].size() >= MAX_CASTS_PER_FAMILY:
			dropped += 1
			continue
		grouped[family].append(value)
	var nonempty_families: int=0
	for family in FAMILY_ORDER:
		if not grouped[family].is_empty():nonempty_families+=1
	var world_reserve: int = 0 if world_reactions.is_empty() else MAX_WORLD_REACTION_VERTICES
	var family_budget: int=mini(MAX_VERTICES_PER_FAMILY,(MAX_VERTICES_PER_FRAME-world_reserve)/maxi(1,nonempty_families))
	var count: int = 0
	var impacts: int = 0
	var surfaces: int = 0
	var max_family: int = 0
	for family in FAMILY_ORDER:
		var mesh: ArrayMesh = render_meshes[family]
		var node: MeshInstance3D = render_nodes[family]
		mesh.clear_surfaces()
		node.hide()
		vertices.clear(); normals.clear(); colors.clear(); uvs.clear(); phases.clear()
		active_vertex_count = 0
		var entries: Array = grouped[family]
		if entries.is_empty():
			continue
		active_quality_scale = clampf(sqrt(float(family_budget)/float(MAX_VERTICES_PER_FAMILY)) / sqrt(float(entries.size())), 0.25, 1.0)
		var per_cast: int = family_budget / entries.size()
		for burst in entries:
			cast_limit = active_vertex_count + per_cast
			cast_phase = float(burst.age) / float(burst.duration)
			cast_layer = 1.0
			var impact: float = clampf(float(burst.get("profile", {}).get("impact", 0.55)), 0.01, 0.98)
			var targets: Array = burst.get("confirmed_targets", [])
			if bool(burst.get("mesh_impact_only",false)):
				cast_phase=impact+(1.0-impact)*cast_phase
			elif uses_catalog(str(burst.id)) and burst.has("mesh_visual_phase"):
				cast_phase=float(burst.mesh_visual_phase)
				var wave_index: int=int(burst.get("impact_cursor",0))-1
				var wave_targets: Array=burst.get("mesh_wave_targets",[])
				targets=wave_targets[wave_index] if wave_index>=0 and wave_index<wave_targets.size() else []
			if cast_phase >= impact and not targets.is_empty() and not bool(burst.get("mesh_launch_only",false)):
				impacts += 1
			if str(burst.id) in Phenomena.IDS:
				phenomena_renderer.draw(self,burst,cast_phase,impact,targets)
			elif str(burst.id) in Sculpted.SCULPTED_IDS:
				sculpted_renderer.draw(self,burst,cast_phase,impact,targets)
			else:
				match str(burst.id):
					"eos_053": _fire(burst.points, cast_phase, impact, targets)
					"eos_308": _water(burst.points, cast_phase, impact, targets)
					"eos_129": _electric(burst.points, cast_phase, impact, targets)
					"eos_182": _vine(burst.points, cast_phase, impact, targets)
					"eos_028": _rock(burst.points, cast_phase, impact, targets)
					"eos_234": _psychic(burst.points, cast_phase, impact, targets)
					_: catalog_renderer.draw(self,burst,cast_phase,impact,targets)
			Accents.draw(self,burst,cast_phase,impact,targets)
			count += 1
		# Buffer first: malformed paths and expired casts never open empty surfaces.
		if vertices.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = phases
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, render_materials[family])
		node.show()
		frame_vertex_count += vertices.size()
		max_family = maxi(max_family, vertices.size())
		surfaces += 1
	var woods_lights: int = _update_woods_fire_lights(world_reactions, grouped["fire"], biome)
	var world_vertices: int = _render_world_reactions(world_reactions)
	frame_vertex_count += world_vertices
	return {"cast_count":count, "family_count":surfaces, "surface_count":surfaces,
		"vertex_count":frame_vertex_count, "maximum_family_vertices":max_family,
		"confirmed_impacts":impacts, "dropped_casts":dropped, "world_reaction_vertices":world_vertices, "woods_fire_lights":woods_lights}

func _render_world_reactions(events: Array) -> int:
	if not is_instance_valid(world_reaction_mesh):
		return 0
	world_reaction_mesh.clear_surfaces()
	world_reaction_node.hide()
	if events.is_empty():
		return 0
	vertices.clear(); normals.clear(); colors.clear(); uvs.clear(); phases.clear()
	active_vertex_count = 0
	cast_limit = MAX_WORLD_REACTION_VERTICES
	active_quality_scale = 1.0
	cast_phase = 0.5
	cast_layer = 1.0
	for event in events:
		if active_vertex_count + 3 > cast_limit:
			break
		if not event is Dictionary:
			continue
		var family: String = str(event.get("family", ""))
		if not family in FAMILY_ORDER:
			continue
		var centers: Array = event.get("centers", [])
		var age: float = float(event.get("age", 0.0))
		var duration: float = float(event.get("duration", 0.0))
		if duration <= 0.0 or age < 0.0 or age >= duration:
			continue
		for index in range(centers.size()):
			if active_vertex_count + 3 > cast_limit:
				break
			var center_value: Variant = centers[index]
			if not center_value is Vector3:
				continue
			_draw_world_reaction_at(event, family, center_value, index)
	if vertices.is_empty():
		return 0
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = phases
	world_reaction_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	world_reaction_mesh.surface_set_material(0, world_reaction_material)
	world_reaction_node.show()
	return vertices.size()

func _draw_world_reaction_at(event: Dictionary, family: String, source: Vector3, ordinal: int) -> void:
	var phase: float = clampf(float(event.get("age", 0.0)) / maxf(0.001, float(event.get("duration", 0.48))), 0.0, 1.0)
	var fade: float = pow(1.0 - phase, 1.35)
	if fade <= 0.02:
		return
	var center: Vector3 = Vector3(source.x, 0.028, source.z)
	var seed_value: int = int(event.get("seed", 0)) + ordinal * 31
	var rotation: float = float(posmod(seed_value, 628)) * 0.01 + phase * 0.65
	var pulse: float = sin(phase * PI)
	var radius: float = 0.17 + pulse * 0.18 + float(posmod(seed_value, 7)) * 0.006
	var color: Color = _world_reaction_color(family, int(event.get("biome", 0)))
	color.a = fade * 0.72
	match family:
		"fire":
			if int(event.get("biome",0))==0 and WOODS_FIRE_LIGHT_PROFILES.has(str(event.get("move_id",""))):
				_draw_woods_fire_debris(event,center,phase,rotation)
			else:
				_world_ring(center, radius, 0.045, color, rotation + 0.12, PI * 1.45, 5)
				for i in range(2):
					_world_spike(center, rotation + float(i) * PI + pulse * 0.35, radius * 0.82, 0.045, 0.08 + pulse * 0.06, _world_alpha(color, 0.72))
		"water":
			_world_ring(center, radius, 0.025, color, rotation, TAU, 5)
			_world_ring(center, radius * 0.55, 0.018, _world_alpha(color, 0.52), rotation + 0.4, PI * 1.2, 4)
		"electric":
			for i in range(3):
				_world_lightning(center, rotation + float(i) * TAU / 3.0, radius * 1.05, 0.022, color)
		"ice":
			_world_ring(center, radius * 0.72, 0.022, color, rotation, PI * 1.55, 5)
			for i in range(3):
				_world_spike(center, rotation + float(i) * TAU / 3.0, radius, 0.052, 0.10, _world_alpha(color, 0.84))
		"rock", "ground":
			_world_ring(center, radius * 0.65, 0.045, color, rotation + 0.2, PI * 1.4, 4)
			for i in range(3):
				_world_ribbon(center, center + Vector3(cos(rotation + float(i) * TAU / 3.0), 0.0, sin(rotation + float(i) * TAU / 3.0)) * radius, 0.018, _world_alpha(color, 0.82))
		"grass", "bug":
			_world_ring(center, radius * 0.55, 0.018, _world_alpha(color, 0.5), rotation, PI * 1.3, 4)
			for i in range(3):
				_world_spike(center, rotation + float(i) * TAU / 3.0, radius, 0.05, 0.045, color)
		"flying":
			_world_ring(center, radius, 0.035, color, rotation, PI * 1.65, 6)
			_world_ribbon(center + Vector3(-radius * 0.55, 0.015, radius * 0.25), center + Vector3(radius * 0.55, 0.015, -radius * 0.25), 0.018, _world_alpha(color, 0.65))
		"poison":
			_world_ring(center, radius * 0.75, 0.024, color, rotation, TAU, 5)
			_world_spike(center, rotation + 0.7, radius * 0.68, 0.035, 0.16, _world_alpha(color, 0.66))
		"psychic":
			_world_ring(center, radius, 0.022, color, rotation, PI * 1.2, 5)
			_world_ring(center + Vector3(0.0, 0.006, 0.0), radius * 0.56, 0.018, _world_alpha(color, 0.62), -rotation, PI * 1.4, 4)
		"ghost", "dark":
			_world_ring(center, radius * 0.8, 0.03, color, rotation, PI * 1.3, 5)
			_world_spike(center, rotation + PI * 0.5, radius, 0.04, 0.14, _world_alpha(color, 0.64))
		"dragon":
			_world_ring(center, radius * 0.75, 0.035, color, rotation, PI * 1.6, 5)
			for i in range(2):
				_world_spike(center, rotation + float(i) * PI, radius, 0.055, 0.12, _world_alpha(color, 0.82))
		"steel":
			_world_ring(center, radius * 0.68, 0.04, color, rotation, PI * 1.45, 4)
			_world_ribbon(center + Vector3(-radius * 0.5, 0.018, 0.0), center + Vector3(radius * 0.5, 0.018, 0.0), 0.025, _world_alpha(color, 0.78))
		"fairy":
			_world_ring(center, radius * 0.8, 0.018, color, rotation, TAU, 5)
			for i in range(3):
				_world_spike(center, rotation + float(i) * TAU / 3.0, radius * 0.86, 0.045, 0.08, _world_alpha(color, 0.7))
		"fighting":
			_world_ring(center, radius * 0.72, 0.04, color, rotation, PI * 1.5, 4)
			for i in range(4):
				_world_spike(center, rotation + float(i) * PI / 2.0, radius, 0.036, 0.055, color)
		_:
			_world_ring(center, radius, 0.025, color, rotation, PI * 1.6, 5)
			_world_ribbon(center + Vector3(-radius * 0.45, 0.012, -radius * 0.45), center + Vector3(radius * 0.45, 0.012, radius * 0.45), 0.022, _world_alpha(color, 0.62))
	_world_biome_echo(center, radius, rotation, int(event.get("biome", 0)), color)

# Short-lived ground embers, lifted woodland litter and drifting hot ash.
# The mesh is strictly cosmetic; no persistent scorch decals or false terrain damage.
func _draw_woods_fire_debris(event: Dictionary, center: Vector3, phase: float, rotation: float) -> void:
	var id: String = str(event.get("move_id",""))
	var profile: Vector3 = WOODS_FIRE_LIGHT_PROFILES[id]
	var fade: float = 1.0-smoothstep(0.28,1.0,phase)
	if id=="eos_047" or id=="eos_223":
		# Status ceremonies do not scatter debris like a damaging explosion.
		var tint: Color = Color(1.0,0.78,0.36,fade*0.60)
		_world_ring(center,0.18+phase*0.30,0.024,tint,rotation,TAU,10)
		return
	var extent: float = clampf(profile.y*0.21,0.20,0.70)
	var hot: Color = Color(1.0,0.53,0.15,fade*0.83)
	var ash: Color = Color(0.48,0.36,0.24,fade*0.52)
	var leaf: Color = Color(0.54,0.48,0.23,fade*0.68)
	var count: int = 3 if profile.x<0.85 else 6
	for i in range(count):
		var a: float = rotation+float(i)*TAU/float(count)
		var radial: Vector3 = Vector3(cos(a),0,sin(a))
		var side: Vector3 = Vector3(-sin(a),0,cos(a))
		var drift: float = (0.13+phase*extent)*(0.70+float(i%3)*0.19)
		var height: float = sin(phase*PI)*(0.09+profile.x*0.13+float(i%2)*0.08)
		var p: Vector3 = center+radial*drift+Vector3.UP*height
		_world_ribbon(p,p+radial*0.075+Vector3.UP*0.035,0.012,hot)
		var q: Vector3 = center+radial*(drift+0.12)+Vector3.UP*(height*0.8)
		# Two facing triangles form a folded, tumbling leaf-shaped piece of litter.
		_tri(q-side*0.043,q+radial*0.08,q+Vector3.UP*0.034,leaf)
		_tri(q+Vector3.UP*0.034,q+radial*0.08,q+side*0.043,ash)
		if profile.x>=1.25:
			_world_ribbon(p+Vector3.UP*0.10,p+radial*0.055+Vector3.UP*0.19,0.010,_world_alpha(ash,0.65))

static func _world_reaction_color(family: String, biome: int) -> Color:
	var color: Color = Color("#f2d67a")
	match family:
		"fire": color = Color("#ff824d")
		"water": color = Color("#63d9ec")
		"electric": color = Color("#ffe879")
		"grass", "bug": color = Color("#83d67d")
		"rock", "ground": color = Color("#d09a67")
		"psychic": color = Color("#df91ec")
		"ice": color = Color("#a5edff")
		"poison": color = Color("#bf83e5")
		"flying": color = Color("#b4d8ee")
		"normal": color = Color("#eedbb5")
		"fighting": color = Color("#ffad72")
		"ghost": color = Color("#a99be8")
		"dragon": color = Color("#e58acc")
		"dark": color = Color("#9a91bd")
		"steel": color = Color("#c4d3df")
		"fairy": color = Color("#f5a8dc")
	match posmod(biome, 3):
		0: color = color.lerp(Color("#c5d995"), 0.12)
		1: color = color.lerp(Color("#6fe4e7"), 0.17)
		2: color = color.lerp(Color("#cab6ff"), 0.16)
	return color

func _world_alpha(color: Color, scale: float) -> Color:
	var result: Color = color
	result.a *= scale
	return result

func _world_ring(center: Vector3, radius: float, width: float, color: Color, start: float, sweep: float, segments: int) -> void:
	var steps: int = maxi(3, segments)
	for i in range(steps):
		var a: float = start + sweep * float(i) / float(steps)
		var b: float = start + sweep * float(i + 1) / float(steps)
		var outer_a: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * radius
		var inner_a: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * maxf(0.01, radius - width)
		var outer_b: Vector3 = center + Vector3(cos(b), 0.0, sin(b)) * radius
		var inner_b: Vector3 = center + Vector3(cos(b), 0.0, sin(b)) * maxf(0.01, radius - width)
		_quad(outer_a, inner_a, inner_b, outer_b, color)

func _world_ribbon(start: Vector3, finish: Vector3, width: float, color: Color) -> void:
	var direction: Vector3 = finish - start
	if direction.length_squared() < 0.0001:
		return
	var side: Vector3 = Vector3(-direction.z, 0.0, direction.x).normalized() * width
	_quad(start - side, start + side, finish + side, finish - side, color)

func _world_spike(center: Vector3, angle: float, length: float, width: float, height: float, color: Color) -> void:
	var direction: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
	var side: Vector3 = Vector3(-direction.z, 0.0, direction.x) * width
	var base: Vector3 = center + direction * (length * 0.38)
	var tip: Vector3 = center + direction * length + Vector3.UP * height
	_tri(base - side, base + side, tip, color)
	var inner_tip: Vector3 = center + direction * (length * 0.74) + Vector3.UP * (height * 0.42)
	_tri(base + side, base - side, inner_tip, _world_alpha(color, 0.48))

func _world_lightning(center: Vector3, angle: float, length: float, width: float, color: Color) -> void:
	var direction: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
	var side: Vector3 = Vector3(-direction.z, 0.0, direction.x)
	var start: Vector3 = center + direction * (length * 0.12)
	var bend: Vector3 = center + direction * (length * 0.56) + side * (length * 0.16)
	var finish: Vector3 = center + direction * length
	_world_ribbon(start, bend, width, color)
	_world_ribbon(bend, finish, width * 0.62, _world_alpha(color, 0.7))

func _world_biome_echo(center: Vector3, radius: float, rotation: float, biome: int, color: Color) -> void:
	match posmod(biome, 3):
		0:
			_world_spike(center + Vector3(cos(rotation), 0.012, sin(rotation)) * radius * 0.4, rotation + 0.9, radius * 0.44, 0.032, 0.035, _world_alpha(color, 0.48))
			_world_spike(center + Vector3(cos(rotation + 2.0), 0.012, sin(rotation + 2.0)) * radius * 0.4, rotation + 2.9, radius * 0.38, 0.028, 0.028, _world_alpha(color, 0.42))
		1:
			_world_ring(center, radius * 1.12, 0.014, _world_alpha(Color("#87eff2"), color.a * 0.34), rotation + 0.3, PI * 1.1, 3)
		2:
			_world_spike(center, rotation + PI * 0.5, radius * 0.48, 0.018, 0.14, _world_alpha(Color("#ffe6a6"), color.a * 0.56))
			_world_spike(center, rotation + PI * 1.5, radius * 0.36, 0.016, 0.10, _world_alpha(Color("#d8c6ff"), color.a * 0.52))

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color, uv_a: Vector2 = Vector2.ZERO, uv_b: Vector2 = Vector2.RIGHT, uv_c: Vector2 = Vector2.ONE) -> void:
	if color.a <= 0.002 or active_vertex_count + 3 > cast_limit:
		return
	var normal: Vector3 = (b-a).cross(c-a).normalized()
	if normal.length_squared() < 0.001:
		return
	vertices.append_array(PackedVector3Array([a,b,c]))
	normals.append_array(PackedVector3Array([normal,normal,normal]))
	colors.append_array(PackedColorArray([color,color,color]))
	uvs.append_array(PackedVector2Array([uv_a,uv_b,uv_c]))
	var phase := Vector2(cast_phase, cast_layer)
	phases.append_array(PackedVector2Array([phase,phase,phase]))
	active_vertex_count += 3

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, u0: float = 0.0, u1: float = 1.0) -> void:
	_tri(a,b,c,color,Vector2(u0,0),Vector2(u0,1),Vector2(u1,1))
	_tri(a,c,d,color,Vector2(u0,0),Vector2(u1,1),Vector2(u1,0))

func _smooth_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, color: Color, u0: float = 0.0, u1: float = 1.0) -> void:
	var before: int=normals.size()
	_tri(a,b,c,color,Vector2(u0,0),Vector2(u0,1),Vector2(u1,1))
	if normals.size()==before+3:
		normals[before]=na;normals[before+1]=nb;normals[before+2]=nc
	before=normals.size()
	_tri(a,c,d,color,Vector2(u0,0),Vector2(u1,1),Vector2(u1,0))
	if normals.size()==before+3:
		normals[before]=na;normals[before+1]=nc;normals[before+2]=nd

func _fade(color: Color, alpha: float) -> Color:
	color.a *= clampf(alpha,0.0,1.0)
	return color

func _noise(seed_value: float) -> float:
	return fposmod(sin(seed_value * 127.1 + 311.7) * 43758.5453, 1.0)

func _point(points: Array, f: float) -> Vector3:
	var scaled: float = clampf(f,0.0,1.0) * float(points.size()-1)
	var index: int = mini(floori(scaled),points.size()-2)
	return Vector3(points[index]).lerp(points[index+1],scaled-float(index))

func _axis(points: Array) -> Vector3:
	var axis: Vector3 = Vector3(points[-1])-Vector3(points[0])
	return axis.normalized() if axis.length_squared()>0.0001 else Vector3.FORWARD

func _side(axis: Vector3) -> Vector3:
	var side: Vector3 = axis.cross(Vector3.UP)
	return side.normalized() if side.length_squared()>0.0001 else Vector3.RIGHT

# Keep sculpted contact symbols readable at oblique tactical camera angles.
# Only the mesh's presentation normal changes; its path and aim remain intact.
func readable_axis(center: Vector3, travel_axis: Vector3) -> Vector3:
	var toward_view: Vector3=(icon_camera_position-center).normalized() if icon_camera_valid else Vector3(0,0.25,1).normalized()
	var normal: Vector3=toward_view*0.78+travel_axis*0.22
	return normal.normalized() if normal.length_squared()>0.001 else toward_view

func _travel(t: float, impact: float) -> float:
	return clampf(t / impact,0.0,1.0)

func _after(t: float, impact: float) -> float:
	return clampf((t-impact)/(1.0-impact),0.0,1.0)

func _tail(t: float, impact: float) -> float:
	return 1.0-smoothstep(impact, minf(1.0,impact+0.24),t)

# Curved, tapered flame meshes rather than a continuous beam with nested colours.
func _flame(base: Vector3, axis: Vector3, height: float, radius: float, seed_value: float, alpha: float) -> void:
	var sides: int = 8 if active_quality_scale>0.6 else 5
	var rings: int = 7 if active_quality_scale>0.6 else 4
	var side: Vector3 = _side(axis)
	var up: Vector3 = axis.cross(side).normalized()
	var previous: Array[Vector3] = []
	var previous_center:=base
	for ring in range(rings+1):
		var f: float = float(ring)/float(rings)
		var twist: float = seed_value+cast_phase*15.0+f*5.0
		var center: Vector3 = base+axis*height*f+Vector3.UP*height*f*f*0.22
		center += side*sin(twist)*radius*f*0.7 + up*cos(twist*1.7)*radius*f*0.35
		var r: float = radius * pow(maxf(0.0,1.0-f),0.65) * (0.75+0.25*sin(f*PI))
		var current: Array[Vector3] = []
		for j in range(sides):
			var a: float = TAU*float(j)/float(sides)+seed_value+f*1.7
			current.append(center+(side*cos(a)+up*sin(a))*r)
		if not previous.is_empty():
			var color: Color = Color("#ff6a18").lerp(Color("#fbc34c"),clampf(f*1.8,0.0,1.0))
			color = color.lerp(Color("#ff350b"),smoothstep(0.55,1.0,f)*0.8)
			for j in range(sides):
				_smooth_quad(previous[j],previous[(j+1)%sides],current[(j+1)%sides],current[j],(previous[j]-previous_center).normalized(),(previous[(j+1)%sides]-previous_center).normalized(),(current[(j+1)%sides]-center).normalized() if r>0.001 else axis,(current[j]-center).normalized() if r>0.001 else axis,_fade(color,alpha*0.92),f-1.0/float(rings),f)
		previous=current
		previous_center=center

# Smooth ellipsoids for droplets, smoke and lenses; rocks have a separate fractured mesh.
func _globe(center: Vector3, size: Vector3, color: Color, seed_value: float = 0.0, detail: int = 8, orientation: Basis = Basis.IDENTITY) -> void:
	var sides: int = maxi(5,roundi(float(detail)*active_quality_scale))
	var rings: int = 6 if detail>=10 else 4
	var safe_size:=Vector3(maxf(size.x,0.001),maxf(size.y,0.001),maxf(size.z,0.001))
	for y in range(rings):
		var p0: float = PI*float(y)/float(rings)
		var p1: float = PI*float(y+1)/float(rings)
		for j in range(sides):
			var a: float = TAU*float(j)/float(sides)+seed_value
			var b: float = TAU*float(j+1)/float(sides)+seed_value
			var u0:=Vector3(sin(p0)*cos(a),cos(p0),sin(p0)*sin(a))
			var u1:=Vector3(sin(p0)*cos(b),cos(p0),sin(p0)*sin(b))
			var u2:=Vector3(sin(p1)*cos(b),cos(p1),sin(p1)*sin(b))
			var u3:=Vector3(sin(p1)*cos(a),cos(p1),sin(p1)*sin(a))
			# Inverse transpose normals keep anisotropic droplets/lenses glossy.
			_smooth_quad(center+orientation*(u0*size),center+orientation*(u1*size),center+orientation*(u2*size),center+orientation*(u3*size),(orientation*(u0/safe_size)).normalized(),(orientation*(u1/safe_size)).normalized(),(orientation*(u2/safe_size)).normalized(),(orientation*(u3/safe_size)).normalized(),color,float(y)/float(rings),float(y+1)/float(rings))

func _tube(path: Array[Vector3], radius: float, color: Color, taper: bool = false, sides: int = 6) -> void:
	if path.size()<2:
		return
	var previous: Array[Vector3] = []
	for i in range(path.size()):
		var axis: Vector3 = (path[mini(i+1,path.size()-1)]-path[maxi(0,i-1)]).normalized()
		if axis.length_squared()<0.001:
			axis=Vector3.UP
		var side: Vector3 = _side(axis)
		var up: Vector3 = axis.cross(side).normalized()
		var f: float = float(i)/float(path.size()-1)
		var r: float = radius*(1.0-f*0.94 if taper else 0.9+0.1*sin(f*TAU*3.0-cast_phase*30.0))
		var current: Array[Vector3] = []
		for j in range(sides):
			var angle: float = TAU*float(j)/float(sides)
			current.append(path[i]+(side*cos(angle)+up*sin(angle))*r)
		if not previous.is_empty():
			for j in range(sides):
				_smooth_quad(previous[j],previous[(j+1)%sides],current[(j+1)%sides],current[j],(previous[j]-path[i-1]).normalized(),(previous[(j+1)%sides]-path[i-1]).normalized(),(current[(j+1)%sides]-path[i]).normalized(),(current[j]-path[i]).normalized(),color,f-1.0/float(path.size()-1),f)
		previous=current

func _arc(center: Vector3, radius: float, width: float, normal: Vector3, start: float, sweep: float, color: Color, segments: int = 24) -> void:
	var side: Vector3 = _side(normal)
	var up: Vector3 = normal.cross(side).normalized()
	var steps: int = maxi(5,roundi(float(segments)*active_quality_scale))
	for i in range(steps):
		var a: float = start+sweep*float(i)/float(steps)
		var b: float = start+sweep*float(i+1)/float(steps)
		var ra: Vector3 = side*cos(a)+up*sin(a)
		var rb: Vector3 = side*cos(b)+up*sin(b)
		var fade: float = sin(PI*(float(i)+0.5)/float(steps))
		_quad(center+ra*radius,center+ra*(radius-width*fade),center+rb*(radius-width*fade),center+rb*radius,color)

func _soft_disc(center: Vector3, radius: float, color: Color) -> void:
	var segments: int=maxi(8,roundi(20.0*active_quality_scale))
	for i in range(segments):
		var a: float=TAU*float(i)/float(segments)
		var b: float=TAU*float(i+1)/float(segments)
		var before: int=colors.size()
		_tri(center,center+Vector3(cos(a),0,sin(a))*radius,center+Vector3(cos(b),0,sin(b))*radius,color)
		if colors.size()==before+3:
			colors[before+1]=_fade(color,0.0)
			colors[before+2]=_fade(color,0.0)

func _thought_glint(center: Vector3, radius: float, angle: float, alpha: float) -> void:
	var up: Vector3=Vector3.UP.rotated(Vector3.FORWARD,angle)*radius
	var right: Vector3=Vector3.RIGHT.rotated(Vector3.FORWARD,angle)*radius*0.35
	var front: Vector3=center+Vector3.FORWARD*radius*0.2
	_tri(front,center+up,center+right,_fade(Color("#f7edff"),alpha))
	_tri(front,center+right,center-up,_fade(Color("#a4dbf4"),alpha))
	_tri(front,center-up,center-right,_fade(Color("#c4a0ff"),alpha))
	_tri(front,center-right,center+up,_fade(Color("#e2baff"),alpha))

func _fire(points: Array, t: float, impact: float, targets: Array) -> void:
	var head: float = _travel(t,impact)
	var fade: float = _tail(t,impact)
	var axis: Vector3 = _axis(points)
	var side: Vector3 = _side(axis)
	var tongues: int = maxi(3,roundi(7.0*active_quality_scale))
	# Rolling 3D billows are separate from the thinner curling flame tips.
	cast_layer=0.5
	for i in range(tongues):
		var f: float=head*(float(i)+0.5)/float(tongues)
		var radius: float=0.16+f*0.21
		var center: Vector3=_point(points,f)+Vector3.UP*(0.03+sin(t*18.0+float(i))*0.06)
		_globe(center,Vector3.ONE*radius,_fade(Color("#ff9a28"),fade*0.72),float(i)+t*3.0,8)
	cast_layer=1.0
	for i in range(tongues):
		var f: float = head*(float(i)+0.5)/float(tongues)
		var pulse: float = 0.5+0.5*sin(t*TAU*2.6+float(i)*2.17)
		var center: Vector3 = _point(points,f)+side*sin(float(i)*2.4+t*12.0)*0.10
		var radius: float = 0.15+f*0.16+pulse*0.06
		_flame(center-axis*0.12,(axis+Vector3.UP*(0.12+pulse*0.4)).normalized(),0.55+pulse*0.42,radius,float(i)*1.7,fade)
	# A short white-hot ignition core stays at the nozzle, inside the orange plume.
	cast_layer=1.25
	_flame(Vector3(points[0])+axis*0.08,axis,0.34+0.08*sin(t*18.0),0.105,1.7,fade*0.9)
	# A small refractive envelope follows the hot head, using existing scene colour.
	cast_layer=0.0
	_globe(_point(points,head)+Vector3.UP*0.16,Vector3(0.35,0.50,0.35),_fade(Color.WHITE,fade*0.24),0.0,8)
	# Ember streaks lift independently of the continuous hot gas.
	cast_layer=2.0
	for i in range(10):
		var f: float = fposmod(float(i)*0.173+t*1.7,1.0)*head
		var p: Vector3 = _point(points,f)+side*sin(float(i)*6.7)*0.3+Vector3.UP*(0.1+_noise(float(i))*0.5)*f
		_tube([p-axis*0.10-Vector3.UP*0.04,p],0.012,_fade(Color("#ffc85b"),fade),true,3)
	if t>=impact:
		var age: float = _after(t,impact)
		cast_layer=1.0
		for value in targets.slice(0,3):
			var target: Vector3=value
			for i in range(4):
				var angle: float=TAU*float(i)/4.0
				var offset:=Vector3(cos(angle),0,sin(angle))*0.26
				_flame(target+offset,Vector3.UP+offset*0.5,0.70+sin(age*PI)*0.45,0.20,float(i)+age*4.0,1.0-age)
			cast_layer=2.0
			for i in range(6):
				var a: float=float(i)*TAU/6.0+age*2.0
				var p: Vector3=target+Vector3(cos(a),0.25+age*0.85,sin(a))*(0.20+age*0.6)
				_tube([p-Vector3.UP*0.10,p],0.012,_fade(Color("#ffd682"),1.0-age),true,3)
			for i in range(3):
				_globe(target+Vector3(sin(float(i)*2.3)*0.25,0.65+age*0.75,cos(float(i))*0.2),Vector3.ONE*(0.18+age*0.25),_fade(Color("#4c3d41"),(1.0-age)*0.28),float(i),6)

func _water(points: Array, t: float, impact: float, targets: Array) -> void:
	var head: float=_travel(t,impact)
	var fade: float=_tail(t,impact)
	var axis: Vector3=_axis(points)
	var side: Vector3=_side(axis)
	var up: Vector3=axis.cross(side).normalized()
	var path: Array[Vector3]=[]
	var steps: int=maxi(5,roundi(20.0*active_quality_scale))
	for i in range(steps+1):
		var f: float=head*float(i)/float(steps)
		path.append(_point(points,f)+up*sin(f*13.0-t*21.0)*0.035+side*cos(f*12.0-t*23.0)*0.035)
	_tube(path,0.16,_fade(Color("#148fc2"),fade),false,10)
	cast_layer=2.0
	# Narrow rotating surface crests; the shaded body stays visibly liquid and dark.
	for strand in range(3):
		var crest: Array[Vector3]=[]
		for i in range(steps+1):
			var f: float=float(i)/float(steps)
			var a: float=f*TAU*1.4-t*26.0+float(strand)*TAU/3.0
			crest.append(path[i]+(side*cos(a)+up*sin(a))*0.162)
		_tube(crest,0.013,_fade(Color("#c4ffff"),fade*0.85),false,3)
	cast_layer=1.0
	if t>=impact:
		var age: float=_after(t,impact)
		for value in targets.slice(0,3):
			var target: Vector3=value
			var center:=Vector3(target.x,0.13,target.z)
			var radius: float=0.25+age*0.95
			var height: float=sin((0.12+age*0.88)*PI)*0.85
			for i in range(16):
				var a: float=TAU*float(i)/16.0
				var b: float=TAU*float(i+1)/16.0
				var ra:=Vector3(cos(a),0,sin(a))
				var rb:=Vector3(cos(b),0,sin(b))
				var rim_a:=center+ra*radius+Vector3.UP*height*(0.55+0.45*absf(sin(a*5.0)))
				var rim_b:=center+rb*radius+Vector3.UP*height*(0.55+0.45*absf(sin(b*5.0)))
				_smooth_quad(center+ra*radius*0.55,center+rb*radius*0.55,rim_b,rim_a,(ra+Vector3.UP*0.2).normalized(),(rb+Vector3.UP*0.2).normalized(),(rb+Vector3.UP*0.5).normalized(),(ra+Vector3.UP*0.5).normalized(),_fade(Color("#39bfdf"),(1.0-age)*0.82))
				cast_layer=2.0
				_tube([rim_a,rim_b],0.018,_fade(Color("#e2ffff"),1.0-age),false,3)
				cast_layer=1.0
			for i in range(9):
				var angle: float=TAU*float(i)/9.0
				var drop: Vector3=target+Vector3(cos(angle),0,sin(angle))*(0.18+age*1.1)
				var lift: float=0.4+_noise(float(i))*0.65
				drop.y+=4.0*age*(1.0-age)*lift-age*0.25
				var velocity:=Vector3(cos(angle)*1.1,4.0*(1.0-2.0*age)*lift-0.25,sin(angle)*1.1)
				var tilt:=Basis(Quaternion(Vector3.UP,velocity.normalized()))
				_globe(drop,Vector3(0.035,0.09,0.035)*(1.0-age*0.6),_fade(Color("#a0f7ff"),1.0-age),angle,8,tilt)
			cast_layer=2.0
			_arc(center,0.25+age*1.2,0.035,Vector3.UP,0,TAU,_fade(Color("#b4faff"),(1.0-age)*0.6))
			cast_layer=1.0

func _bolt(start: Vector3, finish: Vector3, seed_value: float, width: float, alpha: float, branches: int) -> void:
	var axis: Vector3=(finish-start).normalized()
	var side: Vector3=_side(axis)
	var up: Vector3=axis.cross(side).normalized()
	var path: Array[Vector3]=[]
	var steps: int=9
	var phase: float=floorf(cast_phase*28.0)
	for i in range(steps+1):
		var f: float=float(i)/float(steps)
		var p: Vector3=start.lerp(finish,f)
		if i>0 and i<steps:
			p+=side*(_noise(seed_value+float(i)*9.1+phase)-0.5)*0.62
			p+=up*(_noise(seed_value+float(i)*17.4-phase)-0.5)*0.40
		path.append(p)
	# Wide low-opacity corona surrounds a solid bright filament.
	_tube(path,width*5.0,_fade(Color("#624dff"),alpha*0.16),false,3)
	_tube(path,width,_fade(Color("#fff8c7"),alpha),false,4)
	for i in range(branches):
		var origin: Vector3=path[2+i*2]
		var end: Vector3=origin+side*(_noise(seed_value+float(i)*4.1+phase)-0.5)*1.3+Vector3.DOWN*0.3
		_tube([origin,origin.lerp(end,0.6)+up*0.14,end],width*0.42,_fade(Color("#9beaff"),alpha*0.9),true,3)

		var fork_origin: Vector3=origin.lerp(end,0.6)+up*0.14
		var fork_end: Vector3=fork_origin+Vector3.DOWN*0.22+side*0.26
		_tube([fork_origin,fork_origin.lerp(fork_end,0.55)+up*0.07,fork_end],width*0.24,_fade(Color("#c1eaff"),alpha*0.7),true,3)

func _electric(points: Array, t: float, impact: float, targets: Array) -> void:
	var source: Vector3=points[0]
	var charge: float=sin(minf(1.0,t/impact)*PI*0.8)
	# Ionised charge wraps the caster. Thunderbolt's confirmed strike descends vertically.
	for i in range(3):
		var angle: float=t*12.0+TAU*float(i)/3.0
		var a: Vector3=source+Vector3(cos(angle),0.3,sin(angle))*0.35
		var b: Vector3=source+Vector3(cos(angle+1.8),0.7,sin(angle+1.8))*0.4
		_bolt(a,b,float(i)*13.0,0.013,charge*_tail(t,impact),0)
	if t>=impact:
		var age: float=_after(t,impact)
		var flash: float=(1.0-age)*(0.65+0.35*absf(sin(age*PI*5.0)))
		for value in targets.slice(0,6):
			var target: Vector3=value
			_bolt(target+Vector3(0.12,2.65,0.0),target,17.0,0.055,flash,3)
			var return_stroke: float=sin(clampf((age-0.10)/0.40,0.0,1.0)*PI)*(1.0-age)
			if return_stroke>0.01:
				_bolt(target+Vector3(-0.28,2.2,0.18),target,61.0,0.022,return_stroke,1)
			for i in range(5):
				var a: float=float(i)*TAU/5.0
				var p: Vector3=target+Vector3(cos(a),0.25+age*0.65,sin(a))*(0.15+age*0.75)
				_tube([p-Vector3.UP*0.09,p],0.013,_fade(Color("#dffbff"),flash),true,3)
			for i in range(4):
				var angle: float=TAU*float(i)/4.0+0.32
				var ground:=Vector3(target.x,0.12,target.z)
				_bolt(target,ground+Vector3(cos(angle),0,sin(angle))*(0.45+age*0.55),float(i)*21.0,0.014,flash,0)
			cast_layer=2.0
			_globe(target,Vector3.ONE*(0.16+age*0.15),_fade(Color("#d8fbff"),flash*0.65),0.0,6)
			cast_layer=1.0

func _leaf(center: Vector3, axis: Vector3, length_value: float, width: float, spin: float, alpha: float) -> void:
	var side: Vector3=_side(axis).rotated(axis,spin)
	var up: Vector3=axis.cross(side).normalized()
	var back: Vector3=center-axis*length_value*0.4
	var tip: Vector3=center+axis*length_value*0.6+up*length_value*0.20
	var ridge: Vector3=center+up*width*0.32
	var shoulder: Vector3=center-axis*length_value*0.2+up*width*0.14
	var left: Vector3=center+side*width*0.5-up*width*0.07
	var right: Vector3=center-side*width*0.5-up*width*0.07
	_tri(back,back.lerp(left,0.6),shoulder,_fade(Color("#39724c"),alpha))
	_tri(back,shoulder,back.lerp(right,0.6),_fade(Color("#72bd55"),alpha))
	_tri(shoulder,back.lerp(left,0.6),left,_fade(Color("#63ad51"),alpha))
	_tri(shoulder,left,ridge,_fade(Color("#83c657"),alpha))
	_tri(shoulder,ridge,right,_fade(Color("#85c76b"),alpha))
	_tri(shoulder,right,back.lerp(right,0.6),_fade(Color("#4d9c57"),alpha))
	_tri(left,tip,ridge,_fade(Color("#9bd66c"),alpha))
	_tri(right,ridge,tip,_fade(Color("#c1e68b"),alpha))
	var previous_layer: float=cast_layer
	cast_layer=2.0
	_tube([back,shoulder,ridge,tip],0.007,_fade(Color("#d1ecad"),alpha),false,3)
	cast_layer=previous_layer

func _vine(points: Array, t: float, impact: float, targets: Array) -> void:
	var axis: Vector3=_axis(points)
	var side: Vector3=_side(axis)
	var head: float=_travel(t,impact)
	var retract: float=1.0-_after(t,impact)*0.72
	var fade: float=1.0-smoothstep(0.80,1.0,t)
	var steps: int=maxi(6,roundi(22.0*active_quality_scale))
	for strand in range(2):
		var path: Array[Vector3]=[]
		var handed: float=1.0 if strand==0 else -1.0
		for i in range(steps+1):
			var f: float=float(i)/float(steps)
			var along: float=f*head*retract
			var p: Vector3=_point(points,along)
			p+=side*sin(f*TAU*1.1-t*9.0+float(strand)*PI)*0.65*sin(f*PI)
			p+=Vector3.UP*(sin(f*PI)*0.55+sin(f*7.0-t*10.0)*0.12)*handed
			p.y=maxf(0.12,p.y)
			path.append(p)
		_tube(path,0.07,_fade(Color("#65b95d"),fade),true,6)
		cast_layer=2.0
		var ridge: Array[Vector3]=[]
		for p in path:ridge.append(p+Vector3.UP*0.045)
		_tube(ridge,0.012,_fade(Color("#c7ecad"),fade*0.9),true,3)
		cast_layer=1.0
		for i in range(2,steps,3):
			var a: Vector3=(path[mini(i+1,steps)]-path[i-1]).normalized()
			var thorn: Vector3=path[i]+side*handed*0.13+Vector3.UP*0.06
			_tri(path[i]-a*0.035,path[i]+a*0.035,thorn,_fade(Color("#b7d17e"),fade))
			_leaf(path[i],(a+side*handed*1.5+Vector3.UP*0.4).normalized(),0.36,0.18,float(i)*0.8+sin(t*12.0+float(i))*0.15,fade)
	if t>=impact:
		var age: float=_after(t,impact)
		for value in targets.slice(0,3):
			var target: Vector3=value
			cast_layer=2.0
			_arc(target,0.40+age*0.3,0.11,axis.rotated(side,0.5),-0.9+age*3.0,PI*1.25,_fade(Color("#bcf187"),1.0-age),18)
			cast_layer=1.0
			for i in range(7):
				var angle: float=float(i)*TAU/7.0+age*3.0
				var offset: Vector3=side*cos(angle)*(0.25+age*0.65)+Vector3.UP*sin(angle)*(0.25+age*0.45)
				_leaf(target+offset,Vector3(cos(angle),sin(angle),0.35).normalized(),0.25,0.13,angle+age*7.0,1.0-age)

func _boulder(center: Vector3, radius: float, spin: float, alpha: float) -> void:
	var sides: int=7
	var rows: Array[Array]=[]
	for y in range(3):
		var ring: Array[Vector3]=[]
		for i in range(sides):
			var a: float=TAU*(float(i)+float(y)*0.32)/float(sides)
			var r: float=radius*(0.60 if y!=1 else 1.0)*(0.8+_noise(float(i)*3.7+float(y))*0.35)
			var local:=Vector3(cos(a)*r,(float(y)-1.0)*radius*0.65,sin(a)*r)
			ring.append(center+local.rotated(Vector3(0.4,0.8,0.3).normalized(),spin))
		rows.append(ring)
	for y in range(2):
		for i in range(sides):
			var shade: Color=Color("#574c4d").lerp(Color("#b6a187"),_noise(float(i)*7.3+float(y)*13.0))
			_quad(rows[y][i],rows[y][(i+1)%sides],rows[y+1][(i+1)%sides],rows[y+1][i],_fade(shade,alpha))
	for i in range(sides):
		_tri(center+Vector3.UP.rotated(Vector3(0.4,0.8,0.3).normalized(),spin)*radius*0.8,rows[2][i],rows[2][(i+1)%sides],_fade(Color("#b6aa92"),alpha))
		_tri(center-Vector3.UP.rotated(Vector3(0.4,0.8,0.3).normalized(),spin)*radius*0.8,rows[0][(i+1)%sides],rows[0][i],_fade(Color("#5f5756"),alpha))

func _rock(points: Array, t: float, impact: float, targets: Array) -> void:
	var head: float=_travel(t,impact)
	var fade: float=_tail(t,impact)
	var center: Vector3=_point(points,head)+Vector3.UP*sin(head*PI)*0.9
	if t<impact or targets.is_empty():
		_boulder(center,0.36,t*10.0,fade)
	cast_layer=2.0
	_soft_disc(Vector3(center.x,0.065,center.z),0.30+maxf(0.0,center.y-0.58)*0.1,_fade(Color("#172026"),fade*0.22))
	cast_layer=2.0
	for i in range(4):
		var f: float=maxf(0.0,head-float(i+1)*0.10)
		var p: Vector3=_point(points,f)+Vector3.UP*sin(f*PI)*0.9
		_globe(p,Vector3.ONE*(0.09+float(i)*0.025),_fade(Color("#a2937c"),fade*(0.25-float(i)*0.04)),float(i),6)
	cast_layer=1.0
	if t>=impact:
		var age: float=_after(t,impact)
		for value in targets.slice(0,3):
			var target: Vector3=value
			var ground:=Vector3(target.x,0.07,target.z)
			for i in range(7):
				var angle: float=TAU*float(i)/7.0
				var radial:=Vector3(cos(angle),0,sin(angle))
				var end: Vector3=ground+radial*(0.35+age*0.75)
				var split: Vector3=ground+radial*(0.22+age*0.25)+Vector3(-sin(angle),0,cos(angle))*0.1
				_tube([ground,split,end],0.026*(1.0-age),_fade(Color("#322a32"),1.0-age),true,3)
				var branch_end: Vector3=split+radial*(0.12+age*0.2)+Vector3(-sin(angle),0,cos(angle))*0.14
				_tube([split,branch_end],0.012*(1.0-age),_fade(Color("#413936"),1.0-age),true,3)
				_boulder(end+Vector3.UP*sin(age*PI)*(0.20+_noise(float(i))*0.6),0.07+_noise(float(i))*0.08,age*9.0+angle,1.0-age)
			cast_layer=2.0
			for i in range(5):
				var angle: float=TAU*float(i)/5.0
				_globe(ground+Vector3(cos(angle),0.1+age*0.15,sin(angle))*(0.2+age*0.7),Vector3(0.3,0.16,0.3)*(0.5+age),_fade(Color("#b4a18b"),(1.0-age)*0.30),angle,6)
			cast_layer=1.0

func _psychic(points: Array, t: float, impact: float, targets: Array) -> void:
	var source: Vector3=points[0]
	var head: float=_travel(t,impact)
	var fade: float=_tail(t,impact)
	for i in range(2):
		_arc(source+Vector3.UP*0.15,0.26+head*0.12,0.025,Vector3(0.2,0.8,0.4).normalized(),t*7.0+float(i)*PI,PI*1.5,_fade(Color("#e2b5ff"),fade*0.7),16)
	# Cast wisps cross the distance; the lens only encloses genuinely affected targets.
	var path: Array[Vector3]=[]
	var axis: Vector3=_axis(points)
	var side: Vector3=_side(axis)
	for i in range(13):
		var f: float=head*float(i)/12.0
		path.append(_point(points,f)+Vector3.UP*sin(f*PI)*0.16+side*sin(f*9.0-t*12.0)*0.09)
	_tube(path,0.018,_fade(Color("#9d7aff"),fade*0.6),true,3)
	if t>=impact:
		var age: float=_after(t,impact)
		for value in targets.slice(0,3):
			var target: Vector3=value+Vector3.UP*0.12
			var radius: float=0.44+sin(age*PI)*0.16
			cast_layer=0.0
			_globe(target,Vector3(1.0,1.10+sin(age*TAU)*0.08,0.87)*radius,_fade(Color("#9d65f3"),(1.0-age)*0.78),t,12)
			cast_layer=1.0
			_arc(target,radius*0.75,0.02,Vector3(0.45,0.3,0.8).normalized(),-t*8.0,PI*1.5,_fade(Color("#eac2ff"),(1.0-age)*0.65),20)
			cast_layer=1.0
			for strand in range(2):
				var ribbon: Array[Vector3]=[]
				for i in range(22):
					var f: float=float(i)/21.0
					var a: float=f*TAU*1.35+t*9.0+float(strand)*PI
					ribbon.append(target+Vector3(cos(a)*radius,(f-0.5)*1.25,sin(a)*radius))
				_tube(ribbon,0.035,_fade(Color("#edd7ff") if strand==0 else Color("#97e8f0"),1.0-age),true,5)
			for i in range(6):
				var angle: float=TAU*float(i)/6.0-t*3.0
				var p: Vector3=target+Vector3(cos(angle),0.25*sin(angle*2.0),sin(angle))*(radius+0.22)
				var tangent:=Vector3(-sin(angle),0,cos(angle))*0.07
				_tube([p-tangent,p+Vector3.UP*0.08,p+tangent],0.012,_fade(Color("#c4a6ff"),1.0-age),false,3)
				_thought_glint(p+Vector3.UP*0.09,0.055+0.018*sin(age*10.0+float(i)),angle*0.3,1.0-age)
