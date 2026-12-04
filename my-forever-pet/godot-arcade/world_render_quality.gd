extends RefCounted
# A44.16: 2K/4K long-edge render targets, retaining playable field aspect.
static func target_size(logical:Vector2,native_scale:float,mode:int)->Vector2i:
	var safe:=logical.max(Vector2.ONE)
	var longest:float=maxf(safe.x,safe.y)
	var edge:float=clampf(longest*maxf(native_scale,1.0),2.0,3840.0)
	if mode==1:edge=2560.0
	elif mode==2:edge=3840.0
	var result:=safe*(edge/longest)
	return Vector2i(maxi(2,roundi(result.x)),maxi(2,roundi(result.y)))

# Shared by touch ray picking and projected aim markers.
static func field_to_render(point:Vector2,field:Vector2,target:Vector2i)->Vector2:
	return point*Vector2(target)/field.max(Vector2.ONE)

static func render_to_field(point:Vector2,field:Vector2,target:Vector2i)->Vector2:
	return point*field/Vector2(target).max(Vector2.ONE)

# Right-aligned portrait menu with a bounded scrolling body. The surrounding
# tactical field, fixed header and move dock never change size.
static func portrait_settings_rect(screen:Vector2)->Rect2:
	var safe:=screen.max(Vector2(16.0,16.0))
	var width:float=minf(290.0,safe.x-16.0)
	var top:float=minf(74.0,safe.y*.18)
	var height:float=minf(510.0,safe.y-top-8.0)
	return Rect2(Vector2(safe.x-width-8.0,top),Vector2(width,height))

# Orthographic AABB projection, independent of render pixels. Average the
# visible area over compact and tall portrait gameplay fields.
static func portrait_vista_bonus(bounds:AABB,focus:Vector3,width:float,up:Vector3)->float:
	var delta:=bounds.get_center()-focus
	var half:=bounds.size*.5
	var center_y:float=delta.dot(up)
	var extent_y:float=absf(up.x)*half.x+absf(up.y)*half.y+absf(up.z)*half.z
	var half_width:float=width*.5
	var x_overlap:float=maxf(0.0,minf(delta.x+half.x,half_width)-maxf(delta.x-half.x,-half_width))
	var x_fraction:float=clampf(x_overlap/maxf(.01,half.x*2.0),0.0,1.0)
	var coverage:float=0.0
	for aspect in [1.15,1.45,1.75]:
		var half_height:float=half_width*float(aspect)
		var overlap:float=maxf(0.0,minf(center_y+extent_y,half_height)-maxf(center_y-extent_y,-half_height))
		coverage+=clampf(overlap/maxf(.01,2.0*extent_y),0.0,1.0)*x_fraction/3.0
	# Encourage upper/side framing, not a bright landmark behind the actor.
	var upper:float=smoothstep(-.4,1.6,center_y)*(1.0-smoothstep(3.5,7.0,center_y))
	var side:float=smoothstep(.6,2.4,absf(delta.x))*(1.0-smoothstep(3.8,6.2,absf(delta.x)))
	return coverage*(.60+.26*upper+.18*side)

# A44.46: opt-in world-only render scaling; manual mode remains the ceiling.
static func adaptive_size(base:Vector2i,tier:int)->Vector2i:
	var factors:Array[float]=[1.0,.85,.70,.55]
	var factor:float=factors[clampi(tier,0,3)]
	return Vector2i(maxi(2,roundi(float(base.x)*factor)),maxi(2,roundi(float(base.y)*factor)))

# Pure state transition for production and headless regression. Input is
# measured frame interval in seconds, never an inferred GPU utilization.
static func adaptive_step(tier:int,average:float,pressure:float,recovery:float,dt:float,target:float,combat:bool)->Vector4:
	if not is_finite(dt) or dt<=0.0 or dt>.25:
		return Vector4(tier,target,0.0,0.0)
	average=lerpf(average,dt,1.0-exp(-dt*2.0))
	if tier<3 and average>target*1.35:
		pressure+=dt;recovery=0.0
		if pressure>=1.5:return Vector4(tier+1,average,0.0,0.0)
	elif tier>0 and average<target*1.08 and not combat:
		recovery+=dt;pressure=0.0
		if recovery>=8.0:return Vector4(tier-1,average,0.0,0.0)
	else:
		pressure=0.0;recovery=0.0
	return Vector4(tier,average,pressure,recovery)

# A44.47: retain real directional shadows at every tier.
# x = maximum shadow distance, y = split count, z = blend splits,
# w = number of nearby room accent lights. Palette and combat stay unchanged.
static func lighting_budget(tier:int)->Vector4:
	match clampi(tier,0,3):
		0:return Vector4(32.0,4,1,2)
		1:return Vector4(26.0,4,1,2)
		2:return Vector4(20.0,2,1,2)
		_:return Vector4(16.0,2,0,1)

# A44.48: layered atmosphere is allocated in rounds, so reducing the
# visible prefix keeps all available spatial anchors and both air types.
static func air_prefix_count(total:int,minimum:int,tier:int)->int:
	if total<=0:return 0
	var factors:Array[float]=[1.0,.85,.65,.45]
	return clampi(maxi(minimum,ceili(float(total)*factors[clampi(tier,0,3)])),0,total)

static func air_interleave(groups:Array)->PackedInt32Array:
	var result:=PackedInt32Array()
	var rounds:int=0
	for group in groups:rounds=maxi(rounds,group.size())
	for i in range(rounds):
		for group in groups:
			if i<group.size():result.append(int(group[i]))
	return result

