extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")

func _initialize()->void:
	call_deferred("verify_preflight")

func verify_preflight()->void:
	var view:=Dungeon.new()
	var reference:=Dungeon.new()
	var camera:=Camera3D.new()
	root.add_child(camera)
	view.camera=camera
	view.fx_particle_batch_enabled=true
	var failures:Array[String]=[]
	var checks:int=0
	var short_frames:int=0
	var limit:int=Dungeon.FX_PARTICLE_BATCH_MIN
	for i in range(limit+2):
		var particle:=Sprite3D.new()
		root.add_child(particle)
		particle.hide()
		view.combat_particles.append(particle)
	for frame in range(720):
		var count:int=frame%(limit+2)
		# All sprites are invisible, so legacy batching never forms a group.
		# Alternate counts on either side of the minimum and reset cooldown.
		view.fx_cast_particles_used=count
		if frame%53==0:
			view.fx_particle_cooldown=0;reference.fx_particle_cooldown=0
		var should_probe:bool=reference.fx_particle_cooldown==0
		if reference.fx_particle_cooldown>0:
			reference.fx_particle_cooldown-=1
			reference.fx_particle_cooldown_skips+=1
		else:
			var keys:Array[int]=[]
			if reference.particle_batch_preflight(keys):failures.append("empty preflight grouped")
			reference.fx_particle_preflight_skips+=1
			reference.particle_batch_adapt(0)
		if should_probe and count<limit:short_frames+=1
		view.update_particle_batches()
		if view.fx_particle_cooldown!=reference.fx_particle_cooldown or view.fx_particle_no_gain_frames!=reference.fx_particle_no_gain_frames:failures.append("adaptive state mismatch "+str(frame))
		checks+=1
		if view.fx_particle_preflight_skips!=reference.fx_particle_preflight_skips or view.fx_particle_cooldown_skips!=reference.fx_particle_cooldown_skips:failures.append("skip accounting mismatch "+str(frame))
		checks+=1
		if view.fx_particle_batch_used!=0 or view.fx_particle_batched_count!=0:failures.append("invisible sprite grouped")
		checks+=1
		if view.particle_batch_has_capacity(count)!=(count>=limit):failures.append("capacity gate mismatch")
		checks+=1
	# Enumerate small pools and every eligibility/texture assignment.
	for count in range(limit):
		for mask in range(int(pow(3,count))):
			var keys:Array[int]=[]
			var value:int=mask
			for i in range(count):
				keys.append(value%3-1);value=int(value/3)
			if view.particle_batch_preflight(keys):failures.append("subthreshold pool incorrectly grouped")
			checks+=1
	if short_frames<=0:failures.append("short path never exercised")
	checks+=1
	print("KINDRIA_PARTICLE_PREFLIGHT frames=720 short=",short_frames," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	for particle in view.combat_particles:particle.free()
	view.combat_particles.clear()
	view.free();reference.free();camera.free()
	quit(0 if failures.is_empty() else 1)
