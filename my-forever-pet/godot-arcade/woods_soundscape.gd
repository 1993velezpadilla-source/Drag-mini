extends Node
# A44.5: original fallback ambience and spatial woodland events.
# Existing dungeon world/geometry is the source of emitter positions; no gameplay RNG.
const Clock=preload("res://local_daylight.gd")
const RATE:int=16000
# Reviewed, locally bundled CC0 recordings; never download at runtime.
const PREMIUM_NATURE_PATHS:Array[String]=["res://assets/whisperwood_audio/wind.wav","res://assets/whisperwood_audio/birds.wav","res://assets/whisperwood_audio/crickets.wav","res://assets/whisperwood_audio/leaves.wav"]
const CASCADE_RECORDING:String="res://assets/whisperwood_audio/waterfall.wav"
var premium_cascade:AudioStreamWAV
# x canopy enclosure, y water proximity. Smooth independent weights.
var zone_mix:Vector2=Vector2.ZERO
var zone_target:Vector2=Vector2.ZERO
var zone_timer:float=0.0
var nature_bus:StringName=&"Master"
var nature_reverb:AudioEffectReverb
var reflection_mix:Vector4=Vector4.ZERO
var scope_texture:Texture2D
var scope_image:Image
var reaction_leaf_wait:float=0.0
var reaction_leaf_gain:float=0.0
const WIND_SECONDS:float=8.0
const LEAF_SECONDS:float=1.35
const SPATIAL_RANGE:float=13.0
const DISTANT_RANGE:float=18.0
const BIRD_SECONDS:float=1.10
const CRICKET_SECONDS:float=1.55
var wind:AudioStreamPlayer
var birds
var crickets
var leaves
var spatial_root:Node3D
var leaf_wait:float=2.8
var cascade_gain:float=1.0
var random:=RandomNumberGenerator.new()
var bird_wait:float=1.5
var cricket_wait:float=.7
var gains:Vector3=Vector3.ZERO
var target:Vector3=Vector3.ZERO
var running:bool=false
var mix_timer:float=0.0

# x=wind, y=bird activity, z=cricket activity. Linear amplitude, not dB.
static func mix_for_hour(hour:float)->Vector3:
	var air:Vector4=Clock.atmosphere(hour)
	return Vector3(.09+.025*air.z,.095*air.y+.025*air.z,.080*air.x)

static func chirp_envelope(t:float,start:float,length:float)->float:
	var p:float=(t-start)/length
	if p<=0.0 or p>=1.0:return 0.0
	return pow(sin(PI*p),1.5)

