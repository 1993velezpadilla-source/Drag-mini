extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")
const Rules=preload("res://dungeon_rules.gd")

func _initialize()->void:
	call_deferred("verify_scenery")

func verify_scenery()->void:
	var view:=Dungeon.new()
	var failures:Array[String]=[]
	var checks:int=0
	var candidates:int=0
	var selected:int=0
	for biome in range(3):
		view.region=biome
		for layout in range(128):
			var cells:Dictionary={}
			var boundary:Dictionary={}
			var visited:Dictionary={}
			var expected:Array[Vector3]=[]
			for y in range(-5,6):
				for x in range(-6,7):
					if posmod(x*17+y*31+layout*13,11)<8:cells[Vector2i(x,y)]=true
			for cell in cells:
				for direction in Rules.DIR:
					var q:Vector2i=cell+direction
					if not cells.has(q):boundary[q]=true
			for cell in boundary:
				for direction in Rules.DIR:
					var q:Vector2i=cell+direction
					if cells.has(q) or boundary.has(q) or visited.has(q):continue
					visited[q]=true
					if posmod(q.x*17+q.y*31+view.landscape_seed(),4)==0:
						expected.append(view.pos(q)+Vector3(0,-.45,0))
			candidates+=visited.size()
			selected+=expected.size()
			var fallback:Array[Vector3]=view.fallback_scenery_points(cells,boundary,false,view.landscape_seed())
			if fallback!=expected:failures.append("fallback ordering or coordinates mismatch "+str(biome)+":"+str(layout))
			checks+=1
			if not view.fallback_scenery_points(cells,boundary,true,view.landscape_seed()).is_empty():failures.append("authored biome spawned redundant clusters")
			checks+=1
			if cells.is_empty() or boundary.is_empty() or fallback.size()>visited.size():failures.append("fixture or count invalid")
			checks+=1
	if candidates<=0 or selected<=0:failures.append("no fallback coverage")
	checks+=1
	# A32: all three botanical patch families, deterministic spatial grouping,
	# including negative world coordinates and changed layout seeds.
	var patch_checks:int=0
	for seed in [0,1,17,431]:
		var variants:Dictionary={}
		for by in range(-4,5):
			for bx in range(-4,5):
				var corner:=Vector2i(bx*3,by*3)
				var variant:int=view.woods_patch_variant(corner,seed)
				variants[variant]=true
				for y in range(3):
					for x in range(3):
						if view.woods_patch_variant(corner+Vector2i(x,y),seed)!=variant:
							failures.append("incoherent Woods patch")
						patch_checks+=1
		if variants.size()!=3:failures.append("missing Woods patch family")
		patch_checks+=1
	print("KINDRIA_WOODS_PATCHES checks=",patch_checks," failures=",failures.size())
	# A33.3: depth profile is monotonic, bounded and clamped outside authored bands.
	var previous:Vector2=view.woods_depth_profile(-10)
	var depth_checks:int=0
	for distance in range(-9,25):
		var profile:Vector2=view.woods_depth_profile(distance)
		if profile.x<.8599 or profile.x>1.0001 or profile.y<.8199 or profile.y>1.1201:
			failures.append("Woods depth outside budget")
		depth_checks+=1
		if profile.x<previous.x or profile.y<previous.y:
			failures.append("Woods depth non-monotonic")
		depth_checks+=1
		if profile!=view.woods_depth_profile(clampi(distance,2,9)):
			failures.append("Woods depth clamp mismatch")
		depth_checks+=1
		previous=profile
	if not view.woods_depth_profile(2).is_equal_approx(Vector2(.86,.82)):
		failures.append("Woods near layer mismatch")
	depth_checks+=1
	if not view.woods_depth_profile(9).is_equal_approx(Vector2(1.0,1.12)):
		failures.append("Woods far layer mismatch")
	depth_checks+=1
	print("KINDRIA_WOODS_DEPTH checks=",depth_checks," failures=",failures.size())
	# A33.4: sample all 1,440 minutes, including midnight wrap and key hours.
	var clock_checks:int=0
	var previous_energy:Vector4=view.daylight_profile(0.0).energy
	for minute in range(1440):
		var hour:float=float(minute)/60.0
		var daylight:Dictionary=view.daylight_profile(hour)
		var energy:Vector4=daylight.energy
		if energy.x<.2699 or energy.x>1.0001 or energy.y<.9999 or energy.z<.9999:
			failures.append("daylight energy outside visibility bounds")
		clock_checks+=1
		if absf(energy.x-previous_energy.x)>.02 or absf(energy.y-previous_energy.y)>.02:
			failures.append("daylight minute discontinuity")
		clock_checks+=1
		if daylight!=view.daylight_profile(hour+24.0):
			# Floats at wrap can round by a few ulps; compare interpolated values.
			var wrapped:Dictionary=view.daylight_profile(hour+24.0)
			var wrapped_energy:Vector4=wrapped.energy
			var tint:Color=daylight.sun
			if not energy.is_equal_approx(wrapped_energy) or not tint.is_equal_approx(wrapped.sun):
				failures.append("daylight wrap mismatch")
		clock_checks+=1
		previous_energy=energy
	var midday:Vector4=view.daylight_profile(12.0).energy
	var morning:Vector4=view.daylight_profile(8.0).energy
	var dusk:Vector4=view.daylight_profile(18.5).energy
	var midnight:Vector4=view.daylight_profile(0.0).energy
	if not (midday.x>morning.x and morning.x>dusk.x and dusk.x>midnight.x):
		failures.append("daylight key hours indistinct")
	clock_checks+=1
	if not midnight.is_equal_approx(view.daylight_profile(24.0).energy):
		failures.append("daylight midnight seam")
	clock_checks+=1
	print("KINDRIA_LOCAL_DAYLIGHT checks=",clock_checks," failures=",failures.size())
	# A33.5: atmosphere weights remain bounded, smooth and periodic.
	var atmosphere_checks:int=0
	var previous_air:Vector4=preload("res://local_daylight.gd").atmosphere(0.0)
	for minute in range(1440):
		var hour:float=float(minute)/60.0
		var air:Vector4=preload("res://local_daylight.gd").atmosphere(hour)
		if air.x<0.0 or air.x>1.0 or air.y<0.0 or air.y>1.0 or air.z<0.0 or air.z>1.0 or air.w<0.0 or air.w>1.0:
			failures.append("atmosphere weights out of bounds")
		atmosphere_checks+=1
		if not is_equal_approx(air.x+air.y,1.0) or not is_equal_approx(air.y,air.w):
			failures.append("atmosphere day/night mismatch")
		atmosphere_checks+=1
		if (air-previous_air).length()>.025:
			failures.append("atmosphere minute discontinuity")
		atmosphere_checks+=1
		previous_air=air
	var midnight_air:Vector4=preload("res://local_daylight.gd").atmosphere(0.0)
	var noon_air:Vector4=preload("res://local_daylight.gd").atmosphere(12.0)
	var dawn_air:Vector4=preload("res://local_daylight.gd").atmosphere(5.0)
	if not midnight_air.is_equal_approx(Vector4(1,0,0,0)) or not noon_air.is_equal_approx(Vector4(0,1,0,1)) or not is_equal_approx(dawn_air.z,1.0):
		failures.append("atmosphere key hours mismatch")
	atmosphere_checks+=1
	if not midnight_air.is_equal_approx(preload("res://local_daylight.gd").atmosphere(24.0)):
		failures.append("atmosphere midnight seam")
	atmosphere_checks+=1
	print("KINDRIA_LOCAL_ATMOSPHERE checks=",atmosphere_checks," failures=",failures.size())
	# A34.2: audio mix follows local time, with three short bounded PCM clips.
	var soundscape=preload("res://woods_soundscape.gd")
	var sound_checks:int=0
	for minute in range(1440):
		var hour:float=float(minute)/60.0
		var mix_value:Vector3=soundscape.mix_for_hour(hour)
		if mix_value.x<.0899 or mix_value.x>.1151 or mix_value.y<0.0 or mix_value.y>.1201 or mix_value.z<0.0 or mix_value.z>.0801:
			failures.append("nature mix outside budget")
		sound_checks+=1
		if not mix_value.is_equal_approx(soundscape.mix_for_hour(hour+24.0)):
			failures.append("nature mix midnight discontinuity")
		sound_checks+=1
	var noon_mix:Vector3=soundscape.mix_for_hour(12.0)
	var night_mix:Vector3=soundscape.mix_for_hour(21.0)
	if noon_mix.y<=night_mix.y or noon_mix.z>=night_mix.z:
		failures.append("nature mix missing day/night difference")
	sound_checks+=1
	for kind in range(3):
		var clip:AudioStreamWAV=soundscape.make_clip(kind)
		var samples:PackedByteArray=clip.data
		if clip.mix_rate!=16000 or samples.size()<=0 or samples.size()>(256000 if kind==0 else 64000):
			failures.append("nature clip budget")
		sound_checks+=1
		if (kind==0 and abs(samples.decode_s16(0)-samples.decode_s16(samples.size()-2))>8192) or (kind!=0 and (abs(samples.decode_s16(0))>128 or abs(samples.decode_s16(samples.size()-2))>128)):
			failures.append("nature clip seam")
		sound_checks+=1
		var peak:int=0
		for i in range(0,samples.size(),2):
			peak=maxi(peak,abs(samples.decode_s16(i)))
		if peak<=0 or peak>27854:
			failures.append("nature clip silence or clipping")
		sound_checks+=1
		if (clip.loop_mode==AudioStreamWAV.LOOP_FORWARD)!=(kind==0):
			failures.append("nature loop mode")
		sound_checks+=1
	print("KINDRIA_NATURE_AUDIO checks=",sound_checks," failures=",failures.size())
	# A34.3: never exceed eight shafts and eight fog cards.
	var mist_checks:int=0
	for shafts in range(-2,19):
		for mist in range(-2,19):
			var actual:int=view.woods_atmosphere_slot_count(shafts,mist)
			if actual!=clampi(shafts,0,8)+clampi(mist,0,8) or actual<0 or actual>16:
				failures.append("Woods atmosphere slot budget")
			mist_checks+=1
	print("KINDRIA_WOODS_ATMOSPHERE_BUDGET checks=",mist_checks," failures=",failures.size())
	print("KINDRIA_SCENERY_FALLBACK layouts=384 candidates=",candidates," clusters=",selected," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free()
	quit(0 if failures.is_empty() else 1)
