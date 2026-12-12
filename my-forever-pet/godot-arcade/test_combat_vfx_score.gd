extends SceneTree

const Dungeon = preload("res://dungeon_view.gd")
const Score = preload("res://combat_vfx_score.gd")
const VFX = preload("res://combat_vfx_3d.gd")

func _initialize() -> void:
	var view := Dungeon.new()
	view.fx_audio_pack_checked = true
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--audio-dir="): output = arg.trim_prefix("--audio-dir=")
	if not output.is_empty() and DirAccess.make_dir_recursive_absolute(output)!=OK:
		view.free()
		quit(2)
		return
	var families := {}
	var cues := {}
	var failures: Array[String] = []
	for id in VFX.MOVE_STYLE:
		var recipe: Dictionary = VFX.MOVE_STYLE[id]
		var family: String = recipe.family
		if not families.has(family): families[family] = {}
		if not Score.MOVES.has(id):
			failures.append("Missing move score: "+id)
			continue
		var score: Vector3i = Score.MOVES[id]
		if families[family].has(score): failures.append("Repeated silhouette, motion and layout: "+id)
		families[family][score] = id
		for phase in ["launch","status" if recipe.category=="status" else "impact"]:
			var clip := view.combat_sound(id,phase,0)
			if not output.is_empty() and clip.save_to_wav(output.path_join(id+"-"+phase+".wav"))!=OK:
				failures.append("Could not export cue: "+id+" "+phase)
			var data: PackedByteArray = clip.data
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(data)
			var fingerprint := digest.finish().hex_encode()
			if cues.has(fingerprint): failures.append("Duplicate PCM: "+id+" "+phase)
			cues[fingerprint] = true
			var energy := 0.0
			for offset in range(0,data.size(),2):
				energy += pow(float(data.decode_s16(offset))/32768.0,2)
			if energy < 0.000025*(data.size()/2) or data.decode_s16(0)!=0 or data.decode_s16(data.size()-2)!=0:
				failures.append("Silent cue or nonzero endpoint: "+id+" "+phase)
	if Score.MOVES.size()!=VFX.MOVE_STYLE.size(): failures.append("Score/catalog mismatch")
	view.free()
	for failure in failures: push_error(failure)
	print("KINDRIA_SCORED_MOVES moves=", Score.MOVES.size(), " families=",families.size()," cues=",cues.size()," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