static func make_clip(kind:int)->AudioStreamWAV:
	var seconds:float=[WIND_SECONDS,BIRD_SECONDS,CRICKET_SECONDS,LEAF_SECONDS][clampi(kind,0,3)]
	var count:int=roundi(seconds*RATE)
	var overlap:int=roundi(.14*RATE) if kind==0 else 0
	var samples:=PackedFloat32Array()
	samples.resize(count+overlap)
	var pcm:=PackedByteArray()
	pcm.resize(count*2)
	var noise:=RandomNumberGenerator.new()
	noise.seed=73401+kind
	var slow:float=0.0
	var fast:float=0.0
	for i in range(count+overlap):
		var t:float=float(i)/RATE
		var white:float=noise.randf_range(-1.0,1.0)
		slow=lerpf(slow,white,.016)
		fast=lerpf(fast,white,.11)
		var sample:float=0.0
		if kind==0:
			# Continuous wind, with a short crossfade across the loop boundary.
			var gust:float=.72+.22*sin(TAU*t/seconds)+.06*cos(TAU*t*2.0/seconds)
			sample=(slow*.75+(fast-slow)*.44)*gust
		elif kind==1:
			# Three short frequency sweeps with different attack shapes.
			for note in range(3):
				var begin:float=.07+float(note)*.26
				var env:float=chirp_envelope(t,begin,.19)
				if env>0.0:
					var local:float=t-begin
					var base:float=1550.0+float(note)*210.0
					var phase:float=TAU*(base*local+1900.0*local*local)
					sample+=env*(sin(phase)*.56+sin(phase*2.0)*.10+white*.025)
		elif kind==2:
			# Brief stridulation groups, not a constant electronic tone.
			for group in range(4):
				var start:float=.05+float(group)*.34
				var env:float=chirp_envelope(t,start,.23)
				if env>0.0:
					var local:float=t-start
					var pulse:float=pow(.5+.5*sin(TAU*23.0*local),2.0)
					sample+=env*pulse*(sin(TAU*3650.0*local)*.43+sin(TAU*4120.0*local)*.17+white*.06)
		else:
			# Several soft leaf flutters, no external recording or fixed tonal pitch.
			var flutter:float=chirp_envelope(t,.03,.48)+.67*chirp_envelope(t,.38,.49)+.43*chirp_envelope(t,.76,.53)
			sample=(fast-slow)*flutter*.85+white*flutter*.055
		samples[i]=clampf(sample,-.85,.85)
	for i in range(count):
		var value:float=samples[i]
		if i<overlap:
			value=lerpf(samples[count+i],value,smoothstep(0.0,1.0,float(i)/float(overlap-1)))
		pcm.encode_s16(i*2,roundi(value*32767.0))
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=RATE
	clip.data=pcm
	if kind==0:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin=0
		clip.loop_end=count
	return clip

# Spatial playback requires mono, while the background wind retains stereo.
static func recording(path:String,loop:bool,stereo:bool)->AudioStreamWAV:
	if not ResourceLoader.exists(path):return null
	var source:=load(path) as AudioStreamWAV
	if source==null or source.format!=AudioStreamWAV.FORMAT_16_BITS or source.mix_rate!=48000 or source.stereo!=stereo:return null
	if source.get_length()<.5 or source.get_length()>120.0:return null
	var clip:=source.duplicate() as AudioStreamWAV
	clip.loop_mode=AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED
	clip.loop_begin=0
	clip.loop_end=clip.data.size()/(4 if stereo else 2)
	return clip

func voice(kind:int):
	var player
	if kind!=0 and is_instance_valid(spatial_root):
		var spatial:=AudioStreamPlayer3D.new()
		spatial.unit_size=3.0
		spatial.max_distance=DISTANT_RANGE
		spatial.attenuation_filter_cutoff_hz=4800.0
		spatial.attenuation_filter_db=-12.0
		spatial.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		spatial.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		spatial_root.add_child(spatial)
		player=spatial
	else:
		player=AudioStreamPlayer.new()
		add_child(player)
	var path:String=PREMIUM_NATURE_PATHS[kind] if kind<PREMIUM_NATURE_PATHS.size() else ""
	var recorded:AudioStreamWAV=recording(path,kind==0,kind==0)
	player.stream=recorded if recorded!=null else make_clip(kind)
	player.volume_db=-80.0
	return player

# The dungeon already creates its 3D world before calling setup().
# The 3D players must live inside that SubViewport, not the Control's viewport.
func dungeon_world()->Node3D:
	var view:=get_parent()
	if is_instance_valid(view) and "world" in view:return view.get("world") as Node3D
	return null

# A44.11: modest outdoor reflections, not a hall or cave.
# x room size, y damping, z wet amount, w pre-delay in milliseconds.
static func reflection_profile(zone:Vector2,combat_active:bool=false)->Vector4:
	var z:=zone.clamp(Vector2.ZERO,Vector2.ONE)
	var wet:float=.035+.045*z.x+.025*z.y
	return Vector4(.18+.22*z.x+.10*z.y,.72+.13*z.x-.18*z.y,wet*(.55 if combat_active else 1.0),12.0+18.0*z.x+8.0*z.y)

