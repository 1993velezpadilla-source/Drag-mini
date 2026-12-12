extends SceneTree
# Audition original launch and confirmed-result Foley against the 24 fps review.
# This dry mono stem deliberately excludes room ambience and device spatialization.
const Dungeon = preload("res://dungeon_view.gd")
const RATE := 22050
const FPS := 24.0

func add_voice(mix: PackedFloat32Array, clip: AudioStreamWAV, start: int, end: int, gain: float) -> void:
	var bytes := clip.data
	var count := mini(bytes.size()/2,end-start)
	for i in range(count):
		var fade := minf(1.0,float(end-start-i-1)/64.0)
		mix[start+i] += float(bytes.decode_s16(i*2))/32768.0*gain*fade

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1: quit(2); return
	var folder := args[0]
	var capture = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("capture.json")))
	if not capture is Dictionary or capture.get("playback")!="1x" or capture.get("gallery_crops",true):
		push_error("Expected a realtime motion capture"); quit(2); return
	var frames := 0
	for move in capture.moves: frames += int(move.frames)
	var mix := PackedFloat32Array()
	mix.resize(ceili(frames*RATE/FPS))
	var view := Dungeon.new()
	for move in capture.moves:
		var start := roundi(float(move.first_frame)*RATE/FPS)
		var end := mini(mix.size(),roundi(float(move.first_frame+move.frames)*RATE/FPS))
		var contact := roundi(float(move.first_frame+move.contact_frame)*RATE/FPS)
		add_voice(mix,view.combat_sound(move.id,"launch",0),start,end,0.53)
		if move.id!="eos_254":
			var phase := "status" if move.category=="status" else "impact"
			add_voice(mix,view.combat_sound(move.id,phase,0),contact,end,0.72)
	view.free()
	var bytes := PackedByteArray()
	bytes.resize(mix.size()*2)
	for i in range(mix.size()):
		bytes.encode_s16(i*2,roundi(clampf(mix[i],-0.97,0.97)*32767.0))
	var stem := AudioStreamWAV.new()
	stem.format = AudioStreamWAV.FORMAT_16_BITS
	stem.mix_rate = RATE
	stem.data = bytes
	var error := stem.save_to_wav(folder.path_join("review-foley.wav"))
	print("KINDRIA_REVIEW_FOLEY moves=",capture.moves.size()," frames=",frames," error=",error)
	quit(0 if error==OK else 1)
