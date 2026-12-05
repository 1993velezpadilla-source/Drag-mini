extends SceneTree
func _initialize()->void:
	call_deferred("test")
func test()->void:
	var lab=load("res://lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	if not lab.ready_to_play or lab.placement_count<=0:
		printerr("LAB_START_FAILED")
		quit(1)
		return
	var checks:int=0
	var initial_cells:Dictionary=lab.run.cells.duplicate()
	var initial_turn:int=lab.run.turns
	var initial_count:int=lab.placement_count
	var initial_hero=lab.hero
	for h in range(3):
		lab.cycle_wall_height()
		if lab.run.cells!=initial_cells or lab.run.turns!=initial_turn or lab.placement_count!=initial_count or lab.hero!=initial_hero:
			quit(16);return
		for j in range(lab.wall_nodes.size()):
			var mm:MultiMesh=lab.wall_nodes[j].multimesh
			var poses:Array=lab.wall_base_poses[j]
			var layers:int=lab.wall_height_index+1
			if lab.fixture_mode:
				if mm.visible_instance_count!=layers*poses.size():quit(17);return
				continue
			var node:MultiMeshInstance3D=lab.wall_core_nodes[j]
			if not is_instance_valid(node):quit(17);return
			var cm:MultiMesh=node.multimesh
			var repeats:int=(layers-1)*2
			if mm.visible_instance_count!=poses.size() or cm.visible_instance_count!=repeats*poses.size():
				quit(17);return
			for k in range(poses.size()):
				var expected:Transform3D=lab.height_adjusted(poses[k],1.35)
				var full:AABB=expected*mm.mesh.get_aabb()
				var core:AABB=expected*cm.mesh.get_aabb()
				var step:float=core.size.y*.94
				for layer in range(repeats):
					var ct:Transform3D=expected
					ct.origin.y+=full.position.y-core.position.y+layer*step
					if not cm.get_instance_transform(layer*poses.size()+k).is_equal_approx(ct):
						quit(17);return
					checks+=1
				expected.origin.y+=repeats*step
				if not mm.get_instance_transform(k).is_equal_approx(expected):
					quit(17);return
				checks+=1
		checks+=1
	print("KINDRIA_TALL_WALLS_PASS presets=3 grid_unchanged=true")
	var measured:Array[float]=[]
	var first_index:int=lab.angle_index
	if lab.ANGLES!=[15.0,22.0,30.0,48.0,68.0,8.0]:
		printerr("CAMERA_PRESET_MISMATCH")
		quit(8);return
	checks+=1
	for i in range(lab.ANGLES.size()):
		lab.cycle_angle()
		if not lab.cam.global_transform.is_finite():quit(1);return
		checks+=1
		if lab.angle_index==lab.ADVENTURE_INDEX:
			if lab.cam.projection!=Camera3D.PROJECTION_PERSPECTIVE or lab.cam.is_position_behind(lab.hero.global_position):
				quit(10);return
			if not lab.camera_button.text.contains("Adventure") or not lab.orbit_controls.visible:
				quit(11);return
			var old_turn:int=lab.run.turns
			var old_player:Vector2i=lab.run.player
			var original_heading:int=lab.view_heading
			for h in range(8):
				lab.rotate_view(1)
				if not lab.cam.global_transform.is_finite() or not lab.camera_floor_clear(lab.cam.position):
					quit(12);return
				if lab.cam.is_position_behind(lab.hero.global_position):
					quit(13);return
				checks+=1
			if lab.view_heading!=original_heading or lab.run.turns!=old_turn or lab.run.player!=old_player:
				quit(14);return
			checks+=3
			continue
		if lab.cam.projection!=Camera3D.PROJECTION_ORTHOGONAL or lab.orbit_controls.visible:
			quit(15);return
		checks+=1
		var forward:Vector3=-lab.cam.global_transform.basis.z
		var actual:float=rad_to_deg(asin(clampf(-forward.y,-1.0,1.0)))
		if absf(actual-float(lab.ANGLES[lab.angle_index]))>.01:
			printerr("CAMERA_ANGLE_MISMATCH ",actual)
			quit(5);return
		checks+=1
		var view_size:Vector2=root.get_visible_rect().size
		var screen:Vector2=lab.cam.unproject_position(lab.hero.global_position)
		if absf(screen.x/view_size.x-.5)>.005 or absf(screen.y/view_size.y-lab.HERO_SCREEN_Y)>.005:
			printerr("CAMERA_ANCHOR_MISMATCH ",screen," ",view_size)
			quit(6);return
		checks+=1
		if not lab.camera_button.text.contains(str(int(lab.ANGLES[lab.angle_index]))):
			quit(7);return
		checks+=1
		measured.append(actual)
	if lab.angle_index!=first_index or measured.size()!=5:
		printerr("CAMERA_CYCLE_MISMATCH")
		quit(9);return
	checks+=1
	print("KINDRIA_CAMERA_PASS measured=",measured," hero_anchor=",lab.HERO_SCREEN_Y," perspective_orbit=true")
	for i in range(8):
		lab.restart(943+i)
		var before:Vector2i=lab.run.player
		var moved:bool=false
		for d in lab.run.DIR8:
			if lab.run.step_clear(before,d) and lab.run.enemy_at(before+d)<0 and lab.run.ally_at(before+d)<0:
				moved=lab.move_direction(d)
				if not moved or lab.run.player!=before+d:quit(2);return
				checks+=1
				break
		if not moved:quit(3);return
		lab.strike()
		checks+=1
		if not lab.run.finished and lab.run.stairs_available():
			var floor_before:int=lab.run.floor_number
			lab.run.player=lab.run.stairs
			lab.descend()
			if lab.run.floor_number!=floor_before+1:quit(4);return
			checks+=1
	if lab.fixture_mode:
		print("KINDRIA_LAB_FIXTURE_PASS checks=",checks," REAL_ASSETS=false")
	else:
		print("KINDRIA_LAB_REAL_ASSETS_PASS checks=",checks," REAL_ASSETS=true")
	quit(0)