func setup_nature_bus()->void:
	if nature_reverb!=null:return
	# Instance-scoped bus; never alter Master, music or combat DSP.
	nature_bus=StringName("WhisperwoodNature_"+str(get_instance_id()))
	AudioServer.add_bus()
	var index:int=AudioServer.get_bus_count()-1
	AudioServer.set_bus_name(index,nature_bus)
	AudioServer.set_bus_send(index,&"Master")
	nature_reverb=AudioEffectReverb.new()
	nature_reverb.dry=1.0
	nature_reverb.spread=.65
	nature_reverb.predelay_feedback=0.0
	AudioServer.add_bus_effect(index,nature_reverb)
	reflection_mix=reflection_profile(Vector2.ZERO)
	apply_reflections(reflection_mix)

func apply_reflections(profile:Vector4)->void:
	if nature_reverb==null:return
	nature_reverb.room_size=profile.x
	nature_reverb.damping=profile.y
	nature_reverb.wet=profile.z
	nature_reverb.predelay_msec=profile.w

func set_reflections_muted(muted:bool)->void:
	var index:int=AudioServer.get_bus_index(nature_bus)
	if nature_bus!=&"Master" and index>=0:AudioServer.set_bus_mute(index,muted)

func release_nature_bus()->void:
	if nature_reverb==null:return
	for player in [birds,crickets,leaves]+cascade_players():
		if is_instance_valid(player) and player.bus==nature_bus:
			player.stop()
			player.bus=&"Master"
	var index:int=AudioServer.get_bus_index(nature_bus)
	if nature_bus!=&"Master" and index>=0:AudioServer.remove_bus(index)
	nature_reverb=null
	nature_bus=&"Master"

func setup(seed_value:int,hour:float)->void:
	if is_instance_valid(wind):return
	random.seed=seed_value+34201
	var world:=dungeon_world()
	if is_instance_valid(world):
		spatial_root=Node3D.new()
		spatial_root.name="WhisperwoodSpatialSoundscape"
		world.add_child(spatial_root)
	setup_nature_bus()
	wind=voice(0)
	birds=voice(1)
	crickets=voice(2)
	leaves=voice(3)
	for player in [birds,crickets,leaves]:player.bus=nature_bus
	premium_cascade=recording(CASCADE_RECORDING,true,false)
	target=mix_for_hour(hour)
	running=true
	wind.play()

func set_hour(hour:float)->void:
	target=mix_for_hour(hour)

func set_active(active:bool)->void:
	# Cascades are owned by floor geometry; never spawn duplicate emitters.
	# Enforce suspension even when a floor is rebuilt while the app is inactive.
	if not active or running!=active:
		sync_cascades(not active)
		set_reflections_muted(not active)
	if running==active:return
	running=active
	if not is_instance_valid(wind):return
	if not active:
		for player in [wind,birds,crickets,leaves]:
			if is_instance_valid(player):
				player.stop()
				player.volume_db=-80.0
		gains=Vector3.ZERO
		zone_mix=Vector2.ZERO
		zone_target=Vector2.ZERO
		zone_timer=0.0
		reaction_leaf_gain=0.0
		reaction_leaf_wait=0.0
		scope_texture=null
		scope_image=null
	else:
		wind.play()

func cascade_players()->Array:
	var view:=get_parent()
	if is_instance_valid(view) and "cascade_sounds" in view:return view.get("cascade_sounds")
	return []

func sync_cascades(paused:bool)->void:
	# stream_paused is not reliable before AudioStreamPlayer3D has a
	# playback voice (including headless or same-frame focus transitions).
	# Stop the source itself and restore its saved phase on resume.
	for player in cascade_players():
		if not is_instance_valid(player):continue
		if paused:
			if not player.has_meta("woods_suspended_phase"):
				player.set_meta("woods_suspended_phase",player.get_playback_position() if player.playing else 0.0)
			player.stop()
		elif player.has_meta("woods_suspended_phase"):
			var phase:float=float(player.get_meta("woods_suspended_phase"))
			player.remove_meta("woods_suspended_phase")
			if player.stream!=null:
				player.play(fposmod(phase,maxf(.001,player.stream.get_length())))

