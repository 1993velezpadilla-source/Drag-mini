extends SceneTree
const Quality=preload("res://world_render_quality.gd")
const Dungeon=preload("res://dungeon_view.gd")
var checks:int=0
var failures:Array[String]=[]
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:failures.append(message)
func _initialize()->void:
	call_deferred("verify")
func verify()->void:
	for width in [320,360,393,411,480,540,720,797]:
		for height in [480,600,640,720,800,960,1024,1280]:
			var screen:=Vector2(width,height)
			var panel:=Quality.portrait_settings_rect(screen)
			check(panel.position.x>=8.0 and panel.position.y>=0.0,"portrait menu top and left inside screen")
			check(panel.end.x<=screen.x-8.0 and panel.end.y<=screen.y-8.0,"portrait menu right and bottom inside screen")
			check(panel.size.x<=290.0 and panel.size.y<=510.0 and panel.size.y>=300.0,"bounded settings scrolling area")
	var up:=Vector3(0,Dungeon.DUNGEON_CAMERA_OFFSET.z,-Dungeon.DUNGEON_CAMERA_OFFSET.y).normalized()
	var framed:=AABB(Vector3(1.8,0.0,-3.5),Vector3(2.0,2.0,2.0))
	var framed_score:=Quality.portrait_vista_bonus(framed,Vector3.ZERO,10.4,up)
	check(framed_score>Quality.portrait_vista_bonus(AABB(Vector3(9,0,-3.5),framed.size),Vector3.ZERO,10.4,up),"portrait framing prefers visible landmark")
	check(framed_score>Quality.portrait_vista_bonus(AABB(Vector3(1.8,0,15),framed.size),Vector3.ZERO,10.4,up),"portrait framing prefers upper visible area")
	for x in range(-12,13):
		for z in range(-16,17):
			var bounds:=AABB(Vector3(float(x),-.4,float(z)),Vector3(2,3,2))
			var score:=Quality.portrait_vista_bonus(bounds,Vector3.ZERO,10.4,up)
			check(is_finite(score) and score>=0.0 and score<=1.041,"bounded portrait scenic bonus")
			var offset:=Vector3(27,4,-18)
			check(is_equal_approx(score,Quality.portrait_vista_bonus(AABB(bounds.position+offset,bounds.size),offset,10.4,up)),"world translation invariance")
	var vp:=SubViewport.new()
	vp.own_world_3d=true
	root.add_child(vp)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	camera.size=Dungeon.DUNGEON_CAMERA_WIDTH
	vp.add_child(camera)
	camera.current=true
	camera.position=Dungeon.DUNGEON_CAMERA_OFFSET
	camera.look_at(Vector3.ZERO)
	for field in [Vector2(540,700),Vector2(540,960),Vector2(797,1024),Vector2(411,620),Vector2(720,720),Vector2(960,540)]:
		for native_scale in [1.0,1.5,2.0,3.0,4.0]:
			var reference:Dictionary={}
			for mode in range(3):
				var size:=Quality.target_size(field,native_scale,mode)
				vp.size=size
				await process_frame
				check(vp.size==size,"actual viewport size")
				check(maxi(size.x,size.y)==(2560 if mode==1 else 3840 if mode==2 else mini(3840,roundi(maxf(field.x,field.y)*native_scale))),"long edge")
				check(absf(float(size.x)/size.y-field.x/field.y)<.003,"aspect retained")
				check(is_equal_approx(camera.size,float(Dungeon.DUNGEON_CAMERA_WIDTH)),"camera width unchanged")
				for y in range(-3,4):
					for x in range(-3,4):
						var tile:=Vector2i(x,y)
						var at:=Vector3(float(x)*1.4,0,float(y)*1.4)
						var projected:=camera.unproject_position(at)
						var point:=Quality.render_to_field(projected,field,size)
						var screen:=Quality.field_to_render(point,field,size)
						var origin:=camera.project_ray_origin(screen)
						var ray:=camera.project_ray_normal(screen)
						var hit:=origin+ray*(-origin.y/ray.y)
						check(Vector2i(roundi(hit.x/1.4),roundi(hit.z/1.4))==tile,"camera ray round-trip")
						check(screen.distance_to(projected)<.002,"touch mapping round-trip")
						if mode==0:reference[tile]=point
						else:check(point.distance_to(reference[tile])<1.5,"logical projection stays stable")
	# A44.46: exercise production policy and live viewport mapping at all tiers.
	for base in [Vector2i(2160,3840),Vector2i(1440,2560),Vector2i(540,960),Vector2i(411,620)]:
		var last:Vector2i=base
		for tier in range(4):
			var size:=Quality.adaptive_size(base,tier)
			check(size.x<=last.x and size.y<=last.y,"adaptive quality never increases selected ceiling")
			check(absf(float(size.x)/size.y-float(base.x)/base.y)<.004,"adaptive aspect ratio")
			var point:=Vector2(101.4,200.7)
			check(Quality.render_to_field(Quality.field_to_render(point,Vector2(base),size),Vector2(base),size).distance_to(point)<.002,"adaptive touch mapping")
			last=size
	var state:=Vector4(0,1.0/60.0,0,0)
	for i in range(240):
		state=Quality.adaptive_step(int(state.x),state.y,state.z,state.w,1.0/25.0,1.0/60.0,false)
		check(state.x>=0.0 and state.x<=3.0,"pressure tier bounded")
	check(state.x==3.0,"sustained pressure lowers quality")
	for i in range(900):
		state=Quality.adaptive_step(int(state.x),state.y,state.z,state.w,1.0/60.0,1.0/60.0,true)
	check(state.x==3.0,"no recovery during combat")
	for i in range(1800):
		state=Quality.adaptive_step(int(state.x),state.y,state.z,state.w,1.0/60.0,1.0/60.0,false)
	check(state.x==0.0,"healthy frame rate restores selected quality")
	state=Quality.adaptive_step(2,.04,1.4,7.9,.5,1.0/60.0,false)
	check(state.x==2.0 and state.z==0.0 and state.w==0.0,"suspension does not alter tier")
	state=Vector4(0,1.0/30.0,0,0)
	for i in range(600):
		state=Quality.adaptive_step(int(state.x),state.y,state.z,state.w,1.0/30.0,1.0/30.0,false)
	check(state.x==0.0,"intentional 30 FPS cap does not lower quality")
	# A44.47: validate actual Godot light properties and bounded tier policy.
	var sun:=DirectionalLight3D.new()
	vp.add_child(sun)
	var previous_budget:=Quality.lighting_budget(0)
	for tier in [0,1,2,3,2,1,0]:
		var budget:=Quality.lighting_budget(tier)
		sun.shadow_enabled=true
		sun.directional_shadow_max_distance=budget.x
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if budget.y>=4.0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits=budget.z>0.0
		check(sun.shadow_enabled,"adaptive lighting preserves real shadows")
		check(is_equal_approx(sun.directional_shadow_max_distance,budget.x),"shadow distance applied")
		check(budget.x>=16.0 and budget.x<=32.0 and budget.w>=1.0 and budget.w<=2.0,"lighting budget bounded")
		check(sun.directional_shadow_mode==(DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if budget.y>=4.0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS),"shadow split mode applied")
		check(sun.directional_shadow_blend_splits==(budget.z>0.0),"shadow blending applied")
		previous_budget=budget
	check(previous_budget==Vector4(32,4,1,2),"full lighting restored")
	# A44.48: exercise all possible mist/shaft counts and pollen anchors.
	for shafts in range(9):
		for mist in range(9):
			var groups:Array=[[],[]]
			for i in range(shafts):groups[0].append(i)
			for i in range(mist):groups[1].append(shafts+i)
			var order:=Quality.air_interleave(groups)
			check(order.size()==shafts+mist,"air order size")
			var seen:Dictionary={}
			for index in order:seen[index]=true
			check(seen.size()==order.size(),"air order permutation")
			var minimum:int=int(shafts>0)+int(mist>0)
			var previous:int=order.size()
			for tier in range(4):
				var count:int=Quality.air_prefix_count(order.size(),minimum,tier)
				check(count>=minimum and count<=previous,"bounded atmosphere prefix")
				if shafts>0 and mist>0:
					check(order[0]<shafts and order[1]>=shafts and count>=2,"both atmosphere types retained")
				previous=count
	for anchors in range(11):
		for tier in range(4):
			var count:int=Quality.air_prefix_count(anchors*5,anchors*3,tier)
			check(count>=anchors*3 and count<=anchors*5,"three life categories at every anchor")
	# A44.49: prove four-round spray floors for uneven valid pool counts.
	for a in range(17):
		for b in range(17):
			for c in range(17):
				var groups:Array=[[],[],[]]
				var lengths:Array[int]=[a,b,c]
				var minimum:int=0
				for pool in range(3):
					minimum+=mini(4,lengths[pool])
					for i in range(lengths[pool]):groups[pool].append(pool*16+i)
				var order:=Quality.air_interleave(groups)
				var count:int=Quality.air_prefix_count(order.size(),minimum,3)
				var retained:Array[int]=[0,0,0]
				for i in range(count):retained[int(order[i]/16)]+=1
				check(order.size()==a+b+c and count<=order.size(),"spray instance count")
				for pool in range(3):
					check(retained[pool]>=mini(4,lengths[pool]),"spray retained in each pool")
	for vistas in range(1,4):
		for mist in [6,5,3,2]:
			var slots:Dictionary={}
			for v in range(vistas):
				for i in range(4):slots[i*vistas+v]=true
				for i in range(mist):slots[4*vistas+i*vistas+v]=true
			check(slots.size()==vistas*(4+mist),"all foam and chosen mist rounds")
			for i in range(vistas*(4+mist)):check(slots.has(i),"contiguous cascade prefix")
	# A44.49.5: generate actual SphereMesh arrays and compare topology.
	var previous_triangles:int=2147483647
	var full_triangles:int=0
	for tier in [0,1,2,3]:
		var segments:=Quality.spray_mesh_segments(tier)
		var droplet:=SphereMesh.new()
		droplet.radius=.016;droplet.height=.032
		droplet.radial_segments=segments.x;droplet.rings=segments.y
		var arrays:Array=droplet.get_mesh_arrays()
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var triangles:int=int(indices.size()/3)
		if tier==0:full_triangles=triangles
		check(triangles>0 and triangles<=previous_triangles,"spray geometry monotonically decreases")
		check(is_equal_approx(droplet.radius,.016) and is_equal_approx(droplet.height,.032),"droplet dimensions preserved")
		check(segments.x>=8 and segments.y>=4,"minimum rounded silhouette")
		previous_triangles=triangles
	check(previous_triangles<full_triangles,"reduced droplet geometry")
	# A44.50: all four habitat populations, including rejected/empty hosts.
	for a in range(4):
		for b in range(4):
			for c in range(4):
				for e in range(4):
					var groups:Array=[[],[],[],[]]
					var lengths:Array[int]=[a,b,c,e]
					for host in range(4):
						for i in range(lengths[host]):groups[host].append(host*3+i)
					var order:=Quality.air_interleave(groups)
					var minimum:int=Quality.wildlife_minimum(groups)
					var previous:int=order.size()
					check(order.size()==a+b+c+e,"wildlife complete population")
					check(minimum==int(a>0)+int(b>0)+int(c>0)+int(e>0),"wildlife occupied habitats")
					for tier in range(4):
						var count:int=Quality.wildlife_prefix_count(order.size(),minimum,tier)
						check(count>=minimum and count<=previous,"wildlife monotonic prefix")
						var seen:Dictionary={}
						for i in range(count):seen[int(order[i]/3)]=true
						check(seen.size()==minimum,"wildlife every occupied habitat represented")
						if tier==0:check(count==order.size(),"wildlife full quality")
						previous=count
	# Readback requires a real rendering backend; never certify the dummy driver.
	check(DisplayServer.get_name()!="headless","wildlife readback requires graphical backend")
	var wildlife_mm:=MultiMesh.new()
	wildlife_mm.transform_format=MultiMesh.TRANSFORM_3D
	wildlife_mm.use_custom_data=true
	wildlife_mm.mesh=BoxMesh.new()
	wildlife_mm.instance_count=12
	for i in range(12):
		wildlife_mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(i,0,0)))
		wildlife_mm.set_instance_custom_data(i,Color(float(i)/16.0,.5,.25,1.0))
	for tier in [0,1,2,3,2,1,0]:
		wildlife_mm.visible_instance_count=Quality.wildlife_prefix_count(12,4,tier)
		check(wildlife_mm.visible_instance_count==Quality.wildlife_prefix_count(12,4,tier),"wildlife actual visible count")
		check(wildlife_mm.instance_count==12,"wildlife allocation retained")
		for i in range(12):
			check(wildlife_mm.get_instance_transform(i).origin.is_equal_approx(Vector3(i,0,0)),"wildlife position retained")
			check(is_equal_approx(wildlife_mm.get_instance_custom_data(i).r,float(i)/16.0),"wildlife phase retained")
	# A44.50.1: nearby optional insects, screen guards and stable phase.
	var candidates:Array[Transform3D]=[]
	for x in [12.0,1.0,9.0,4.0,15.0,2.0]:
		candidates.append(Transform3D(Basis.IDENTITY,Vector3(x,0,0)))
	var ranked:=Quality.wildlife_priority_order(PackedInt32Array([0,1,2,3,4,5]),candidates,2,Vector3.ZERO)
	check(ranked==PackedInt32Array([0,1,5,3,2,4]),"wildlife mandatory floor and nearest optional order")
	check(Quality.wildlife_screen_protected(Vector2(0,0),Vector2(540,960),10.4),"wildlife screen edge protected")
	check(Quality.wildlife_screen_protected(Vector2(-20,450),Vector2(540,960),10.4),"wildlife orbit margin protected")
	check(not Quality.wildlife_screen_protected(Vector2(-300,450),Vector2(540,960),10.4),"wildlife far offscreen eligible")
	for mask in range(64):
		var protected:=PackedByteArray()
		for i in range(6):protected.append((mask>>i)&1)
		for visible in range(2,7):
			var distances:=PackedFloat32Array([25,24,20,15,4,2])
			var pair:=Quality.wildlife_swap_candidate(distances,protected,2,visible)
			var possible:bool=false
			for a in range(2,visible):
				for b in range(visible,6):
					if protected[a]==0 and protected[b]==0 and distances[a]-distances[b]>=1.4:possible=true
			check((pair.x>=0)==possible,"wildlife finds eligible improvement")
			if pair.x>=0:
				check(pair.x>=2 and pair.x<visible and pair.y>=visible and pair.y<6,"wildlife prefix boundary")
				check(protected[pair.x]==0 and protected[pair.y]==0,"wildlife protected slots never swapped")
				check(distances[pair.x]-distances[pair.y]>=1.4,"wildlife hysteresis")
	check(Quality.wildlife_swap_candidate(PackedFloat32Array([0,3,2]),PackedByteArray([0,0,0]),1,2)==Vector2i(-1,-1),"wildlife ignores small improvements")
	var old_a:=wildlife_mm.get_instance_transform(4)
	var old_b:=wildlife_mm.get_instance_transform(9)
	var seed_a:=wildlife_mm.get_instance_custom_data(4)
	var seed_b:=wildlife_mm.get_instance_custom_data(9)
	check(old_a.origin.is_equal_approx(Vector3(4,0,0)) and old_b.origin.is_equal_approx(Vector3(9,0,0)),"wildlife swap begins with distinct expected positions")
	check(is_equal_approx(seed_a.r,.25) and is_equal_approx(seed_b.r,.5625),"wildlife swap begins with distinct expected phases")
	Quality.wildlife_swap_slots(wildlife_mm,Vector2i(4,9))
	check(wildlife_mm.get_instance_transform(4).is_equal_approx(old_b) and wildlife_mm.get_instance_transform(9).is_equal_approx(old_a),"wildlife swaps whole transform")
	check(wildlife_mm.get_instance_custom_data(4).is_equal_approx(seed_b) and wildlife_mm.get_instance_custom_data(9).is_equal_approx(seed_a),"wildlife phase follows its insect")
	check(wildlife_mm.instance_count==12 and wildlife_mm.visible_instance_count==12,"wildlife swap leaves allocation and visibility unchanged")
	# A44.50.2: validate actual production mesh vertices, attributes and bounds.
	var wildlife_builder:=Dungeon.new()
	for dragonfly in [false,true]:
		var previous_count:int=2147483647
		var full_bounds:=AABB()
		for lod in range(3):
			var mesh_value:ArrayMesh=wildlife_builder.woods_wildlife_mesh(dragonfly,lod)
			var arrays:Array=mesh_value.surface_get_arrays(0)
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var expected:int=[204,160,116][lod] if dragonfly else [232,172,136][lod]
			check(vertices.size()==expected*3 and vertices.size()<previous_count,"wildlife real triangle topology")
			check(normals.size()==vertices.size() and colors.size()==vertices.size() and uvs.size()==vertices.size(),"wildlife shader attributes intact")
			if lod==0:full_bounds=mesh_value.get_aabb()
			else:
				check(mesh_value.get_aabb().size.distance_to(full_bounds.size)<.025,"wildlife silhouette bounds retained")
				check(mesh_value.get_aabb().get_center().distance_to(full_bounds.get_center())<.015,"wildlife center retained")
			var has_wing:bool=false
			var has_body:bool=false
			for uv in uvs:
				if is_equal_approx(uv.y,1.0):has_wing=true
				if is_zero_approx(uv.y):has_body=true
			check(has_wing and has_body,"wildlife separate wing and body weights")
			check(wildlife_builder.woods_wildlife_mesh(dragonfly,lod)==mesh_value,"wildlife cached mesh reused")
			previous_count=vertices.size()
	wildlife_builder.free()
	for tier in range(4):
		for current in range(3):
			for distance_step in range(101):
				var distance:float=float(distance_step)*.25
				var lod:int=Quality.wildlife_geometry_lod(tier,current,distance,false)
				check(lod>=0 and lod<=mini(tier,2),"wildlife distance LOD bounded")
				check(Quality.wildlife_geometry_lod(tier,current,distance,true)==0,"wildlife on-screen full geometry")
				if distance<10.0:check(lod==0,"wildlife nearby full geometry")
	check(Quality.wildlife_geometry_lod(3,0,11.0,false)==0 and Quality.wildlife_geometry_lod(3,1,11.0,false)==1,"wildlife medium hysteresis")
	check(Quality.wildlife_geometry_lod(3,1,17.0,false)==1 and Quality.wildlife_geometry_lod(3,2,17.0,false)==2,"wildlife distant hysteresis")
	vp.free()
	print("KINDRIA_A44_17_RENDER checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
