extends SceneTree
const VFX=preload("res://combat_vfx_3d.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var renderer=VFX.new()
	root.add_child(renderer)
	await process_frame
	for id in VFX.MOVE_STYLE:
		var samples:Array[int]=[]
		var peak:int=0
		for i in range(60):
			var t:float=0.01+float(i)/60.0*0.98
			var target:=Vector3(1.4,0.58,0)
			var cast:Dictionary={"id":id,"duration":0.5,"age":0.5*t,"profile":{"impact":0.55},"points":[Vector3(0,0.58,0),target],"confirmed_targets":[target]}
			var start:int=Time.get_ticks_usec()
			var stats:Dictionary=renderer.render_casts([cast])
			samples.append(Time.get_ticks_usec()-start)
			peak=maxi(peak,int(stats.vertex_count))
		samples.sort()
		print("VFX_HOST_CPU_SAMPLE id=",id," samples=60 peak_vertices=",peak," p50_usec=",samples[30]," p95_usec=",samples[57]," renderer=headless_dummy physical_android=false")
	renderer.queue_free()
	quit()
