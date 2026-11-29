extends SceneTree
const VFX=preload("res://combat_vfx_3d.gd")
const Rules=preload("res://dungeon_rules.gd")
const Dungeon=preload("res://dungeon_view.gd")
const DIRECTIONS: Array[Vector2i]=[Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]
func _initialize()->void:call_deferred("audit")
func fixture(view,id:String,direction:Vector2i,phase:float,hit:bool)->Dictionary:
	var profile: Dictionary=view.combat_profile(id)
	var duration: float=view.combat_style(id)[3]
	var target:=Vector3(direction.x*1.4,0.58,direction.y*1.4)
	return {"id":id,"duration":duration,"age":duration*phase,"profile":profile,"points":[Vector3(0,0.58,0),target],"confirmed_targets":[target] if hit else [],"results":{direction:{"damage":8 if hit else 0,"misses":0 if hit else 1}}}
func fingerprint(renderer,family:String)->String:
	var mesh: ArrayMesh=renderer.render_meshes[family]
	if mesh.get_surface_count()==0:return ""
	var arrays: Array=mesh.surface_get_arrays(0)
	var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(positions.to_byte_array())
	return context.finish().hex_encode()
func audit()->void:
	var view=Dungeon.new()
	var renderer=VFX.new();root.add_child(renderer)
	await process_frame
	var failures:Array[String]=[]
	var families:Dictionary={}
	var geometry:Dictionary={}
	var checks:int=0
	var peak_vertices:int=0
	var samples:int=0
	for id in VFX.MOVE_STYLE:
		var record: Dictionary=Rules.dev_move_record(id)
		var original: Dictionary=record.duplicate(true)
		var family: String=VFX.family_for_move(id)
		if family!=str(record.type):failures.append("catalog element mismatch: "+id)
		families[family]=true
		var peak: float=view.combat_profile(id).impact
		var seen: bool=false
		for direction in DIRECTIONS:
			for phase in [0.0,0.05,0.3,peak-0.001,peak,peak+0.05,0.85,0.999,1.0,1.2]:
				var cast: Dictionary=fixture(view,id,direction,phase,true)
				var before: Dictionary=cast.duplicate(true)
				var stats: Dictionary=renderer.render_casts([cast])
				samples+=1
				peak_vertices=maxi(peak_vertices,int(stats.vertex_count))
				if cast!=before:failures.append("cast snapshot mutated: "+id)
				if stats.vertex_count>VFX.MAX_VERTICES_PER_FRAME or stats.maximum_family_vertices>VFX.MAX_VERTICES_PER_FAMILY:failures.append("budget overflow: "+id)
				if phase<=0.0 or phase>=1.0:
					if stats.surface_count!=0:failures.append("terminal mesh visible: "+id)
				else:seen=seen or int(stats.vertex_count)>0
				var mesh: ArrayMesh=renderer.render_meshes[family]
				if mesh.get_surface_count()>0:
					var arrays: Array=mesh.surface_get_arrays(0)
					var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
					for attribute in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
						if arrays[attribute].size()!=positions.size():failures.append("incomplete vertex attributes: "+id)
					for p in positions:
						if not p.is_finite():failures.append("invalid vertex: "+id)
					for n in arrays[Mesh.ARRAY_NORMAL]:
						if not n.is_finite() or n.length_squared()<0.5:failures.append("invalid normal: "+id)
				checks+=1
		if not seen:failures.append("move never produced geometry: "+id)
		var hit: Dictionary=fixture(view,id,Vector2i.RIGHT,peak-0.001,true)
		var miss: Dictionary=fixture(view,id,Vector2i.RIGHT,peak-0.001,false)
		renderer.render_casts([hit]);var pre_hit: String=fingerprint(renderer,family)
		renderer.render_casts([miss])
		if pre_hit!=fingerprint(renderer,family):failures.append("early confirmed impact: "+id)
		hit.age=float(hit.duration)*(peak+0.05);miss.age=float(miss.duration)*(peak+0.05)
		renderer.render_casts([hit]);var post_hit: String=fingerprint(renderer,family)
		renderer.render_casts([miss])
		if str(VFX.MOVE_STYLE[id].get("form",""))=="splash":
			if post_hit!=fingerprint(renderer,family):failures.append("nonattacking Splash invented a hit: "+id)
		elif post_hit==fingerprint(renderer,family):failures.append("hit/miss presentation identical: "+id)
		# Geometry-only hashes detect exact recolours; alpha/materials are excluded.
		renderer.render_casts([fixture(view,id,Vector2i.RIGHT,0.40,true)])
		var shape: String=fingerprint(renderer,family)
		if geometry.has(shape):failures.append("exact recolour geometry: "+id+" and "+str(geometry[shape]))
		geometry[shape]=id
		if original!=Rules.dev_move_record(id):failures.append("gameplay record mutated: "+id)
		if geometry.size()%64==0:print("KINDRIA_VFX_CATALOG_PROGRESS checked=",geometry.size()," total=",VFX.MOVE_STYLE.size())
	var mixed:Array=[]
	for id in VFX.MOVE_STYLE:mixed.append(fixture(view,id,Vector2i.RIGHT,0.62,true))
	var stats: Dictionary=renderer.render_casts(mixed)
	if stats.family_count!=families.size():failures.append("concurrent families starved")
	if stats.vertex_count>VFX.MAX_VERTICES_PER_FRAME:failures.append("mixed frame exceeded budget")
	for family in families:
		if renderer.render_meshes[family].get_surface_count()==0:failures.append("family lost under mixed load: "+str(family))
	renderer.render_casts([])
	for family in renderer.render_nodes:
		if renderer.render_nodes[family].visible:failures.append("stale mesh: "+str(family))
	print("KINDRIA_VFX_CATALOG_RESULT moves=",VFX.MOVE_STYLE.size()," families=",families.size()," samples=",samples," checks=",checks," peak_vertices=",peak_vertices," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free();renderer.queue_free()
	quit(0 if failures.is_empty() else 1)
