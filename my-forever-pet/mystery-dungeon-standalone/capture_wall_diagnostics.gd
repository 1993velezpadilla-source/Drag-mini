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
	lab.angle_index=lab.ADVENTURE_INDEX
	lab.update_camera_label()
	for layers in [1,2,3]:
		lab.wall_height_multiplier=1.35*layers
		lab.apply_wall_layers()
		lab.refresh()
		var core_count:int=0
		for j in range(lab.wall_nodes.size()):
			var node=lab.wall_core_nodes[j]
			if not is_instance_valid(node):
				printerr("MISSING_REAL_CORE")
				quit(4);return
			var expected:int=(layers-1)*2*lab.wall_base_poses[j].size()
			if node.multimesh.visible_instance_count!=expected or lab.wall_nodes[j].multimesh.visible_instance_count!=lab.wall_base_poses[j].size():
				quit(5);return
			core_count+=expected
		if lab.run.cells!=initial or lab.placement_count!=original_count:
			quit(6);return
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		var image:Image=root.get_texture().get_image()
		if image.is_empty() or image.save_png("/tmp/md-diagnostic-adventure-x%d.png"%layers)!=OK:
			quit(7);return
		print("KINDRIA_ADVENTURE_CORE_PASS layers=",layers," extensions=",core_count)
	print("KINDRIA_WALL_DIAGNOSTICS_PASS cases=5 grid_unchanged=true")
	quit(0)
