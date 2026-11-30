extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")
func _initialize()->void:call_deferred("audit")
func audit()->void:
	var view=Dungeon.new();root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.setup(0,1,0,false,true,943,0);view.set_process(false)
	var failures:Array[String]=[]
	var tile: Vector2i=view.run.player+Vector2i.RIGHT
	var outcomes: Array=[{"damage":0,"misses":1,"crit":1},{"damage":7,"hits":1,"crit":1},{"damage":0,"blocked":1,"crit":1}]
	var results: Dictionary={tile:{"damage":7,"hits":1,"attempts":outcomes}}
	var event: Dictionary={"fx":"eos_321","from":view.run.player,"to":tile,"path":[tile],"tiles":[tile],"results":results}
	var gameplay: Array=[view.run.turns,view.run.hp,view.run.attack_serial,view.run.player]
	for evicted in [false,true]:
		view.combat_bursts.clear();view.retired_impacts.clear()
		view.combat_vfx_3d.impact_visuals.clear()
		view.combat_fx_spawn(event)
		var burst: Dictionary=view.combat_bursts[-1]
		var times: Array=burst.impact_times.duplicate()
		var start_count: int=view.combat_vfx_3d.queued_impact_visuals
		if evicted:
			view.retire_combat_burst(burst);view.combat_bursts.clear()
		var clock: float=0.0
		for i in range(times.size()):
			var pre: float=float(times[i])-0.0001
			view.combat_fx_update(pre-clock);clock=pre
			var expected_before: int=1 if i>=2 else 0
			if view.combat_vfx_3d.queued_impact_visuals-start_count!=expected_before:failures.append("impact arrived before ledger time")
			view.combat_fx_update(0.0001);clock+=0.0001
			# At exact-boundary floating-point rounding, advance one representable tick.
			view.combat_fx_update(0.0000001);clock+=0.0000001
			var expected_after: int=1 if i>=1 else 0
			if view.combat_vfx_3d.queued_impact_visuals-start_count!=expected_after:failures.append("miss/blocked wave produced a mesh or hit was lost")
			view.combat_fx_update(0.0)
			if view.combat_vfx_3d.queued_impact_visuals-start_count!=expected_after:failures.append("zero-dt replayed an impact")
		if view.combat_vfx_3d.queued_impact_visuals-start_count!=1:failures.append("attempt ledger did not produce exactly one mesh hit")
		if evicted and not view.retired_impacts.is_empty():failures.append("retired ledger did not drain")
		if not view.combat_vfx_3d.has_pending_impacts():failures.append("last visible confirmed hit vanished with its cast")
		for cue in view.combat_vfx_3d.impact_visuals:
			if int(cue.mesh_wave_index)!=1 or not bool(cue.mesh_critical):failures.append("critical/wave identity detached from the real attempt")
		view.combat_fx_update(1.0)
		if view.combat_vfx_3d.has_pending_impacts():failures.append("impact visual did not expire")
	# The remaining generic hurt/defeat feedback must also be geometry, with the
	# previous lifetimes preserved and no legacy sprite-particle submission.
	for terminal in [false,true]:
		view.combat_bursts.clear();view.retired_impacts.clear();view.fx_reaction_sparks.clear()
		view.combat_vfx_3d.impact_visuals.clear()
		view.queue_ultra_reaction(Vector3(0,0.6,0),Vector3.RIGHT,terminal,0.05)
		if not view.combat_vfx_3d.has_pending_impacts():failures.append("3D reaction was not queued")
		var stats: Dictionary=view.combat_vfx_3d.render_casts([])
		if int(stats.vertex_count)<=0:failures.append("hurt/defeat reaction has no geometry")
		if view.ultra_reaction_particles(0.0,0)!=0:failures.append("legacy attack reaction sprite survived migration")
		var life: float=0.46 if terminal else 0.24
		if not is_equal_approx(float(view.combat_vfx_3d.impact_visuals[0].duration),life):failures.append("reaction lifetime changed")
		view.combat_fx_update(1.0)
		if view.combat_vfx_3d.has_pending_impacts():failures.append("reaction did not expire")
	# R7 dissipation tails may outlive the actor pose, but never move the actual
	# confirmed result time or replay an attempt when the renderer advances.
	for id in ["eos_219","eos_162","lib_fairy_3"]:
		view.combat_bursts.clear();view.retired_impacts.clear();view.combat_vfx_3d.impact_visuals.clear()
		var authored: Dictionary={"fx":id,"from":view.run.player,"to":tile,"path":[tile],"tiles":[tile],"results":{tile:{"damage":7,"hits":1}}}
		view.combat_fx_spawn(authored)
		var burst: Dictionary=view.combat_bursts[-1]
		var contact: float=float(burst.impact_times[0])
		view.combat_fx_update(maxf(0.0,contact-0.0001))
		if view.combat_vfx_3d.has_pending_impacts():failures.append("authored dissipation arrived before the real hit: "+id)
		view.combat_fx_update(0.0001001)
		if view.combat_vfx_3d.impact_visuals.size()!=1:failures.append("authored dissipation lost or duplicated its hit: "+id)
		else:
			var expected: float=float(view.combat_vfx_3d.AUTHORED_IMPACT_LIFETIMES[id])
			if not is_equal_approx(float(view.combat_vfx_3d.impact_visuals[0].duration),expected):failures.append("authored dissipation lifetime drift: "+id)
		view.combat_fx_update(1.0)
		if view.combat_vfx_3d.has_pending_impacts():failures.append("authored dissipation did not expire: "+id)
	if gameplay!=[view.run.turns,view.run.hp,view.run.attack_serial,view.run.player]:failures.append("visual clock changed gameplay state")
	print("KINDRIA_VFX_TIMELINE_RESULT scenarios=7 attempts=9 expected_confirmed_meshes=5 reactions=2 failures=",failures.size())
	for failure in failures:push_error(failure)
	view.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