func apply_gain(player,gain:float)->void:
	if is_instance_valid(player):player.volume_db=linear_to_db(maxf(.0001,gain*float(player.get_meta("woods_depth_gain",1.0))))

# Choose an authored exterior atmosphere anchor near the player, never move
# a source mid-call. XZ range is used because the listener looks down at the map.
static func nearby_anchors(bounds:Array,focus:Vector3)->Array[Vector3]:
	var result:Array[Vector3]=[]
	for bound in bounds:
		if not bound is AABB:continue
		var center:Vector3=bound.get_center()
		var offset:=Vector2(center.x-focus.x,center.z-focus.z)
		if offset.length_squared()>=4.0 and offset.length_squared()<=81.0:
			result.append(center)
	return result

# Near/far tiers use only real authored locations. Keep existing near anchors
# for reactive effects; distant wildlife is a separate, quieter ambient layer.
static func distant_anchors(bounds:Array,focus:Vector3)->Array[Vector3]:
	var result:Array[Vector3]=[]
	for bound in bounds:
		if not bound is AABB:continue
		var center:Vector3=bound.get_center()
		var offset:=Vector2(center.x-focus.x,center.z-focus.z)
		if offset.length_squared()>81.0 and offset.length_squared()<=196.0:
			result.append(center)
	return result

static func depth_profile(distance:float)->Vector2:
	var far:float=smoothstep(3.0,14.0,maxf(0.0,distance))
	return Vector2(lerpf(1.0,.52,far),lerpf(7200.0,2600.0,far))

func update_voice_depth(player,focus:Vector3,world:Node3D)->void:
	if not is_instance_valid(player) or not player is AudioStreamPlayer3D:return
	var at:=world.to_local(player.global_position)
	var profile:=depth_profile(Vector2(at.x-focus.x,at.z-focus.z).length())
	player.set_meta("woods_depth_gain",profile.x)
	player.attenuation_filter_cutoff_hz=profile.y

# Canopy density comes from actual accepted tree placements, not random zones.
# Water proximity comes from existing cascade emitters at verified landings.
static func zone_sample(focus:Vector3,canopies:Array,water:Array)->Vector2:
	var cover:float=0.0
	for at in canopies:
		if not at is Vector3:continue
		var d:=Vector2(at.x-focus.x,at.z-focus.z).length()
		cover+=1.0-smoothstep(1.5,6.5,d)
	var wet:float=0.0
	for at in water:
		if not at is Vector3:continue
		var d:=Vector2(at.x-focus.x,at.z-focus.z).length()
		wet=maxf(wet,1.0-smoothstep(1.5,9.0,d))
	return Vector2(smoothstep(0.0,4.5,cover),wet)

# Wind is more exposed in open clearings, leaves increase beneath canopy,
# and insects have a subtle preference for humid waterside habitat.
static func zone_gains(zone:Vector2)->Vector4:
	var z:=zone.clamp(Vector2.ZERO,Vector2.ONE)
	return Vector4(lerpf(1.18,.72,z.x),lerpf(.84,1.13,z.x),lerpf(.88,1.16,z.y),lerpf(.58,1.25,z.x))

func sample_current_zone(focus:Vector3,world:Node3D)->Vector2:
	var view:=get_parent()
	var canopies:Array[Vector3]=[]
	var water:Array[Vector3]=[]
	if is_instance_valid(view) and "woods_canopy_hosts" in view:
		for host in view.get("woods_canopy_hosts"):
			var placement:Transform3D=host.get("placement",Transform3D.IDENTITY)
			if host.has("placement"):canopies.append(placement.origin)
	for player in cascade_players():
		if is_instance_valid(player) and not player.is_queued_for_deletion():
			water.append(world.to_local(player.global_position))
	return zone_sample(focus,canopies,water)

