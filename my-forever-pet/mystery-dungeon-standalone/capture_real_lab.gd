extends SceneTree
func _initialize()->void:
	call_deferred("capture")
func capture()->void:
	root.size=Vector2i(540,960)
	var lab=load("res://lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	if not lab.ready_to_play or lab.fixture_mode or lab.meshes.size()!=7:
		printerr("REAL_CAPTURE_START_FAILED")
		quit(1)
		return
	var count:int=0
	var triangles:int=0
	var report=JSON.parse_string(FileAccess.get_file_as_string("res://assets/asset-manifest.json"))
	for row in report.models:
		var key:String=str(row.file).get_basename()
		var actual:int=0
		for part in lab.meshes[key]:
			var mesh:Mesh=part.mesh
			actual+=mesh.get_faces().size()/3
			for i in range(mesh.get_surface_count()):
				var mat=mesh.surface_get_material(i)
				if not mat is BaseMaterial3D or mat.albedo_texture==null:
					printerr("MISSING_REAL_MATERIAL ",key)
					quit(2)
					return
		if actual!=int(row.triangles):
			printerr("REAL_TRIANGLE_MISMATCH ",key," ",actual)
			quit(3)
			return
		triangles+=actual
		count+=1
	print("KINDRIA_REAL_MESH_PASS models=",count," triangles=",triangles)
	for i in range(lab.ANGLES.size()):
		lab.angle_index=i
		lab.update_camera_label()
		lab.camera_follow(true)
		await process_frame
		await RenderingServer.frame_post_draw
		var img:Image=root.get_texture().get_image()
		if img.is_empty() or img.save_png("/tmp/md-preview-%d.png"%i)!=OK:
			quit(4)
			return
		print("KINDRIA_CAPTURE angle=",lab.ANGLES[i]," placements=",lab.placement_count)
	quit(0)
