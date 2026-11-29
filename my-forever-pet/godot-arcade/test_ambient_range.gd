extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")

func _initialize()->void:
	call_deferred("verify_ambient")

func verify_ambient()->void:
	var view:=Dungeon.new()
	var reference:=Dungeon.new()
	var failures:Array[String]=[]
	var checks:int=0
	var total_reference_checks:int=0
	for biome in range(3):
		view.region=biome;reference.region=biome
		var center:=Vector3.ZERO
		view.ambient_range_valid=false
		for probe in [view,reference]:
			probe.ambient_origins.resize(Dungeon.AMBIENT_COUNT+Dungeon.MOTE_COUNT)
			probe.ambient_ages.resize(Dungeon.AMBIENT_COUNT+Dungeon.MOTE_COUNT)
			probe.ambient_rng.seed=probe.landscape_seed()+1709
			for i in range(probe.ambient_origins.size()):probe.ambient_spawn_at(i,center,true)
		for frame in range(600):
			if frame%45==0:center+=Vector3(1.4,0,-1.4)
			if frame==300:center+=Vector3(56,0,21)
			if frame==480:
				view.ambient_range_valid=false
				# Simulate a floor rebuild with a different seed and distant origin.
				for probe in [view,reference]:
					probe.ambient_rng.seed=9871+biome
					for i in range(probe.ambient_origins.size()):probe.ambient_spawn_at(i,center,true)
			var delta:float=clampf([1.0/60.0,1.0/30.0,0.0,.33][frame%4],0.0,.25)
			var recheck:bool=view.ambient_range_recheck(center)
			for i in range(view.ambient_origins.size()):
				var duration:float=5.5+float(i%5)*.37
				reference.ambient_ages[i]+=delta
				if reference.ambient_ages[i]>=duration:
					reference.ambient_spawn_at(i,center)
				else:
					total_reference_checks+=1
					if reference.ambient_origins[i].distance_squared_to(center)>81.0:reference.ambient_spawn_at(i,center)
				view.ambient_advance_age(i,delta,center,duration,recheck)
				if view.ambient_origins[i]!=reference.ambient_origins[i] or view.ambient_ages[i]!=reference.ambient_ages[i]:failures.append("particle mismatch "+str(biome)+":"+str(frame)+":"+str(i))
				checks+=1
			if view.ambient_rng.state!=reference.ambient_rng.state:failures.append("RNG mismatch "+str(frame))
			checks+=1
	if view.ambient_range_checks+view.ambient_range_skips!=total_reference_checks:failures.append("distance accounting mismatch")
	checks+=1
	if view.ambient_range_skips<=total_reference_checks*.9:failures.append("insufficient stationary range reduction")
	checks+=1
	print("KINDRIA_AMBIENT_RANGE frames=1800 reference=",total_reference_checks," optimized=",view.ambient_range_checks," skipped=",view.ambient_range_skips," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free();reference.free()
	quit(0 if failures.is_empty() else 1)