func position_event(player,kind:int)->bool:
	if not player is AudioStreamPlayer3D:return true
	var view:=get_parent()
	if not is_instance_valid(view) or not ("pet" in view) or not ("woods_atmosphere_bounds" in view):return false
	var pet:Node3D=view.get("pet") as Node3D
	var world:=dungeon_world()
	if not is_instance_valid(pet) or not is_instance_valid(world):return false
	var focus:=world.to_local(pet.global_position)
	var bounds:Array=view.get("woods_atmosphere_bounds")
	var anchors:=nearby_anchors(bounds,focus)
	if kind!=3:
		var distant:=distant_anchors(bounds,focus)
		if not distant.is_empty() and (anchors.is_empty() or random.randf()<.30):anchors=distant
	if anchors.is_empty():return false
	var center:Vector3=anchors[random.randi_range(0,anchors.size()-1)]
	# Birdsong above the forest floor; insects and leaf rustles closer to ground.
	center.y=clampf(center.y,0.15,2.8) if kind==1 else clampf(center.y*.3,.12,.65)
	player.global_position=world.to_global(center)
	update_voice_depth(player,focus,world)
	return true

func _exit_tree()->void:
	release_nature_bus()
	if is_instance_valid(spatial_root) and not spatial_root.is_queued_for_deletion():
		spatial_root.queue_free()

# Configure each existing floor emitter only once. No additional cascade voices.
# Different pitch/phase keeps waterfalls from sounding like identical copies.
func configure_cascade(player:AudioStreamPlayer3D,index:int)->void:
	if player.has_meta("a44_6_configured"):return
	player.set_meta("a44_6_configured",true)
	player.bus=nature_bus
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.attenuation_filter_cutoff_hz=3900.0
	player.attenuation_filter_db=-14.0
	player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	player.pitch_scale=1.0+float(posmod(index*17,7)-3)*.012
	if premium_cascade!=null:
		player.stop()
		player.stream=premium_cascade
		player.play(fposmod(float(index)*3.71,premium_cascade.get_length()))

# Match the environmental shader's exact texel/arrival convention. Never
# extend a room cast into an adjacent playable room through audio alone.
static func scope_reaction(at:Vector3,scope:Dictionary,image:Image)->Vector3:
	if scope.is_empty() or image==null or image.is_empty():return Vector3.ZERO
	var rect:Vector4=scope.get("rect",Vector4.ZERO)
	var clock:Vector4=scope.get("clock",Vector4.ZERO)
	if rect.z<=0.0 or rect.w<=0.0 or clock.w<=0.0:return Vector3.ZERO
	var uv:=Vector2((at.x-rect.x)/rect.z,(at.z-rect.y)/rect.w)
	if uv.x<0.0 or uv.y<0.0 or uv.x>=1.0 or uv.y>=1.0:return Vector3.ZERO
	var pixel:Color=image.get_pixel(clampi(floori(uv.x*image.get_width()),0,image.get_width()-1),clampi(floori(uv.y*image.get_height()),0,image.get_height()-1))
	if pixel.r<=0.0:return Vector3.ZERO
	var arrival:float=pixel.g*.66
	var strength:float=clampf(pixel.r*smoothstep(arrival,arrival+.22,clock.x)*clock.w,0.0,1.0)
	var response:Vector4=scope.get("response",Vector4.ZERO)
	return Vector3(maxf(response.x,0.0),absf(response.y),maxf(response.z,0.0))*strength

