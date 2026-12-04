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

	# A44.50.6: post-swap visible aggregate agrees with independent scan.
	for mask in range(64):
		for visible in range(7):
			var ds:=PackedFloat32Array([24,22,18,14,8,2])
			var guards:=PackedByteArray()
			for i in range(6):guards.append((mask>>i)&1)
			var pair:=Quality.wildlife_swap_candidate(ds,guards,2,visible)
			if pair.x>=0:
				var previous:float=ds[pair.x]
				ds[pair.x]=ds[pair.y];ds[pair.y]=previous
				var previous_guard:int=guards[pair.x]
				guards[pair.x]=guards[pair.y];guards[pair.y]=previous_guard
			var expected_distance:float=INF
			var expected_guard:bool=false
			for i in range(visible):
				expected_distance=minf(expected_distance,ds[i])
				expected_guard=expected_guard or guards[i]!=0
			var activity:=Quality.wildlife_visible_activity(ds,guards,visible)
			check(activity.x==expected_distance,"wildlife fused scan nearest after swap")
			check((activity.y>0.0)==expected_guard,"wildlife fused scan screen guard after swap")
	check(Quality.wildlife_visible_activity(PackedFloat32Array([NAN]),PackedByteArray([0]),1)==Vector2(0,1),"wildlife invalid distance fail closed")
	check(Quality.wildlife_visible_activity(PackedFloat32Array([1]),PackedByteArray(),1)==Vector2(0,1),"wildlife invalid guard length fail closed")
	check(Quality.wildlife_visible_activity(PackedFloat32Array([1]),PackedByteArray([0]),2)==Vector2(0,1),"wildlife invalid visible prefix fail closed")
	# A44.50.5: actual framebuffer parity with the previous ambient shader.
	var ambient_builder:=Dungeon.new()
	ambient_builder.region=0
	ambient_builder.geometry=Node3D.new()
	vp.add_child(ambient_builder.geometry)
	var anchors:Array[Vector3]=[Vector3(-1.2,0,0),Vector3(0,0,0),Vector3(1.2,0,0)]
	ambient_builder.build_woods_ambient(anchors)
	var optimized:Shader=ambient_builder.woods_ambient_material.shader
	var reference_shader:=Shader.new()
	reference_shader.code="""shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float scene_time=0.0;
uniform float daylight_life=1.0;
uniform float night_life=0.0;
uniform float twilight=0.0;
uniform vec4 key_tint:source_color=vec4(1.0,.84,.58,1.0);
// A44.22: the same continuous world-space gust travels through all layers.
vec2 woods_breeze(vec2 p,float t){
 vec2 direction=vec2(.894427,.447214);
 vec2 crosswind=vec2(-direction.y,direction.x);
 float front=dot(p,direction)*.53-t*.61;
 float envelope=.52+.30*sin(front)+.18*sin(front*.47+1.4);
 float curl=sin(dot(p,crosswind)*.37+t*.29);
 return direction*envelope+crosswind*(.18*curl);
}
varying float mote_kind;
varying float life;
varying float seed_value;
varying float local_moisture;
void vertex(){
 mote_kind=INSTANCE_CUSTOM.y;
 seed_value=INSTANCE_CUSTOM.z;
 local_moisture=clamp(INSTANCE_CUSTOM.w,0.0,1.0);
 bool is_leaf=mote_kind>.75;
 bool is_firefly=mote_kind>.25 && !is_leaf;
 life=fract(scene_time*(is_leaf?.075:is_firefly?.10:.13)*(0.75+seed_value*.5)+INSTANCE_CUSTOM.x);
 float turn=life*6.283+seed_value*6.283;
 // Separate slow canopy gusts from the insect's independent flutter.
 vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 vec2 gust=woods_breeze(wp.xz,scene_time);
 VERTEX.xy*=is_leaf?1.0:is_firefly?.65:.34;
 if(is_leaf){
  float roll=sin(turn*1.6+seed_value*6.28)*.72;
  VERTEX.x*=mix(.24,1.0,abs(cos(turn*1.6)));
  VERTEX.xy=mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*VERTEX.xy;
  VERTEX.x+=sin(turn)*.22;
  VERTEX.y+=.54-life*1.08+.035*sin(turn*3.0);
  VERTEX.z+=.12*sin(turn*.94+seed_value*9.0);
  VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(gust.x,0.0,gust.y)*(.09+.18*life);
 }else{
  VERTEX.x+=sin(turn)*.24+sin(turn*2.0)*.07;
  VERTEX.y+=.17*sin(turn*1.5)+.08*cos(turn*2.0);
  VERTEX.z+=.14*sin(turn+seed_value*8.0);
 }
}
void fragment(){
 vec2 p=UV*2.0-1.0;
 float glow=1.0-smoothstep(.03,.92,length(p));
 float leaf=1.0-smoothstep(.78,1.0,abs(p.x)*1.10+abs(p.y)*.67);
 float vein=1.0-smoothstep(.03,.12,abs(p.x+.10*p.y));
 float fade=smoothstep(0.0,.14,life)*(1.0-smoothstep(.76,1.0,life));
 if(mote_kind>.75){
  vec3 foliage=mix(vec3(.30,.43,.15),vec3(.68,.46,.14),seed_value);
  ALBEDO=mix(foliage,foliage*1.35,vein)*mix(vec3(.54,.65,.88),key_tint.rgb,daylight_life);
  ALPHA=fade*leaf*(.44+.28*daylight_life);
 }else if(mote_kind>.25){
  float clock=scene_time*(.72+seed_value*.48)+seed_value*19.0;
  float flash=pow(.5+.5*sin(clock*2.7),5.0);
  float rest=smoothstep(-.75,.15,sin(clock*.39+seed_value*6.28));
  float echo=pow(.5+.5*sin(clock*2.7-1.45),10.0)*.27;
  float core=1.0-smoothstep(.0,.23,length(p));
  ALBEDO=mix(vec3(.54,.80,.25),vec3(1.0,.96,.53),core);
  // Damp sheltered banks favor the nocturnal ambient-light composition.
  float wet_activity=mix(.72,1.0,local_moisture);
  ALPHA=fade*(glow*.25+core*.70)*clamp(flash+echo,0.0,1.0)*night_life*rest*wet_activity;
 }else{
  ALBEDO=mix(vec3(.92,.84,.47),key_tint.rgb,twilight*.7);
  float pollen_grain=.80+.20*sin(seed_value*22.0+scene_time*1.9);
  // Dry air carries more visible pollen; wet banks retain their mist.
  float dry_activity=mix(1.0,.42,local_moisture);
  ALPHA=fade*glow*(.40+.12*twilight)*daylight_life*pollen_grain*dry_activity;
 }
}"""
	vp.size=Vector2i(320,320)
	vp.transparent_bg=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	camera.size=4.0
	camera.position=Dungeon.DUNGEON_CAMERA_OFFSET
	camera.look_at(Vector3(0,1.2,0))
	var scenarios:Array[Vector3]=[Vector3(0,1,0),Vector3(4.3,0,1),Vector3(6.9,.45,.55),Vector3(9.7,.001,.999),Vector3(12.4,.999,.001),Vector3(17.1,0,0)]
	var visible_frames:int=0
	for scenario in scenarios:
		var frames:Array[Image]=[]
		for variant in [reference_shader,optimized]:
			var material:=ShaderMaterial.new()
			material.shader=variant
			material.set_shader_parameter("scene_time",scenario.x)
			material.set_shader_parameter("daylight_life",scenario.y)
			material.set_shader_parameter("night_life",scenario.z)
			material.set_shader_parameter("twilight",.5)
			ambient_builder.woods_ambient.material_override=material
			await process_frame
			await RenderingServer.frame_post_draw
			frames.append(vp.get_texture().get_image())
		check(not frames[0].is_empty() and not frames[1].is_empty(),"ambient framebuffer available")
		var before:PackedByteArray=frames[0].get_data()
		var after:PackedByteArray=frames[1].get_data()
		check(before.size()==after.size() and before.size()>0,"ambient framebuffer dimensions equal")
		var max_delta:int=0
		var has_visible:bool=false
		for i in range(mini(before.size(),after.size())):
			max_delta=maxi(max_delta,absi(int(before[i])-int(after[i])))
			if i%4==3 and before[i]>0:has_visible=true
		if has_visible:visible_frames+=1
		check(max_delta<=2,"ambient shader framebuffer parity within two byte levels")
	check(visible_frames>=3,"ambient parity uses nonempty rendered scenes")
	ambient_builder.geometry.free()
	ambient_builder.free()

	# A44.51.7: isolate known renderer nodes, without changing ordinary runs.
	var isolation:=Dungeon.new()
	isolation.geometry=Node3D.new()
	isolation.woods_butterflies=MultiMeshInstance3D.new()
	isolation.woods_dragonflies=MultiMeshInstance3D.new()
	isolation.woods_ambient=MultiMeshInstance3D.new()
	isolation.woods_atmosphere_batch=MultiMeshInstance3D.new()
	isolation.geometry.add_child(isolation.woods_butterflies)
	isolation.geometry.add_child(isolation.woods_dragonflies)
	isolation.geometry.add_child(isolation.woods_ambient)
	isolation.geometry.add_child(isolation.woods_atmosphere_batch)
	isolation.woods_bench_ablation="wildlife"
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and isolation.woods_dragonflies.visible,"render isolation does not alter normal gameplay")
	isolation.woods_bench_lab_tier=1
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and isolation.woods_dragonflies.visible and not isolation.woods_bench_ablation_valid(),"render isolation rejects non-Ultra lab")
	isolation.woods_bench_lab_tier=0
	isolation.woods_bench_camera_route=true
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and isolation.woods_dragonflies.visible and not isolation.woods_bench_ablation_valid(),"render isolation rejects moving lab")
	isolation.woods_bench_camera_route=false
	var original_dragonflies:MultiMeshInstance3D=isolation.woods_dragonflies
	isolation.woods_dragonflies=null
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and not isolation.woods_bench_ablation_valid(),"render isolation rejects missing target atomically")
	isolation.woods_dragonflies=isolation.woods_butterflies
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and not isolation.woods_bench_ablation_valid(),"render isolation rejects duplicate target atomically")
	isolation.woods_dragonflies=original_dragonflies
	isolation.woods_dragonflies.hide()
	isolation.woods_bench_apply_ablation()
	check(isolation.woods_butterflies.visible and not isolation.woods_bench_ablation_valid(),"render isolation rejects previously hidden target")
	isolation.woods_dragonflies.show()
	isolation.woods_bench_apply_ablation()
	check(not isolation.woods_butterflies.visible and not isolation.woods_dragonflies.visible,"render isolation hides wildlife")
	check(isolation.woods_ambient.visible and isolation.woods_atmosphere_batch.visible,"render isolation preserves unrelated air")
	check(isolation.woods_bench_ablation_valid(),"render isolation validates hidden group")
	isolation.woods_butterflies.show()
	check(not isolation.woods_bench_ablation_valid(),"render isolation rejects changed visibility")
	isolation.woods_bench_ablation="water_fx"
	isolation.woods_bench_apply_ablation()
	check(not isolation.woods_bench_ablation_valid(),"render isolation rejects absent group")
	isolation.daylight_sun=DirectionalLight3D.new()
	isolation.geometry.add_child(isolation.daylight_sun)
	isolation.daylight_sun.shadow_enabled=true
	isolation.woods_bench_ablation="sun_shadows"
	isolation.woods_bench_apply_ablation()
	check(not isolation.daylight_sun.shadow_enabled and isolation.woods_bench_ablation_valid(),"render isolation disables only sun shadow")
	isolation.daylight_sun.shadow_enabled=true
	check(not isolation.woods_bench_ablation_valid(),"render isolation rejects restored solar shadows")
	isolation.daylight_sun.shadow_enabled=false
	isolation.woods_bench_apply_ablation()
	check(not isolation.woods_bench_ablation_valid(),"render isolation rejects initially disabled solar shadows")
	isolation.geometry.free()
	isolation.free()
	# A44.51.6: every timestamp interval is allocated exactly once.
	for total in range(0,101):
		for first in range(0,total+1,5):
			var marks:=PackedInt64Array([first,first+(total-first)/3,first+2*(total-first)/3,total])
			var parts:=Dungeon.woods_bench_partition_cpu(total,marks)
			check(parts.size()==5,"benchmark CPU phase count")
			var reconstructed:int=0
			for part in parts:
				check(part>=0,"benchmark CPU phase nonnegative")
				reconstructed+=part
			check(reconstructed==total,"benchmark CPU phases reconcile")
	check(Dungeon.woods_bench_partition_cpu(5,PackedInt64Array([1,3,2,4])).is_empty(),"benchmark rejects unordered marks")
	check(Dungeon.woods_bench_partition_cpu(5,PackedInt64Array([1,2,3,6])).is_empty(),"benchmark rejects mark outside total")
	check(Dungeon.woods_bench_partition_cpu(5,PackedInt64Array([1,2])).is_empty(),"benchmark rejects missing marks")
	check(Dungeon.woods_bench_partition_cpu(-1,PackedInt64Array([0,0,0,0])).is_empty(),"benchmark rejects invalid duration")
	# A44.51.4: independent fresh procedural runs match the laboratory scene.
	var lab_rules=preload("res://dungeon_rules.gd")
	var lab_a=lab_rules.new()
	var lab_b=lab_rules.new()
	lab_a.setup(0,0,0,false,false,Dungeon.WOODS_BENCH_SEED,0,true)
	lab_b.setup(0,0,0,false,false,Dungeon.WOODS_BENCH_SEED,0,true)
	check(lab_a.layout_signature==lab_b.layout_signature and not lab_a.layout_signature.is_empty(),"benchmark deterministic layout")
	check(lab_a.player==lab_b.player,"benchmark deterministic spawn")
	check(lab_a.turns==0 and lab_b.turns==0 and lab_a.floor_number==1 and lab_b.floor_number==1,"benchmark initial turn and floor")
	var lab_view:=Dungeon.new()
	lab_view.woods_bench_lab_tier=0
	check(lab_view.daylight_local_hour()==12.0,"benchmark fixed midday")
	var route_a:=Dungeon.woods_bench_make_route(lab_a.cells,lab_a.player)
	var route_b:=Dungeon.woods_bench_make_route(lab_b.cells,lab_b.player)
	check(route_a.size()==13 and route_a==route_b,"benchmark camera route deterministic")
	if route_a.size()==13:
		check(route_a[0]==lab_a.player and route_a[-1]==lab_a.player,"benchmark camera route returns to spawn")
		for i in range(13):
			check(lab_a.cells.has(route_a[i]),"benchmark route uses valid dungeon cells")
			check(route_a[i]==route_a[12-i],"benchmark route mirrored")
			if i>0:check((route_a[i]-route_a[i-1]).length_squared()==1,"benchmark route cardinal segment")
		var route_previous:=Dungeon.woods_bench_route_focus(route_a,0)
		var total_travel:float=0.0
		for frame in range(1,601):
			var route_next:=Dungeon.woods_bench_route_focus(route_a,frame)
			var travel_step:float=route_next.distance_to(route_previous)
			check(travel_step<=.043,"benchmark smooth camera step")
			total_travel+=travel_step
			route_previous=route_next
		check(absf(total_travel-16.8)<.01,"benchmark complete round trip distance")
		check(route_previous.is_equal_approx(Dungeon.woods_bench_route_focus(route_a,0)),"benchmark returns to initial camera focus")
	check(Dungeon.woods_bench_make_route({Vector2i.ZERO:true},Vector2i.ZERO).is_empty(),"benchmark insufficient route fails closed")

	lab_view.free()
	# A44.51.3: retain bounded complete history across dungeon instances.
	var marker:String="KINDRIA_A44_45_RENDER_BENCH "
	var history:String=""
	for i in range(60):
		history=Dungeon.woods_bench_history_lines(history,marker+str(i))
	var history_lines:=history.split("\n",false)
	check(history_lines.size()==48,"benchmark history bounded")
	check(history_lines[0]==marker+"12" and history_lines[-1]==marker+"59","benchmark history keeps latest runs")
	check(Dungeon.woods_bench_history_lines(history,marker+"59")==history,"benchmark history duplicate line ignored")
	check(Dungeon.woods_bench_history_lines("garbage\n"+history,"invalid")==history,"benchmark history rejects unrelated lines")
	check(Dungeon.woods_bench_history_lines(history,marker+"x".repeat(16385))==history,"benchmark history rejects oversized report")
	# A44.51: explicitly selected benchmark tier; no coercion of malformed input.
	for tier in range(4):
		check(Dungeon.woods_bench_parse_tier(str(tier))==tier,"benchmark accepts exact tier")
	for invalid in ["","-1","4","99"," 1","1 ","1.0","true","fast"]:
		check(Dungeon.woods_bench_parse_tier(invalid)==-1,"benchmark rejects invalid tier")
	var bench_builder:=Dungeon.new()
	var bench_batch:=MultiMeshInstance3D.new()
	check(bench_builder.woods_bench_batch_snapshot(bench_batch)=={"allocated":0,"submitted":0},"benchmark empty batch")
	var bench_mm:=MultiMesh.new()
	bench_mm.transform_format=MultiMesh.TRANSFORM_3D
	bench_mm.mesh=BoxMesh.new()
	bench_mm.instance_count=12
	bench_batch.multimesh=bench_mm
	for visible in [-1,0,4,7,12]:
		bench_mm.visible_instance_count=visible
		check(bench_builder.woods_bench_batch_snapshot(bench_batch)=={"allocated":12,"submitted":12 if visible<0 else visible},"benchmark actual submitted population")
	bench_batch.free()
	bench_builder.free()
	# A44.50.7: compare both production wildlife shader factories at every LOD.
	var insect_builder:=Dungeon.new()
	var old_butterfly:=Shader.new()
	old_butterfly.code="""shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
uniform float scene_time=0.0;
uniform float daylight_life=1.0;
uniform float twilight=0.0;
varying float wing;
varying float weight;
varying float species;
void vertex(){
 wing=UV.y;
 weight=UV.x;
 species=INSTANCE_CUSTOM.y;
 float seed=INSTANCE_CUSTOM.x*6.283185;
 float phase=scene_time*.72*INSTANCE_CUSTOM.z+seed;
 float active=smoothstep(.02,.34,daylight_life);
 float flap=sin(scene_time*20.0+seed*4.0)*.85+.20;
 float span=max(abs(VERTEX.x)-.009,0.0);
 VERTEX.x=mix(VERTEX.x,sign(VERTEX.x)*(.009+span*cos(flap)),wing);
 VERTEX.y+=wing*span*sin(flap);
 float yaw=sin(phase)*.8+cos(phase*1.7)*.34;
 mat2 turn=mat2(vec2(cos(yaw),sin(yaw)),vec2(-sin(yaw),cos(yaw)));
 VERTEX.xz=turn*VERTEX.xz;
 NORMAL.xz=turn*NORMAL.xz;
 VERTEX*=mix(.001,1.0,active);
 VERTEX+=vec3(sin(phase)*.32,sin(phase*1.6)*.12,cos(phase*1.3)*.28);
}
void fragment(){
 vec3 tint=COLOR.rgb;
 vec3 pattern=mix(vec3(.91,.54,.22),vec3(.43,.68,.93),smoothstep(.0,.5,species));
 pattern=mix(pattern,vec3(.82,.69,.37),smoothstep(.5,1.0,species));
 float edge=smoothstep(.55,.98,weight);
 ALBEDO=mix(tint,mix(pattern,vec3(.20,.13,.09),edge),wing*.52);
 ROUGHNESS=.66;
 SPECULAR=.28;
 EMISSION=ALBEDO*wing*twilight*.025;
}"""
	var old_dragonfly:=Shader.new()
	old_dragonfly.code="""shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float scene_time=0.0;
uniform float daylight_life=1.0;
varying float wing;
varying float wing_weight;
void vertex(){
 wing=UV.y;
 wing_weight=UV.x;
 float seed=INSTANCE_CUSTOM.x*6.283185;
 float phase=scene_time*.91*INSTANCE_CUSTOM.y+seed;
 float hover=smoothstep(.48,.91,sin(phase*.68+seed));
 float beat=sin(scene_time*35.0+seed*3.0);
 float fold=beat*.72;
 VERTEX.y+=wing*wing_weight*.10*beat;
 VERTEX.x*=mix(1.0,cos(fold),wing);
 // The entire insect follows a small continuous figure-eight orbit.
 float heading=atan(cos(phase)*.29,cos(phase*2.0)*.38+.001);
 float turn=heading+sin(phase)*.20;
 VERTEX.xz=mat2(vec2(cos(turn),sin(turn)),vec2(-sin(turn),cos(turn)))*VERTEX.xz;
 VERTEX.x+=sin(phase)*mix(.29,.13,hover);
 VERTEX.z+=sin(phase*2.0)*mix(.19,.09,hover);
 VERTEX.y+=sin(phase*1.7)*.065;
 // Daylight fades the entire silhouette continuously without deleting it.
 VERTEX*=mix(.001,1.0,smoothstep(.01,.25,daylight_life));
}
void fragment(){
 vec3 tint=COLOR.rgb;
 float sheen=pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),3.0);
 ALBEDO=mix(tint,tint*vec3(.83,1.20,1.28),wing*sheen*.50);
 ROUGHNESS=mix(.43,.27,wing);
 SPECULAR=mix(.40,.60,wing);
}"""
	var insect_light:=DirectionalLight3D.new()
	insect_light.rotation_degrees=Vector3(-45,-30,0)
	vp.add_child(insect_light)
	camera.size=2.0
	camera.position=Dungeon.DUNGEON_CAMERA_OFFSET
	camera.look_at(Vector3.ZERO)
	var insect_batch:=MultiMeshInstance3D.new()
	var insect_mm:=MultiMesh.new()
	insect_mm.transform_format=MultiMesh.TRANSFORM_3D
	insect_mm.use_custom_data=true
	insect_mm.mesh=insect_builder.woods_wildlife_mesh(false,0)
	insect_mm.instance_count=3
	for i in range(3):
		insect_mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,float(i)*.7),Vector3(float(i-1)*.62,0,0)))
	insect_batch.multimesh=insect_mm
	insect_batch.extra_cull_margin=1.0
	vp.add_child(insect_batch)
	var optimized_insects:Array[Shader]=[insect_builder.woods_butterfly_shader(),insect_builder.woods_dragonfly_shader()]
	var original_insects:Array[Shader]=[old_butterfly,old_dragonfly]
	for kind in range(2):
		for i in range(3):
			var custom:Color=Color(float(i+1)/8.0,float(i)*.5,.8+.1*float(i),1) if kind==0 else Color(float(i+1)/8.0,.78+.11*float(i),0,1)
			insect_mm.set_instance_custom_data(i,custom)
		for lod in range(3):
			insect_mm.mesh=insect_builder.woods_wildlife_mesh(kind==1,lod)
			var lit_cases:int=0
			for sample in [Vector2(0,1),Vector2(1.27,.6),Vector2(3.84,.25),Vector2(8.19,.05)]:
				var insect_frames:Array[Image]=[]
				for variant in [original_insects[kind],optimized_insects[kind]]:
					var material:=ShaderMaterial.new()
					material.shader=variant
					material.set_shader_parameter("scene_time",sample.x)
					material.set_shader_parameter("daylight_life",sample.y)
					if kind==0:material.set_shader_parameter("twilight",.5)
					insect_batch.material_override=material
					await process_frame
					await RenderingServer.frame_post_draw
					insect_frames.append(vp.get_texture().get_image())
				var original_pixels:PackedByteArray=insect_frames[0].get_data()
				var optimized_pixels:PackedByteArray=insect_frames[1].get_data()
				check(original_pixels.size()==optimized_pixels.size() and original_pixels.size()>0,"wildlife framebuffer dimensions")
				var worst:int=0
				var occupied:int=0
				for i in range(mini(original_pixels.size(),optimized_pixels.size())):
					worst=maxi(worst,absi(int(original_pixels[i])-int(optimized_pixels[i])))
					if i%4==3 and original_pixels[i]>0:occupied+=1
				if occupied>20:lit_cases+=1
				check(worst<=2,"wildlife shader framebuffer parity")
			check(lit_cases>=2,"wildlife framebuffer contains visible insects")
	insect_batch.free()
	insect_light.free()
	insect_builder.free()
	vp.free()
	print("KINDRIA_A44_17_RENDER checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