# A44.49.3: geometry-only spray LOD. Radius, height, material, custom
# trajectory data and animation are independent of tessellation.
static func spray_mesh_segments(tier:int)->Vector2i:
	match clampi(tier,0,3):
		0,1:return Vector2i(12,6)
		2:return Vector2i(10,5)
		_:return Vector2i(8,4)

# A44.50: first accepted insect at every habitat survives all tiers.
# Additional insects are allocated in deterministic habitat rounds.
static func wildlife_minimum(groups:Array)->int:
	var minimum:int=0
	for group in groups:
		if not group.is_empty():minimum+=1
	return minimum

static func wildlife_prefix_count(total:int,minimum:int,tier:int)->int:
	if total<=0:return 0
	var factors:Array[float]=[1.0,.85,.65,.50]
	return clampi(maxi(minimum,ceili(float(total)*factors[clampi(tier,0,3)])),0,total)

# A44.50.1: immutable habitat floor; only optional insects are distance ranked.
static func wildlife_priority_order(order:PackedInt32Array,transforms:Array[Transform3D],minimum:int,focus:Vector3)->PackedInt32Array:
	var result:=order.duplicate()
	for slot in range(clampi(minimum,0,result.size()),result.size()):
		var best:int=slot
		for candidate in range(slot+1,result.size()):
			var a:Vector3=transforms[result[candidate]].origin-focus
			var b:Vector3=transforms[result[best]].origin-focus
			if Vector2(a.x,a.z).length_squared()<Vector2(b.x,b.z).length_squared():best=candidate
		if best!=slot:
			var index:int=result[slot]
			result[slot]=result[best]
			result[best]=index
	return result

# A replacement may not remove or introduce an insect in the protected
# screen area. The 1.4-unit gap avoids churn around adjacent dungeon tiles.
static func wildlife_swap_candidate(distances:PackedFloat32Array,protected:PackedByteArray,minimum:int,visible:int)->Vector2i:
	var total:int=distances.size()
	if protected.size()!=total or visible<=minimum or visible>=total:return Vector2i(-1,-1)
	var outgoing:int=-1
	var incoming:int=-1
	for i in range(clampi(minimum,0,total),total):
		if protected[i]!=0 or not is_finite(distances[i]) or distances[i]<0.0:continue
		if i<visible:
			if outgoing<0 or distances[i]>distances[outgoing]:outgoing=i
		else:
			if incoming<0 or distances[i]<distances[incoming]:incoming=i
	if outgoing<0 or incoming<0:return Vector2i(-1,-1)
	if distances[outgoing]-distances[incoming]<1.4:return Vector2i(-1,-1)
	return Vector2i(outgoing,incoming)

# Camera uses KEEP_WIDTH. A padded screen rectangle protects the complete
# small insect orbit, not just the anchor at its center.
static func wildlife_screen_protected(point:Vector2,screen:Vector2,camera_width:float)->bool:
	if not point.is_finite() or screen.x<=0.0 or screen.y<=0.0 or camera_width<=0.0:return true
	var padding:float=1.4*maxf(screen.x,screen.y)/camera_width
	return Rect2(Vector2.ZERO,screen).grow(padding).has_point(point)

static func wildlife_swap_slots(mm:MultiMesh,pair:Vector2i)->void:
	if pair.x<0 or pair.y<0 or pair.x==pair.y or pair.x>=mm.instance_count or pair.y>=mm.instance_count:return
	var a:=mm.get_instance_transform(pair.x)
	var b:=mm.get_instance_transform(pair.y)
	var seed_a:=mm.get_instance_custom_data(pair.x)
	var seed_b:=mm.get_instance_custom_data(pair.y)
	mm.set_instance_transform(pair.x,b)
	mm.set_instance_custom_data(pair.x,seed_b)
	mm.set_instance_transform(pair.y,a)
	mm.set_instance_custom_data(pair.y,seed_a)

# A44.50.2: body sides, butterfly outline segments, antenna/eye sides.
static func wildlife_mesh_detail(lod:int)->Vector3i:
	match clampi(lod,0,2):
		0:return Vector3i(10,16,6)
		1:return Vector3i(8,12,4)
		_:return Vector3i(6,8,4)

# Conservatively reduce a shared MultiMesh only when every submitted
# insect is outside the expanded screen. Restore before it enters view.
static func wildlife_geometry_lod(tier:int,current:int,nearest:float,screen_protected:bool)->int:
	if tier<=0 or screen_protected or not is_finite(nearest) or nearest<0.0:return 0
	var limit:int=1 if tier==1 else 2
	if limit>=2 and nearest>=(16.0 if current==2 else 18.0):return 2
	if nearest>=(10.0 if current>=1 else 12.0):return 1
	return 0

# A44.50.6: fail closed on invalid measurements; use only the submitted prefix.
# x = nearest horizontal distance, y = any protected visible anchor.
static func wildlife_visible_activity(distances:PackedFloat32Array,protected:PackedByteArray,visible:int)->Vector2:
	if protected.size()!=distances.size() or visible<0 or visible>distances.size():return Vector2(0.0,1.0)
	var nearest:float=INF
	var guard:bool=false
	for i in range(visible):
		if not is_finite(distances[i]) or distances[i]<0.0:return Vector2(0.0,1.0)
		nearest=minf(nearest,distances[i])
		if protected[i]!=0:guard=true
	return Vector2(nearest,1.0 if guard else 0.0)