# Combine broad casts with confirmed local material sites. Max (not sum)
# prevents an overlapping attack from amplifying the same environmental cue.
static func environmental_reaction(at:Vector3,scope:Dictionary,image:Image,sites:Array)->Vector3:
	var result:=scope_reaction(at,scope,image)
	for site in sites:
		var center:Vector3=site.get("at",Vector3.ZERO)
		var radius:float=.85
		var offset:=Vector2(at.x-center.x,at.z-center.z)
		var weight:float=1.0-smoothstep(0.0,radius,offset.length())
		if weight<=0.0:continue
		var response:Vector4=site.get("response",Vector4.ZERO)
		var local:=Vector3(maxf(float(site.get("heat",0.0)),0.0),absf(response.y),maxf(response.z,0.0))*weight
		result=Vector3(maxf(result.x,local.x),maxf(result.y,local.y),maxf(result.z,local.z))
	return result.clamp(Vector3.ZERO,Vector3.ONE)

func current_reaction_context()->Dictionary:
	var view:=get_parent()
	var scope:Dictionary={}
	var sites:Array=[]
	if is_instance_valid(view):
		if view.has_method("active_combat_scope_environment"):scope=view.call("active_combat_scope_environment")
		if view.has_method("confirmed_material_sites"):sites=view.call("confirmed_material_sites")
	var texture:Texture2D=scope.get("mask") as Texture2D
	# One readback per immutable mask, never once per emitter or frame.
	if texture!=scope_texture:
		scope_texture=texture
		scope_image=texture.get_image() if texture!=null else null
	return {"scope":scope,"sites":sites}

# Water pressure makes the current waterfall more forceful; heat brightens
# the hiss in its existing source. The combat mixer still owns impact/steam
# one-shots, so there is no duplicate explosion or splash audio.
static func cascade_acoustic_target(reaction:Vector3)->Vector3:
	var r:=reaction.clamp(Vector3.ZERO,Vector3.ONE)
	return Vector3(1.0+.20*r.z+.12*r.y,3900.0+2600.0*r.x+600.0*r.y,1.0+.045*r.z-.025*r.x)

func update_cascade_reaction(player:AudioStreamPlayer3D,index:int,scope:Dictionary,sites:Array,blend:float)->void:
	var world:=dungeon_world()
	var at:Vector3=world.to_local(player.global_position) if is_instance_valid(world) else player.position
	var reaction:=environmental_reaction(at,scope,scope_image,sites)
	var desired:=cascade_acoustic_target(reaction)
	var old:Vector3=player.get_meta("a44_7_acoustics",Vector3(1.0,3900.0,1.0))
	var mix:=old.lerp(desired,blend)
	player.set_meta("a44_7_acoustics",mix)
	player.attenuation_filter_cutoff_hz=mix.y
	player.pitch_scale=(1.0+float(posmod(index*17,7)-3)*.012)*mix.z
	player.volume_db=-23.0+linear_to_db(maxf(.0001,cascade_gain*mix.x))

func react_nearby_foliage(scope:Dictionary,sites:Array)->void:
	if reaction_leaf_wait>0.0 or not is_instance_valid(leaves) or not leaves is AudioStreamPlayer3D or leaves.playing:return
	if scope.is_empty() and sites.is_empty():return
	var view:=get_parent()
	var world:=dungeon_world()
	if not is_instance_valid(world) or not is_instance_valid(view) or not ("pet" in view) or not ("woods_atmosphere_bounds" in view):return
	var pet:Node3D=view.get("pet") as Node3D
	if not is_instance_valid(pet):return
	var focus:=world.to_local(pet.global_position)
	var best:float=.16
	var anchor:=Vector3.ZERO
	for at in nearby_anchors(view.get("woods_atmosphere_bounds"),focus):
		var reaction:=environmental_reaction(at,scope,scope_image,sites)
		var strength:float=reaction.y
		# Prefer audible nearby vegetation rather than an unrelated distant leaf.
		var score:float=strength/(1.0+at.distance_squared_to(focus)*.035)
		if score>best:
			best=score
			anchor=at
	if best<=.16:return
	anchor.y=clampf(anchor.y*.4,.15,1.1)
	leaves.global_position=world.to_global(anchor)
	update_voice_depth(leaves,focus,world)
	reaction_leaf_wait=1.25
	reaction_leaf_gain=clampf(.045+best*.10,.045,.12)
	leaves.pitch_scale=1.04+minf(best,.5)*.18
	apply_gain(leaves,reaction_leaf_gain)
	leaves.play()

