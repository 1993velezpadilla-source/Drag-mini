extends SceneTree
# CPU mesh-submission measurement only. Synthetic concurrent fixtures do not
# measure gameplay, GPU cost, physical Android frame pacing or sustained load.
const VFX = preload("res://combat_vfx_3d.gd")
const World = preload("res://combat_vfx_world_reactions.gd")
const IDS: Array[String] = ["eos_053","eos_308","eos_129","eos_219","eos_162","eos_291","eos_537","eos_093","eos_259","eos_270","eos_008","eos_332","eos_353","eos_241","eos_508","eos_530","eos_216","eos_436","eos_475","lib_fairy_3"]
const SAMPLES: int = 96
const WARMUPS: int = 16
var output: String = "user://vfx-cpu-benchmark.json"
var source_commit: String = "unspecified"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		if arg.begins_with("--source="): source_commit = arg.trim_prefix("--source=")
	call_deferred("measure")

func fixtures(ids: Array[String]) -> Array:
	var result: Array = []
	for i in range(ids.size()):
		var cell: Vector3 = Vector3(float(i%4)*1.4,0.58,float(i/4)*1.4)
		result.append({"id":ids[i],"age":0.39,"duration":0.6,"profile":{"impact":0.55},
			"points":[cell,cell+Vector3.RIGHT*1.4],"confirmed_targets":[cell+Vector3.RIGHT*1.4]})
	return result

func measure() -> void:
	var renderer = VFX.new()
	root.add_child(renderer)
	await process_frame
	var crowd_ids: Array[String] = []
	for i in range(32): crowd_ids.append(IDS[i%IDS.size()])
	var surf_ids: Array[String] = ["eos_219"]
	var cases: Dictionary = {"single_surf":fixtures(surf_ids), "eighteen_family_20_casts":fixtures(IDS), "synthetic_32_casts_with_ground_feedback":fixtures(crowd_ids)}
	var results: Array[Dictionary] = []
	var failures: int = 0
	for name in cases:
		var scheduler = World.new()
		if str(name)=="synthetic_32_casts_with_ground_feedback":
			for i in range(32):
				var id: String = crowd_ids[i]
				scheduler.queue_wave(id,VFX.family_for_move(id),i%3,{Vector2i(i%4,i/4):{"damage":1}})
		var times: Array[int] = []
		var peak_vertices: int = 0
		for i in range(WARMUPS+SAMPLES):
			var start: int = Time.get_ticks_usec()
			var stats: Dictionary = renderer.render_casts(cases[name],scheduler.active_events())
			var elapsed: int = Time.get_ticks_usec()-start
			if i>=WARMUPS: times.append(elapsed)
			peak_vertices=maxi(peak_vertices,int(stats.vertex_count))
			if int(stats.vertex_count)>VFX.MAX_VERTICES_PER_FRAME: failures+=1
		times.sort()
		results.append({"case":name,"casts":cases[name].size(),"ground_waves":scheduler.active_events().size(),
			"samples":SAMPLES,"warmups":WARMUPS,"cpu_submit_median_ms":float(times[SAMPLES/2])/1000.0,
			"cpu_submit_p95_ms":float(times[ceili(float(SAMPLES)*0.95)-1])/1000.0,
			"cpu_submit_max_ms":float(times[-1])/1000.0,"peak_vertices":peak_vertices})
	var report: Dictionary = {"render_source_commit":source_commit,"engine":Engine.get_version_info().string,
		"cpu":OS.get_processor_name(),"display_driver":DisplayServer.get_name(),"scope":"CPU procedural mesh assembly and submission only; synthetic fixtures",
		"gpu_measured":false,"physical_android":false,"sustained_thermal_test":false,"results":results,"failures":failures}
	var file: FileAccess = FileAccess.open(output,FileAccess.WRITE)
	if file==null: push_error("Benchmark output could not be opened");quit(2);return
	file.store_string(JSON.stringify(report,"\t"));file.close()
	print("KINDRIA_VFX_CPU_MEASURE cases=",results.size()," samples_per_case=",SAMPLES," physical_android=false failures=",failures)
	renderer.queue_free()
	quit(0 if failures==0 else 1)
