extends SceneTree
# Regression for the confirmed impact phase which previously lost the funnel.
const VFX=preload("res://combat_vfx_3d.gd")
const FireAudio=preload("res://combat_fire_audio.gd")
func _initialize()->void:call_deferred("audit")
func audit()->void:
	var renderer=VFX.new();root.add_child(renderer)
	await process_frame
	var failures:Array[String]=[]
	for id in ["eos_162","lib_fairy_3","eos_053","eos_291","eos_262","eos_157","eos_278","eos_230","eos_292","eos_276","eos_522","eos_517","eos_272","eos_041","eos_519","eos_524","lib_fire_2","alt_nova_wisp","lib_fire_3","lib_fire_1","nova_bolt","eos_052","eos_149","eos_047","eos_223"]:
		renderer.impact_visuals.clear()
		var target=Vector3(1.4,0.58,0)
		var burst:Dictionary={"id":id,"profile":{"impact":0.48},"points":[Vector3(0,0.58,0),target]}
		var life:float=VFX.AUTHORED_IMPACT_LIFETIMES[id]
		renderer.queue_confirmed_impact(burst,[target],life*0.5)
		var stats:Dictionary=renderer.render_casts([])
		var mesh:ArrayMesh=renderer.render_meshes[VFX.family_for_move(id)]
		if mesh.get_surface_count()!=1:failures.append("confirmed impact disappeared: "+id);continue
		var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lo=Vector3(INF,INF,INF);var hi=Vector3(-INF,-INF,-INF)
		for v in vertices:lo=lo.min(v);hi=hi.max(v)
		if id=="eos_162" and hi.y<0.95:failures.append("midlife confirmed funnel lost its vertical volume")
		if id=="lib_fairy_3" and maxf(hi.x-lo.x,hi.z-lo.z)<1.0:failures.append("lunar fragments collapsed into the old small crown")
		if id in ["eos_053","eos_291"] and hi.y-lo.y<0.30:failures.append("fire impact lost vertical flame volume: "+id)
		if int(stats.vertex_count)>VFX.MAX_VERTICES_PER_FAMILY:failures.append("impact exceeded its family budget")
		renderer.advance_impacts(life)
		renderer.render_casts([])
		if renderer.has_pending_impacts() or mesh.get_surface_count()!=0:failures.append("impact geometry survived expiry")
	var cue_hashes: Dictionary = {}
	var audio_dir: String = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fire-audio-dir="):audio_dir=arg.trim_prefix("--fire-audio-dir=")
	if not audio_dir.is_empty() and DirAccess.make_dir_recursive_absolute(audio_dir)!=OK:failures.append("cannot create fire listening review directory")
	for id in FireAudio.STATUS_IDS:
		if FireAudio.has_cue(id,"impact") or not FireAudio.has_cue(id,"status"):failures.append("invalid status cue routing: "+id)
	for id in VFX.MOVE_STYLE:
		if VFX.family_for_move(id)=="fire" and not FireAudio.CUE_DURATIONS.has(id):failures.append("missing Fire Foley: "+id)
	var design_names: Dictionary = {}
	for id in FireAudio.CUE_DURATIONS:
		var design: String = VFX.art_design_for_move(id)
		if design.is_empty() or design_names.has(design):failures.append("missing/duplicate fire choreography: "+id)
		design_names[design] = true
		for phase in ["launch",FireAudio.finish_phase(id)]:
			for variant in range(3):
				var pcm: PackedByteArray = FireAudio.render(id,phase,variant)
				var key: String = id+":"+phase+":"+str(variant)
				var h: int = hash(pcm)
				if pcm.size()<4000 or pcm.decode_s16(0)!=0 or pcm.decode_s16(pcm.size()-2)!=0:failures.append("invalid fire PCM: "+key)
				if cue_hashes.has(h):failures.append("duplicate fire waveform: "+key)
				cue_hashes[h] = key
				var peak: int = 0
				for offset in range(0,pcm.size(),2):peak=maxi(peak,absi(pcm.decode_s16(offset)))
				if peak<1000 or peak>32000:failures.append("silent or clipped fire cue: "+key)
				if hash(FireAudio.render(id,phase,variant))!=h:failures.append("nondeterministic fire cue: "+key)
				if not audio_dir.is_empty():
					var wav := AudioStreamWAV.new()
					wav.format=AudioStreamWAV.FORMAT_16_BITS
					wav.mix_rate=22050
					wav.stereo=false
					wav.data=pcm
					if wav.save_to_wav(audio_dir.path_join(id+"_"+phase+"_"+str(variant)+".wav"))!=OK:failures.append("cannot export fire listening cue: "+key)
	print("KINDRIA_FIRE_FOLEY cues=",cue_hashes.size()," designs=",design_names.size()," failures=",failures.size())
	print("KINDRIA_VFX_PRESENCE impacts=25 midlife=true failures=",failures.size())
	for failure in failures:push_error(failure)
	renderer.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
