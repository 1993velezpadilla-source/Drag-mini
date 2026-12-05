extends SceneTree
func _initialize()->void:
	call_deferred("run_diagnostic")

func run_diagnostic()->void:
	root.size=Vector2i(540,960)
	var lab=load("res://lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	if not lab.ready_to_play or lab.fixture_mode:
		quit(1);return
	lab.angle_index=lab.ANGLES.find(48.0)
	lab.update_camera_label()
	var initial:Dictionary=lab.run.cells.duplicate()
	var original_count:int=lab.placement_count
	var mats:Dictionary={}
	for parts in lab.meshes.values():
		for part in parts:
			var mesh:Mesh=part.mesh
			for i in range(mesh.get_surface_count()):
				var mat=mesh.surface_get_material(i)
				if mat is BaseMaterial3D:
					mats[mat]=mat.normal_enabled
	var cases=[
		{"name":"baseline","height":1.0,"shadows":true,"normals":true},
		{"name":"height_only","height":1.35,"shadows":true,"normals":true},
		{"name":"no_shadows","height":1.35,"shadows":false,"normals":true},
		{"name":"no_normal_map","height":1.35,"shadows":true,"normals":false},
		{"name":"albedo_lit_only","height":1.35,"shadows":false,"normals":false}
	]
	for c in cases:
		lab.wall_height_multiplier=c.height
		lab.sun_light.shadow_enabled=c.shadows
		for mat in mats:
			mat.normal_enabled=bool(mats[mat]) and bool(c.normals)
		lab.rebuild_floor()
		lab.refresh()
		if lab.run.cells!=initial or lab.placement_count!=original_count:
			printerr("DIAGNOSTIC_CHANGED_GAMEPLAY_GRID")
			quit(2);return
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		var image:Image=root.get_texture().get_image()
		if image.is_empty() or image.save_png("/tmp/md-diagnostic-%s.png"%c.name)!=OK:
			quit(3);return
		print("KINDRIA_WALL_DIAGNOSTIC ",c.name," placements=",lab.placement_count)
	print("KINDRIA_WALL_DIAGNOSTICS_PASS cases=5 grid_unchanged=true")
	quit(0)
