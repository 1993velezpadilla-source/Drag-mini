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
	var measured:Array[float]=[]
	var first_index:int=lab.angle_index
	if lab.ANGLES!=[15.0,22.0,30.0,48.0,68.0]:
		printerr("CAMERA_PRESET_MISMATCH")
		quit(8);return
	checks+=1
	for i in range(lab.ANGLES.size()):
		lab.cycle_angle()
		if not lab.cam.global_transform.is_finite():quit(1);return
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
	print("KINDRIA_CAMERA_PASS measured=",measured," hero_anchor=",lab.HERO_SCREEN_Y)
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
