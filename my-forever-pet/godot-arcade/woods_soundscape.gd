extends Node
# Original synthesized placeholder nature ambience; no sampled wildlife assets.
# Three fixed voices, generated once per dungeon instance, no gameplay RNG.
const Clock=preload("res://local_daylight.gd")
const RATE:int=16000
# Reviewed, locally bundled CC0 recordings; never download at runtime.
const PREMIUM_NATURE_PATHS:Array[String]=["res://assets/whisperwood_audio/wind.wav","res://assets/whisperwood_audio/birds.wav","res://assets/whisperwood_audio/crickets.wav"]
const WIND_SECONDS:float=2.0
const BIRD_SECONDS:float=1.10
const CRICKET_SECONDS:float=1.55
var wind:AudioStreamPlayer
var birds:AudioStreamPlayer
var crickets:AudioStreamPlayer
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
	var seconds:float=WIND_SECONDS if kind==0 else BIRD_SECONDS if kind==1 else CRICKET_SECONDS
	var count:int=roundi(seconds*RATE)
	var pcm:=PackedByteArray()
	pcm.resize(count*2)
	var noise:=RandomNumberGenerator.new()
	noise.seed=73401+kind
	var slow:float=0.0
	var fast:float=0.0
	for i in range(count):
		var t:float=float(i)/RATE
		var white:float=noise.randf_range(-1.0,1.0)
		slow=lerpf(slow,white,.016)
		fast=lerpf(fast,white,.11)
		var sample:float=0.0
		if kind==0:
			# Fade the noise to zero at the loop seam; soft foliage rustle.
			var seam:float=smoothstep(0.0,.13,t)*(1.0-smoothstep(seconds-.13,seconds,t))
			var gust:float=.72+.22*sin(TAU*t/seconds)+.06*cos(TAU*t*2.0/seconds)
			sample=(slow*.75+(fast-slow)*.44)*gust*seam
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
		else:
			# Brief stridulation groups, not a constant electronic tone.
			for group in range(4):
				var start:float=.05+float(group)*.34
				var env:float=chirp_envelope(t,start,.23)
				if env>0.0:
					var local:float=t-start
					var pulse:float=pow(.5+.5*sin(TAU*23.0*local),2.0)
					sample+=env*pulse*(sin(TAU*3650.0*local)*.43+sin(TAU*4120.0*local)*.17+white*.06)
		pcm.encode_s16(i*2,roundi(clampf(sample,-.85,.85)*32767.0))
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=RATE
	clip.data=pcm
	if kind==0:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin=0
		clip.loop_end=count
	return clip

func voice(kind:int)->AudioStreamPlayer:
	var player:=AudioStreamPlayer.new()
	var path:String=PREMIUM_NATURE_PATHS[kind]
	var recorded:AudioStreamWAV=load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null
	if recorded!=null:
		var clip:AudioStreamWAV=recorded.duplicate() as AudioStreamWAV
		if kind==0:
			clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
			clip.loop_begin=0
			clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
		else:
			clip.loop_mode=AudioStreamWAV.LOOP_DISABLED
		player.stream=clip
	else:player.stream=make_clip(kind)
	player.volume_db=-80.0
	add_child(player)
	return player

func setup(seed_value:int,hour:float)->void:
	random.seed=seed_value+34201
	wind=voice(0)
	birds=voice(1)
	crickets=voice(2)
	target=mix_for_hour(hour)
	running=true
	wind.play()

func set_hour(hour:float)->void:
	target=mix_for_hour(hour)

func set_active(active:bool)->void:
	if running==active:return
	running=active
	if not is_instance_valid(wind):return
	if not active:
		wind.stop();birds.stop();crickets.stop()
		gains=Vector3.ZERO
		wind.volume_db=-80.0;birds.volume_db=-80.0;crickets.volume_db=-80.0
	else:
		wind.play()

func apply_gain(player:AudioStreamPlayer,gain:float)->void:
	player.volume_db=linear_to_db(maxf(.0001,gain))

func advance(dt:float,combat_active:bool=false)->void:
	if not running or not is_instance_valid(wind):return
	var delta:float=clampf(dt,0.0,.25)
	mix_timer+=delta
	bird_wait-=delta
	cricket_wait-=delta
	# Quiet ambience under combat; ramp gains at 10 Hz, not each frame.
	if mix_timer>=.1:
		var mix_target:Vector3=target*(.40 if combat_active else 1.0)
		gains=gains.lerp(mix_target,1.0-exp(-mix_timer*2.0))
		mix_timer=0.0
		apply_gain(wind,gains.x);apply_gain(birds,gains.y);apply_gain(crickets,gains.z)
	if bird_wait<=0.0:
		bird_wait=random.randf_range(3.5,8.0)
		if target.y>.015 and not combat_active and not birds.playing:
			birds.pitch_scale=random.randf_range(.91,1.09)
			birds.play()
	if cricket_wait<=0.0:
		cricket_wait=random.randf_range(2.1,4.8)
		if target.z>.015 and not combat_active and not crickets.playing:
			crickets.pitch_scale=random.randf_range(.94,1.06)
			crickets.play()
