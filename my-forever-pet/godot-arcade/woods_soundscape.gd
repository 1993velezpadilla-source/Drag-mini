extends Node
# A44.5: original fallback ambience and spatial woodland events.
# Existing dungeon world/geometry is the source of emitter positions; no gameplay RNG.
const Clock=preload("res://local_daylight.gd")
const RATE:int=16000
# Reviewed, locally bundled CC0 recordings; never download at runtime.
const PREMIUM_NATURE_PATHS:Array[String]=["res://assets/whisperwood_audio/wind.wav","res://assets/whisperwood_audio/birds.wav","res://assets/whisperwood_audio/crickets.wav","res://assets/whisperwood_audio/leaves.wav"]
const CASCADE_RECORDING:String="res://assets/whisperwood_audio/waterfall.wav"
var premium_cascade:AudioStreamWAV
const WIND_SECONDS:float=8.0
const LEAF_SECONDS:float=1.35
const SPATIAL_RANGE:float=13.0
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
		spatial.max_distance=SPATIAL_RANGE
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

func setup(seed_value:int,hour:float)->void:
	if is_instance_valid(wind):return
	random.seed=seed_value+34201
	var world:=dungeon_world()
	if is_instance_valid(world):
		spatial_root=Node3D.new()
		spatial_root.name="WhisperwoodSpatialSoundscape"
		world.add_child(spatial_root)
	wind=voice(0)
	birds=voice(1)
	crickets=voice(2)
	leaves=voice(3)
	premium_cascade=recording(CASCADE_RECORDING,true,false)
	target=mix_for_hour(hour)
	running=true
	wind.play()

func set_hour(hour:float)->void:
	target=mix_for_hour(hour)

func set_active(active:bool)->void:
	# Cascades are owned by floor geometry; never spawn duplicate emitters.
	# Enforce suspension even when a floor is rebuilt while the app is inactive.
	if not active or running!=active:sync_cascades(not active)
	if running==active:return
	running=active
	if not is_instance_valid(wind):return
	if not active:
		for player in [wind,birds,crickets,leaves]:
			if is_instance_valid(player):
				player.stop()
				player.volume_db=-80.0
		gains=Vector3.ZERO
	else:
		wind.play()

func cascade_players()->Array:
	var view:=get_parent()
	if is_instance_valid(view) and "cascade_sounds" in view:return view.get("cascade_sounds")
	return []

func sync_cascades(paused:bool)->void:
	for player in cascade_players():
		if is_instance_valid(player):player.stream_paused=paused

func apply_gain(player,gain:float)->void:
	if is_instance_valid(player):player.volume_db=linear_to_db(maxf(.0001,gain))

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

func position_event(player,kind:int)->bool:
	if not player is AudioStreamPlayer3D:return true
	var view:=get_parent()
	if not is_instance_valid(view) or not ("pet" in view) or not ("woods_atmosphere_bounds" in view):return false
	var pet:Node3D=view.get("pet") as Node3D
	var world:=dungeon_world()
	if not is_instance_valid(pet) or not is_instance_valid(world):return false
	var focus:=world.to_local(pet.global_position)
	var anchors:=nearby_anchors(view.get("woods_atmosphere_bounds"),focus)
	if anchors.is_empty():return false
	var center:Vector3=anchors[random.randi_range(0,anchors.size()-1)]
	# Birdsong above the forest floor; insects and leaf rustles closer to ground.
	center.y=clampf(center.y,0.15,2.8) if kind==1 else clampf(center.y*.3,.12,.65)
	player.global_position=world.to_global(center)
	return true

func _exit_tree()->void:
	if is_instance_valid(spatial_root) and not spatial_root.is_queued_for_deletion():
		spatial_root.queue_free()

# Configure each existing floor emitter only once. No additional cascade voices.
# Different pitch/phase keeps waterfalls from sounding like identical copies.
func configure_cascade(player:AudioStreamPlayer3D,index:int)->void:
	if player.has_meta("a44_6_configured"):return
	player.set_meta("a44_6_configured",true)
	player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.attenuation_filter_cutoff_hz=3900.0
	player.attenuation_filter_db=-14.0
	player.doppler_tracking=AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	player.pitch_scale=1.0+float(posmod(index*17,7)-3)*.012
	if premium_cascade!=null:
		player.stop()
		player.stream=premium_cascade
		player.play(fposmod(float(index)*3.71,premium_cascade.get_length()))

static func cascade_mix(combat_active:bool)->float:
	return .45 if combat_active else 1.0

func advance(dt:float,combat_active:bool=false)->void:
	if not running or not is_instance_valid(wind):return
	var delta:float=clampf(dt,0.0,.25)
	mix_timer+=delta
	bird_wait-=delta
	cricket_wait-=delta
	leaf_wait-=delta
	# Quiet ambience under combat; ramp gains at 10 Hz, not each frame.
	if mix_timer>=.1:
		var mix_target:Vector3=target*(.40 if combat_active else 1.0)
		gains=gains.lerp(mix_target,1.0-exp(-mix_timer*2.0))
		cascade_gain=lerpf(cascade_gain,cascade_mix(combat_active),1.0-exp(-mix_timer*3.0))
		mix_timer=0.0
		apply_gain(wind,gains.x);apply_gain(birds,gains.y);apply_gain(crickets,gains.z)
		apply_gain(leaves,gains.x*.72)
		var cascades:=cascade_players()
		for index in range(cascades.size()):
			var player:AudioStreamPlayer3D=cascades[index]
			if is_instance_valid(player):
				configure_cascade(player,index)
				player.stream_paused=false
				player.volume_db=-23.0+linear_to_db(maxf(.0001,cascade_gain))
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
