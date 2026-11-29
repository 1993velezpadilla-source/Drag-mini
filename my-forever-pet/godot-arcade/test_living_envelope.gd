extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")

func _initialize()->void:
	call_deferred("verify_envelope")

func verify_envelope()->void:
	var view:=Dungeon.new()
	var actor:=Node3D.new()
	root.add_child(actor)
	var failures:Array[String]=[]
	var checks:int=0
	var kinds:Array=[["sleep"],["nightmare"],["freeze"],["poison"],["toxic"],["bad_poison"],["badly_poisoned"],["burn"],["paralysis"],["confusion"],["haste"],["sleep","poison","nightmare"]]
	var reference_envelope:Dictionary={}
	var reference_sleep:float=0.0
	var optimized_envelope:Dictionary={}
	var optimized_sleep:float=0.0
	for frame in range(2400):
		var dt:float=[1.0/60.0,1.0/30.0,1.0/90.0,0.0][frame%4]
		view.elapsed+=dt
		var statuses:Array=[]
		var resting:bool=frame%9!=0
		if frame>=240 and frame<2160:
			var section:int=int((frame-240)/160)
			if (frame-240)%160<60:statuses=kinds[section]
		if frame>0:
			actor.set_meta("living_body_envelope",reference_envelope)
			actor.set_meta("living_sleep_blend",reference_sleep)
		var expected:Dictionary=view.living_body_sample(actor,statuses,dt,resting,false)
		reference_envelope=actor.get_meta("living_body_envelope")
		reference_sleep=float(actor.get_meta("living_sleep_blend"))
		if frame>0:
			actor.set_meta("living_body_envelope",optimized_envelope)
			actor.set_meta("living_sleep_blend",optimized_sleep)
		else:
			actor.remove_meta("living_body_envelope");actor.remove_meta("living_sleep_blend")
		var prior_fast:int=view.living_neutral_fast_samples
		var actual:Dictionary=view.living_body_sample(actor,statuses,dt,resting)
		optimized_envelope=actor.get_meta("living_body_envelope")
		optimized_sleep=float(actor.get_meta("living_sleep_blend"))
		if actual!=expected:failures.append("sample mismatch frame "+str(frame))
		checks+=1
		if optimized_envelope!=reference_envelope or optimized_sleep!=reference_sleep:failures.append("persistent envelope mismatch frame "+str(frame))
		checks+=1
		if not statuses.is_empty() and view.living_neutral_fast_samples!=prior_fast:failures.append("active status incorrectly skipped "+str(frame))
		checks+=1
	if view.living_neutral_fast_samples<400 or view.living_neutral_fast_samples>=2400:failures.append("unexpected fast path count")
	checks+=1
	print("KINDRIA_LIVING_ENVELOPE frames=2400 fast=",view.living_neutral_fast_samples," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free();actor.free()
	quit(0 if failures.is_empty() else 1)
