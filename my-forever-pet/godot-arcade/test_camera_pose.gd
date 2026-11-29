extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")

func _initialize()->void:
	call_deferred("verify_camera")

func verify_camera()->void:
	var view:=Dungeon.new()
	var optimized:=Camera3D.new()
	var reference:=Camera3D.new()
	root.add_child(optimized);root.add_child(reference)
	view.camera=optimized
	var failures:Array[String]=[]
	var checks:int=0
	var expected_writes:int=0
	var expected_skips:int=0
	var last_position:=Vector3.ZERO
	var last_target:=Vector3.ZERO
	var initialized:bool=false
	for frame in range(960):
		view.elapsed=float(frame)/60.0
		var focus:=Vector3(7.0,.18,-.48)
		var shake:float=0.0
		var shift:=Vector3.ZERO
		if frame>=600 and frame<720:focus+=Vector3(float(frame-600)*.025,0,float(frame-600)*.01)
		if frame>=720 and frame<840:shake=.1*(1.0-float(frame-720)/120.0)
		if frame>=840 and frame<900:shift=Vector3(.06,0,-.04)*sin(float(frame-840)*.05)
		var force:bool=frame==0 or frame==930
		var next_position:Vector3=focus+Dungeon.DUNGEON_CAMERA_OFFSET+Vector3(sin(view.elapsed*61.0)*shake,0,cos(view.elapsed*73.0)*shake*.45)+shift
		var next_target:Vector3=focus+shift
		reference.position=next_position
		reference.look_at(next_target)
		var expected:bool=force or not initialized or next_position!=last_position or next_target!=last_target
		var wrote:bool=view.update_dungeon_camera(focus,shake,shift,force)
		if expected:expected_writes+=1
		else:expected_skips+=1
		if wrote!=expected:failures.append("unexpected camera submission at "+str(frame))
		if not optimized.transform.is_equal_approx(reference.transform):failures.append("camera transform mismatch at "+str(frame))
		checks+=2
		initialized=true;last_position=next_position;last_target=next_target
	if view.camera_pose_writes!=expected_writes or view.camera_pose_skips!=expected_skips:failures.append("submission counter mismatch")
	checks+=1
	if expected_skips<650:failures.append("idle submissions not eliminated")
	checks+=1
	if not view.update_dungeon_camera(last_target,0.0,Vector3.ZERO,true):failures.append("forced floor reset skipped")
	checks+=1
	print("KINDRIA_CAMERA_REGRESSION frames=960 writes=",expected_writes," skips=",expected_skips," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free();optimized.free();reference.free()
	quit(0 if failures.is_empty() else 1)