static func cascade_mix(combat_active:bool)->float:
	return .45 if combat_active else 1.0

func advance(dt:float,combat_active:bool=false)->void:
	if not running or not is_instance_valid(wind):return
	var delta:float=clampf(dt,0.0,.25)
	mix_timer+=delta
	bird_wait-=delta
	cricket_wait-=delta
	leaf_wait-=delta
	zone_timer+=delta
	reaction_leaf_wait=maxf(0.0,reaction_leaf_wait-delta)
	if not leaves.playing:reaction_leaf_gain=0.0
	# Quiet ambience under combat; ramp gains at 10 Hz, not each frame.
	if mix_timer>=.1:
		var mix_dt:float=mix_timer
		zone_mix=zone_mix.lerp(zone_target,1.0-exp(-mix_dt*1.5))
		reflection_mix=reflection_mix.lerp(reflection_profile(zone_mix,combat_active),1.0-exp(-mix_dt*2.0))
		apply_reflections(reflection_mix)
		var habitat:=zone_gains(zone_mix)
		var mix_target:Vector3=target*Vector3(habitat.x,habitat.y,habitat.z)*(.40 if combat_active else 1.0)
		gains=gains.lerp(mix_target,1.0-exp(-mix_dt*2.0))
		cascade_gain=lerpf(cascade_gain,cascade_mix(combat_active),1.0-exp(-mix_timer*3.0))
		var reaction_blend:float=1.0-exp(-mix_timer*5.0)
		mix_timer=0.0
		var world:=dungeon_world()
		var view:=get_parent()
		if is_instance_valid(world) and is_instance_valid(view) and "pet" in view:
			var pet:Node3D=view.get("pet") as Node3D
			if is_instance_valid(pet):
				var focus:=world.to_local(pet.global_position)
				if zone_timer>=.35:
					zone_target=sample_current_zone(focus,world)
					zone_timer=0.0
				for voice_player in [birds,crickets,leaves]:
					if is_instance_valid(voice_player) and voice_player.playing:update_voice_depth(voice_player,focus,world)
		apply_gain(wind,gains.x);apply_gain(birds,gains.y);apply_gain(crickets,gains.z)
		apply_gain(leaves,maxf(gains.x*.72*habitat.w,reaction_leaf_gain))
		var context:=current_reaction_context()
		var cascades:=cascade_players()
		for index in range(cascades.size()):
			var player:AudioStreamPlayer3D=cascades[index]
			if is_instance_valid(player):
				configure_cascade(player,index)
				update_cascade_reaction(player,index,context.scope,context.sites,reaction_blend)
		react_nearby_foliage(context.scope,context.sites)
	if bird_wait<=0.0:
		bird_wait=random.randf_range(3.5,8.0)
		if target.y>.015 and not combat_active and not birds.playing and position_event(birds,1):
			birds.pitch_scale=random.randf_range(.91,1.09)
			birds.play()
	if cricket_wait<=0.0:
		cricket_wait=random.randf_range(2.1,4.8)
		if target.z>.015 and not combat_active and not crickets.playing and position_event(crickets,2):
			crickets.pitch_scale=random.randf_range(.94,1.06)
			crickets.play()
	if leaf_wait<=0.0:
		leaf_wait=random.randf_range(4.0,9.0)
		if not combat_active and not leaves.playing and position_event(leaves,3):
			leaves.pitch_scale=random.randf_range(.88,1.12)
			leaves.play()
