extends SceneTree
const Rules=preload("res://dungeon_rules.gd")

func _initialize()->void:
	call_deferred("run_checks")

func restart_check(mode:String)->void:
	var path:String="user://kindria_restart_fixture.cfg"
	var run=Rules.new()
	if mode=="--history-write":
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
		run.setup(0,24,0,false,false,994321,0,false)
		if Rules.write_layout_history(path,run.recent_layouts,run.recent_shapes)!=OK:
			push_error("restart fixture write failed");quit(1);return
		print("KINDRIA_HISTORY_WRITE shape=",run.shape_signature)
		quit(0);return
	var config:ConfigFile=Rules.read_layout_history(path)
	var shapes:Variant=config.get_value("dungeons","canonical_shapes_v1",[])
	if shapes.size()!=1:
		push_error("restart fixture missing");quit(1);return
	run.recent_shapes.assign(shapes)
	run.setup(0,24,0,false,false,994321,0,false)
	if run.shape_history_hits<1 or run.shape_signature==shapes[0]:
		push_error("restart repeat not rejected");quit(1);return
	print("KINDRIA_HISTORY_RESTART_PASS previous=",shapes[0]," replacement=",run.shape_signature," retries=",run.layout_retries)
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	quit(0)

func ai_cache_fixture(sample:int,enabled:bool):
	var arena=Rules.new()
	arena.ai_cache_enabled=enabled
	arena.rng.seed=717000+sample
	arena.monster_house_rng.seed=818000+sample
	for y in range(1,10):
		for x in range(1,10):arena.cells[Vector2i(x,y)]=true
	arena.rooms.append(Rect2i(1,1,9,9))
	arena.player=Vector2i(5,5);arena.stairs=Vector2i(9,9);arena.relic=Vector2i(9,8)
	arena.hp=10000;arena.max_hp=10000
	arena.region=sample%3;arena.floor_number=3;arena.tier=sample%3
	arena.monster_house_room=0;arena.monster_house_profile=sample%6
	if sample%2==0:
		arena.allies.append({"uid":1000,"pos":Vector2i(4,5),"hp":100,"max_hp":100,"species":"reef_pup","moves":[],"pp":{},"stages":{},"status":{}})
	arena.trigger_monster_house()
	return arena

func ai_cache_regressions(failures:Array[String])->int:
	var count:int=0
	var total_hits:int=0
	var total_misses:int=0
	var cached_usec:int=0
	var reference_usec:int=0
	for sample in range(18):
		var cached=ai_cache_fixture(sample,true)
		var reference=ai_cache_fixture(sample,false)
		for turn in range(12):
			if cached.finished or reference.finished:break
			var started:int=Time.get_ticks_usec()
			cached.enemy_turn()
			cached_usec+=Time.get_ticks_usec()-started
			started=Time.get_ticks_usec()
			reference.enemy_turn()
			reference_usec+=Time.get_ticks_usec()-started
			total_hits+=cached.ai_cache_hits
			total_misses+=cached.ai_cache_misses
			if cached.enemies!=reference.enemies or cached.allies!=reference.allies or cached.player!=reference.player or cached.hp!=reference.hp or cached.enemy_actions!=reference.enemy_actions or cached.player_boons!=reference.player_boons or cached.rng.state!=reference.rng.state or cached.traps!=reference.traps or cached.finished!=reference.finished:failures.append("cache behavior mismatch %d:%d"%[sample,turn])
			if cached.ai_cache_active or cached.ai_actor_cache_active or not cached.ai_los_cache.is_empty() or not cached.ai_footprint_cache.is_empty() or not cached.ai_terrain_cache.is_empty() or not cached.ai_occupancy_cache.is_empty():failures.append("cache escaped enemy turn")
			count+=2
	var scope=Rules.new()
	for x in range(1,7):scope.cells[Vector2i(x,3)]=true
	scope.enemies.append({"pos":Vector2i(3,3),"hp":20})
	scope.ai_begin_turn_cache();scope.ai_begin_actor_cache()
	var ray:Dictionary=scope.attack_footprint(Vector2i(1,3),Vector2i.RIGHT,"line",5)
	if ray.has(Vector2i(4,3)) or not scope.navigation_occupancy().has(Vector2i(3,3)):failures.append("cache original occupancy")
	count+=1
	scope.enemies[0].pos=Vector2i(5,3)
	scope.ai_begin_actor_cache()
	var new_ray:Dictionary=scope.attack_footprint(Vector2i(1,3),Vector2i.RIGHT,"line",5)
	if not new_ray.has(Vector2i(4,3)) or new_ray.has(Vector2i(5,3)) or scope.navigation_occupancy().has(Vector2i(3,3)) or not scope.navigation_occupancy().has(Vector2i(5,3)):failures.append("cache refreshed after actor movement")
	count+=1
	if not scope.enemy_line_of_sight(Vector2i(1,3),Vector2i(6,3)) or not scope.ai_terrain_distances(Vector2i(6,3)).has(Vector2i(1,3)):failures.append("cache terrain initial")
	count+=1
	scope.ai_end_turn_cache()
	scope.cells.erase(Vector2i(3,3))
	scope.ai_begin_turn_cache()
	if scope.enemy_line_of_sight(Vector2i(1,3),Vector2i(6,3)) or scope.ai_terrain_distances(Vector2i(6,3)).has(Vector2i(1,3)):failures.append("cache terrain invalidation")
	scope.ai_end_turn_cache()
	count+=1
	scope.hp=1;scope.poison_turns=1
	scope.enemy_turn_actions()
	if scope.ai_cache_active or scope.ai_actor_cache_active:failures.append("cache early return cleanup")
	count+=1
	if total_hits<=0:failures.append("cache never reused")
	count+=1
	print("KINDRIA_AI_CACHE comparisons=",count," hits=",total_hits," misses=",total_misses," cached_usec=",cached_usec," uncached_usec=",reference_usec)
	return count

# Differential paths include disconnected terrain, crowding and tie cases.
func ai_path_regressions(failures:Array[String])->int:
	var checks_local:int=0
	var expanded_reference:int=0
	var expanded_optimized:int=0
	var fast_count:int=0
	var reuse_count:int=0
	var shared_successes:int=0
	var shared_disconnected:int=0
	var shared_nodes:int=0
	var path_rng:=RandomNumberGenerator.new()
	path_rng.seed=663001
	for sample in range(128):
		var arena=Rules.new()
		for y in range(1,10):
			for x in range(1,10):
				if path_rng.randi_range(0,99)>=23:arena.cells[Vector2i(x,y)]=true
		var origin:=Vector2i(1+sample%3,1+sample%7)
		var target:=Vector2i(7+sample%3,7+sample%3)
		if sample%4==0:target=Vector2i(9,origin.y)
		arena.cells[origin]=true;arena.cells[target]=true
		arena.player=target
		for j in range(5):
			var tile:=Vector2i(path_rng.randi_range(1,9),path_rng.randi_range(1,9))
			if tile!=origin and tile!=target and arena.cells.has(tile) and arena.enemy_at(tile)<0:
				arena.enemies.append({"uid":j,"pos":tile,"hp":20})
		arena.ai_cache_enabled=false;arena.ai_begin_turn_cache();arena.ai_begin_actor_cache()
		var reference:Array[Vector2i]=arena.enemy_approach_route(origin,target)
		var diagonal_reference:Array[Vector2i]=arena.route(origin,target,true,true)
		expanded_reference+=arena.ai_path_nodes
		arena.ai_end_turn_cache()
		arena.ai_cache_enabled=true;arena.ai_begin_turn_cache();arena.ai_begin_actor_cache()
		var optimized:Array[Vector2i]=arena.enemy_approach_route(origin,target)
		var diagonal_optimized:Array[Vector2i]=arena.route(origin,target,true,true)
		expanded_optimized+=arena.ai_path_nodes
		fast_count+=arena.ai_path_fast_routes;reuse_count+=arena.ai_path_reused_searches
		if optimized!=reference:failures.append("path eight direction pursuit equivalence %d"%sample)
		if diagonal_optimized!=diagonal_reference:failures.append("path diagonal tie equivalence %d"%sample)
		# Reuse a field already built for a previous pursuer on this board.
		arena.ai_terrain_distances(target)
		arena.ai_path_nodes=0
		arena.ai_begin_actor_cache()
		var shared_path:Array[Vector2i]=arena.enemy_approach_route(origin,target)
		if shared_path!=reference:failures.append("shared gradient exact route parity %d"%sample)
		shared_successes+=arena.ai_path_shared_routes
		shared_disconnected+=arena.ai_path_disconnected_skips
		shared_nodes+=arena.ai_path_nodes
		arena.ai_end_turn_cache()
		checks_local+=3
	# Guaranteed straight and blocked-corridor cases exercise both fast paths.
	var corridor=Rules.new()
	for x in range(1,9):corridor.cells[Vector2i(x,3)]=true
	corridor.player=Vector2i(8,3)
	corridor.ai_begin_turn_cache();corridor.ai_begin_actor_cache()
	var straight:Array[Vector2i]=corridor.enemy_approach_route(Vector2i(1,3),corridor.player)
	if straight.size()!=7 or corridor.ai_path_fast_routes!=1 or corridor.ai_path_nodes!=0:failures.append("path straight unique shortest")
	corridor.ai_end_turn_cache()
	checks_local+=1
	corridor.enemies.append({"pos":Vector2i(5,3),"hp":20})
	corridor.ai_cache_enabled=false;corridor.ai_begin_turn_cache();corridor.ai_begin_actor_cache()
	var blocked_reference:Array[Vector2i]=corridor.enemy_approach_route(Vector2i(1,3),corridor.player)
	var blocked_nodes:int=corridor.ai_path_nodes
	corridor.ai_end_turn_cache()
	corridor.ai_cache_enabled=true;corridor.ai_begin_turn_cache();corridor.ai_begin_actor_cache()
	var blocked_optimized:Array[Vector2i]=corridor.enemy_approach_route(Vector2i(1,3),corridor.player)
	if blocked_optimized!=blocked_reference or blocked_optimized.size()!=3 or corridor.ai_path_reused_searches!=1 or corridor.ai_path_nodes>=blocked_nodes:failures.append("path blocked search reuse")
	corridor.ai_end_turn_cache()
	checks_local+=1
	# Multiple actors must actually share the reverse terrain BFS, not merely
	# return the same paths after recomputing it. Keep cardinal and octant
	# distances distinct even when the target is identical.
	var shared_field=Rules.new()
	for sf_y in range(1,9):
		for sf_x in range(1,9):shared_field.cells[Vector2i(sf_x,sf_y)]=true
	var sf_target:=Vector2i(8,8)
	var sf_origin:=Vector2i(1,1)
	shared_field.player=sf_target
	shared_field.ai_begin_turn_cache()
	var sf_queries:int=0
	var sf_rng:int=shared_field.rng.state
	for sf_mode in [false,true,false,true]:
		shared_field.ai_legacy_cardinal_replay=sf_mode
		for sf_actor in range(12):
			shared_field.ai_begin_actor_cache()
			var sf_distances:Dictionary=shared_field.ai_terrain_distances(sf_target)
			if int(sf_distances.get(sf_origin,-1))!=(14 if sf_mode else 7):failures.append("shared terrain field separates movement modes")
			checks_local+=1;sf_queries+=1
	if shared_field.ai_cache_misses!=2 or shared_field.ai_cache_hits!=sf_queries-2 or shared_field.ai_terrain_cache.size()!=2:failures.append("shared terrain field actually reused between actors")
	checks_local+=1
	var sf_hits:int=shared_field.ai_cache_hits
	var sf_builds:int=shared_field.ai_cache_misses
	# Four entries are allowed; a fifth is computed but never evicts or
	# pollutes the existing fields. Different targets must remain independent.
	shared_field.ai_legacy_cardinal_replay=false
	for sf_other in [Vector2i(8,1),Vector2i(1,8),Vector2i(4,4)]:
		var sf_other_field:Dictionary=shared_field.ai_terrain_distances(sf_other)
		if int(sf_other_field.get(sf_other,-1))!=0 or int(sf_other_field.get(sf_origin,-1))!=maxi(absi(sf_other.x-1),absi(sf_other.y-1)):failures.append("shared terrain field target isolation")
		checks_local+=1
	if shared_field.ai_terrain_cache.size()!=4 or shared_field.ai_cache_misses!=5:failures.append("shared terrain field bounded capacity")
	checks_local+=1
	if int(shared_field.ai_terrain_distances(sf_target).get(sf_origin,-1))!=7 or shared_field.ai_cache_hits!=sf_hits+1:failures.append("shared terrain field retains original entry")
	checks_local+=1
	shared_field.ai_end_turn_cache()
	if not shared_field.ai_terrain_cache.is_empty():failures.append("shared terrain field turn cleanup")
	checks_local+=1
	shared_field.cells.erase(Vector2i(2,1));shared_field.cells.erase(Vector2i(1,2));shared_field.cells.erase(Vector2i(2,2))
	shared_field.ai_begin_turn_cache()
	if shared_field.ai_terrain_distances(sf_target).has(sf_origin) or shared_field.ai_cache_misses!=1:failures.append("shared terrain field fresh after topology change")
	checks_local+=1
	shared_field.ai_end_turn_cache()
	if shared_field.rng.state!=sf_rng or not shared_field.enemy_actions.is_empty():failures.append("shared terrain field purity")
	checks_local+=1
	print("KINDRIA_SHARED_TERRAIN_FIELD queries=%d builds=%d hits=%d"%[sf_queries,sf_builds,sf_hits])
	# Explicit diagonal and cardinal tie cases, disconnected terrain, and
	# a blocked corridor that must fall back instead of returning a partial ray.
	var gradient_fixture=Rules.new()
	for gr_y in range(1,9):
		for gr_x in range(1,9):gradient_fixture.cells[Vector2i(gr_x,gr_y)]=true
	var gr_origin:=Vector2i(1,1)
	gradient_fixture.player=Vector2i(7,5)
	for gr_mode in [false,true]:
		gradient_fixture.ai_legacy_cardinal_replay=gr_mode
		gradient_fixture.ai_cache_enabled=false;gradient_fixture.ai_begin_turn_cache();gradient_fixture.ai_begin_actor_cache()
		var gr_ref:Array[Vector2i]=gradient_fixture.enemy_approach_route(gr_origin,gradient_fixture.player)
		gradient_fixture.ai_end_turn_cache()
		gradient_fixture.ai_cache_enabled=true;gradient_fixture.ai_begin_turn_cache();gradient_fixture.ai_begin_actor_cache()
		gradient_fixture.ai_terrain_distances(gradient_fixture.player)
		var gr_fast:Array[Vector2i]=gradient_fixture.enemy_approach_route(gr_origin,gradient_fixture.player)
		if gr_fast!=gr_ref or gradient_fixture.ai_path_shared_routes!=1 or gradient_fixture.ai_path_nodes!=0:failures.append("shared gradient guaranteed shortest route")
		checks_local+=1
		gradient_fixture.ai_end_turn_cache()
	gradient_fixture.cells.erase(Vector2i(2,1));gradient_fixture.cells.erase(Vector2i(1,2));gradient_fixture.cells.erase(Vector2i(2,2))
	gradient_fixture.ai_begin_turn_cache();gradient_fixture.ai_begin_actor_cache()
	gradient_fixture.ai_terrain_distances(gradient_fixture.player)
	if not gradient_fixture.enemy_approach_route(gr_origin,gradient_fixture.player).is_empty() or gradient_fixture.ai_path_disconnected_skips!=1 or gradient_fixture.ai_path_nodes!=0:failures.append("shared disconnected component skips BFS")
	checks_local+=1
	gradient_fixture.ai_end_turn_cache()
	corridor.ai_begin_turn_cache();corridor.ai_begin_actor_cache()
	corridor.ai_terrain_distances(corridor.player)
	if corridor.enemy_approach_route(Vector2i(1,3),corridor.player)!=blocked_reference or corridor.ai_path_shared_routes!=0 or corridor.ai_path_reused_searches!=1:failures.append("shared gradient blocked route falls back")
	checks_local+=1
	corridor.ai_end_turn_cache()
	print("KINDRIA_SHARED_GRADIENT cases=128 shortcuts=%d disconnected=%d expanded_nodes=%d"%[shared_successes,shared_disconnected,shared_nodes])
	print("KINDRIA_PATH_OPTIMIZATION checks=",checks_local," reference_nodes=",expanded_reference," optimized_nodes=",expanded_optimized," fast=",fast_count," reused=",reuse_count)
	return checks_local

# End-to-end adversarial turn checks, with mixed House profiles and terrain.
func enemy_adversarial_gauntlet(failures:Array[String])->int:
	var checks_local:int=0
	var samples:int=0
	var timings:Array[int]=[]
	for sample in range(18):
		var arena=ai_cache_fixture(sample,true)
		arena.belly_tenths=1000
		for round_index in range(8):
			if arena.finished:break
			var before:Dictionary={}
			for e in arena.enemies:
				before[int(e.uid)]={"pos":e.pos,"primary":arena.enemy_move_pp(e,"primary"),"secondary":arena.enemy_move_pp(e,"secondary"),"support":arena.enemy_move_pp(e,"support"),"control":arena.enemy_move_pp(e,"control")}
			# Alternate protection, stationary play, and legal voluntary movement.
			arena.shield_kind="protect" if round_index%4==1 else ""
			arena.shield_turns=1 if round_index%4==1 else 0
			if round_index%2==0:
				for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
					var q:Vector2i=arena.player+d
					if arena.cells.has(q) and arena.enemy_at(q)<0 and arena.ally_at(q)<0:
						arena.adaptive_walk_from=arena.player;arena.adaptive_walk_to=q;arena.adaptive_walk_turn=arena.turns
						arena.player=q;break
			var start:int=Time.get_ticks_usec()
			arena.enemy_turn_actions()
			timings.append(Time.get_ticks_usec()-start)
			var acted:Dictionary={}
			for action in arena.enemy_actions:
				var uid:int=int(action.get("uid",-1))
				acted[uid]=int(acted.get(uid,0))+1
			var one_action:bool=true
			for uid in acted:
				if int(acted[uid])>1:one_action=false
			if not one_action:failures.append("adversarial duplicate actor action %d:%d"%[sample,round_index])
			checks_local+=1
			var positions:Dictionary={}
			var legal:bool=true
			var pp_legal:bool=true
			for e in arena.enemies:
				if int(e.hp)<=0:continue
				var uid:int=int(e.uid)
				if not arena.cells.has(e.pos) or positions.has(e.pos) or e.pos==arena.player or arena.ally_at(e.pos)>=0:legal=false
				positions[e.pos]=true
				if not before.has(uid):continue
				var spent:int=0
				for slot in ["primary","secondary","support","control"]:
					var remaining:int=arena.enemy_move_pp(e,slot)
					if remaining<0 or remaining>int(before[uid][slot]):pp_legal=false
					spent+=maxi(0,int(before[uid][slot])-remaining)
				if spent>1:pp_legal=false
			if not legal:failures.append("adversarial occupied or invalid position %d:%d"%[sample,round_index])
			checks_local+=1
			if not pp_legal:failures.append("adversarial invalid PP budget %d:%d"%[sample,round_index])
			checks_local+=1
			if arena.ai_cache_active or arena.ai_actor_cache_active or not arena.ai_occupancy_cache.is_empty():failures.append("adversarial cache leak %d:%d"%[sample,round_index])
			checks_local+=1
			samples+=1
	if not timings.is_empty():
		timings.sort()
		print("KINDRIA_ENEMY_ADVERSARIAL turns=",samples," checks=",checks_local," median_usec=",timings[int(timings.size()/2)]," p95_usec=",timings[int((timings.size()-1)*.95)]," max_usec=",timings.back())
	return checks_local

# Long-running deterministic integration: identical inputs with and without caches.
func enemy_integration_input(arena,round_index:int,sample:int)->void:
	arena.shield_kind="protect" if round_index%7==3 else ""
	arena.shield_turns=1 if round_index%7==3 else 0
	if round_index%3==0:
		var directions:Array=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
		for offset in range(4):
			var q:Vector2i=arena.player+directions[(offset+sample+round_index)%4]
			if not arena.cells.has(q) or arena.enemy_at(q)>=0 or arena.ally_at(q)>=0:continue
			arena.adaptive_walk_from=arena.player;arena.adaptive_walk_to=q;arena.adaptive_walk_turn=arena.turns
			arena.player=q;break
	# Controlled casualty, PP scarcity and interruption fixtures.
	if round_index==4 and not arena.enemies.is_empty():
		var e:Dictionary=arena.enemies[0]
		e.hp=maxi(1,int(float(e.hp)/3.0))
		e["incoming_turn"]=arena.turns;e["incoming_damage"]=int(e.hp)
	if round_index==9 and arena.enemies.size()>1:
		arena.enemies[1]["pp_primary"]=0;arena.enemies[1]["pp_secondary"]=0
	if round_index==14 and arena.enemies.size()>2:arena.enemies[2]["sleep_turns"]=2
	if round_index==19 and arena.enemies.size()>3:arena.enemies[3].hp=0
	if round_index==22 and arena.enemies.size()>2:arena.enemies[2]["sleep_turns"]=0

func enemy_integration_gauntlet(failures:Array[String])->int:
	var checks_local:int=0
	var samples:int=0
	var personalities:Dictionary={}
	var cached_times:Array[int]=[]
	var reference_times:Array[int]=[]
	var idle_peak:int=0
	var reversal_count:int=0
	var idle_open_peak:int=0
	var reserve_idle_observations:int=0
	var congestion_observations:int=0
	var unresolved_after_congestion_peak:int=0
	var remaining_context:Dictionary={}
	var residual_trace:Array=[]
	var recovery_modes:Dictionary={}
	var unexplained_open_peak:int=0
	var unexplained_context:Dictionary={}
	var idle_observations:Dictionary={}
	var idle_peak_context:Dictionary={}
	var reversal_species:Dictionary={}
	var species:Array=["rootgnawer","bramble_pup","mossmite","sporeling","leafwisp","fungal_monarch"]
	var expected:Array=["territorial","hunter","defender","opportunist","cautious","steadfast"]
	for sample in range(18):
		var cached=ai_cache_fixture(sample,true)
		var reference=ai_cache_fixture(sample,false)
		for arena in [cached,reference]:
			arena.belly_tenths=1000
			for index in range(mini(species.size(),arena.enemies.size())):
				var e:Dictionary=arena.enemies[index]
				e.species=species[index]
				e["personality_enabled"]=true
				e["house_role"]=arena.house_tactical_role(e)
				personalities[arena.enemy_combat_personality(e)]=true
		var idle:Dictionary={}
		var idle_open:Dictionary={}
		var unexplained_open:Dictionary={}
		var unresolved_after_congestion:Dictionary={}
		var residual_history:Dictionary={}
		var previous_moves:Dictionary={}
		for round_index in range(32):
			if cached.finished or reference.finished:break
			enemy_integration_input(cached,round_index,sample)
			enemy_integration_input(reference,round_index,sample)
			# Capture occupancy before the enemy phase; later actors and end-of-turn
			# removals may open a lane after an earlier actor has already decided.
			var phase_start_player:Vector2i=cached.player
			var phase_start_protect:bool=cached.shield_turns>0 and cached.shield_kind=="protect"
			var phase_start_posts:Dictionary={}
			for direction in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				var q:Vector2i=phase_start_player+direction
				var index:int=cached.enemy_at(q)
				phase_start_posts[q]={"safe":cached.enemy_ambush_safe_tile(q),"occupant":int(cached.enemies[index].get("uid",-1)) if index>=0 else -1,"hp":int(cached.enemies[index].get("hp",0)) if index>=0 else 0}
			var start:int=Time.get_ticks_usec()
			cached.enemy_turn_actions()
			cached_times.append(Time.get_ticks_usec()-start)
			for actor in cached.enemies:
				if int(actor.get("recovery_turn",-1))==cached.turns:
					var recovery_mode:String=str(actor.get("recovery_mode","unknown"))
					recovery_modes[recovery_mode]=int(recovery_modes.get(recovery_mode,0))+1
			start=Time.get_ticks_usec()
			reference.enemy_turn_actions()
			reference_times.append(Time.get_ticks_usec()-start)
			if cached.enemies!=reference.enemies or cached.allies!=reference.allies or cached.player!=reference.player or cached.hp!=reference.hp or cached.enemy_actions!=reference.enemy_actions or cached.rng.state!=reference.rng.state or cached.player_boons!=reference.player_boons or cached.traps!=reference.traps or cached.finished!=reference.finished:
				failures.append("integration deterministic state mismatch %d:%d"%[sample,round_index])
			checks_local+=1
			if cached.ai_cache_active or cached.ai_actor_cache_active or not cached.ai_topology_cache.is_empty() or not cached.ai_los_cache.is_empty() or not cached.ai_footprint_cache.is_empty() or not cached.ai_occupancy_cache.is_empty() or not cached.ai_terrain_cache.is_empty():
				failures.append("integration escaped cache %d:%d"%[sample,round_index])
			checks_local+=1
			var acted:Dictionary={}
			for action in cached.enemy_actions:
				var uid:int=int(action.get("uid",-1))
				acted[uid]=true
				if str(action.get("phase",""))=="move":
					var prior:Dictionary=previous_moves.get(uid,{})
					if int(prior.get("turn",-9999))==cached.turns-1 and prior.get("from",Vector2i.ZERO)==action.to and prior.get("to",Vector2i.ZERO)==action.from and prior.get("target",Vector2i.ZERO)==cached.player:
						reversal_count+=1
						for actor in cached.enemies:
							if int(actor.uid)==uid:
								var label:String=str(actor.get("species","unknown"))
								reversal_species[label]=int(reversal_species.get(label,0))+1
								break
					previous_moves[uid]={"turn":cached.turns,"from":action.from,"to":action.to,"target":cached.player}
			for e in cached.enemies:
				var uid:int=int(e.uid)
				var visible:bool=cached.enemy_line_of_sight(e.pos,cached.player) and cached.distance(e.pos,cached.player)<=cached.enemy_awareness(e)
				var inactive:bool=visible and cached.enemy_alert_eligible(e) and not acted.has(uid)
				idle[uid]=int(idle.get(uid,0))+1 if inactive else 0
				# Post-turn observations are diagnostic, not proof of a bad decision.
				# Separate crowded/immobilized actors from actors with open safe cardinal exits.
				var exits:int=0
				if inactive:
					for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
						var q:Vector2i=e.pos+d
						if cached.cells.has(q) and q!=cached.player and cached.enemy_at(q)<0 and cached.ally_at(q)<0 and not cached.traps.has(q):exits+=1
					var observation:String="open"
					if int(e.get("stuck_turns",0))>0:observation="immobilized"
					elif int(e.get("slow_turns",0))>0:observation="slowed"
					elif int(e.get("reinforcement_turn",-1))==cached.turns:observation="reinforcement_hold"
					elif exits==0:observation="no_safe_cardinal_exit"
					idle_observations[observation]=int(idle_observations.get(observation,0))+1
					idle_open[uid]=int(idle_open.get(uid,0))+1 if observation=="open" else 0
					idle_open_peak=maxi(idle_open_peak,int(idle_open[uid]))
					if int(idle[uid])>idle_peak:
						idle_peak_context={"sample":sample,"round":round_index,"uid":uid,"species":e.get("species",""),"position":e.pos,"player":cached.player,"exits":exits,"observation":observation}
					# Preserve original open-idle metric for apples-to-apples comparison.
					var verified_reserve:bool=observation=="open" and int(e.get("reserve_hold_turn",-1))==cached.turns and e.get("reserve_hold_target",Vector2i.ZERO)==cached.player and cached.enemy_encircled_frontline(e,cached.player)
					if verified_reserve:reserve_idle_observations+=1
					var verified_congestion:bool=observation=="open" and not verified_reserve and int(e.get("congestion_hold_turn",-1))==cached.turns and e.get("congestion_hold_target",Vector2i.ZERO)==cached.player and cached.enemy_occupied_frontline(e,cached.player)
					if verified_congestion:congestion_observations+=1
					unresolved_after_congestion[uid]=int(unresolved_after_congestion.get(uid,0))+1 if observation=="open" and not verified_reserve and not verified_congestion else 0
					# Keep the original unresolved metric intact; this is diagnostic only.
					if int(unresolved_after_congestion[uid])>0:
						var history:Array=residual_history.get(uid,[])
						var opened:Array[Vector2i]=[]
						if phase_start_player==cached.player:
							for q in phase_start_posts:
								if not bool(phase_start_posts[q].safe) and cached.enemy_ambush_safe_tile(q):opened.append(q)
						var vacancy:Vector2i=cached.enemy_witnessed_vacancy_step(e,cached.player)
						history.append({"round":round_index,"turn":cached.turns,"uid":uid,"position":e.pos,"player_before":phase_start_player,"player_after":cached.player,"protect_before":phase_start_protect,"posts_before":phase_start_posts.duplicate(true),"opened_during_phase":opened,"loss_turn":int(e.get("squad_loss_turn",-1)),"loss_tile":e.get("squad_loss_tile",Vector2i.ZERO),"vacancy_now":vacancy!=e.pos,"stall_count":int(e.get("stall_count",0)),"stall_turn":int(e.get("stall_turn",-1)),"reserve_hold_turn":int(e.get("reserve_hold_turn",-1)),"congestion_hold_turn":int(e.get("congestion_hold_turn",-1))})
						if history.size()>8:history.pop_front()
						residual_history[uid]=history
					else:residual_history.erase(uid)
					if int(unresolved_after_congestion[uid])>unresolved_after_congestion_peak:
						unresolved_after_congestion_peak=int(unresolved_after_congestion[uid])
						residual_trace=residual_history.get(uid,[]).duplicate(true)
						var local_posts:Array[Dictionary]=[]
						for direction in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
							var post:Vector2i=cached.player+direction
							var occupant:int=cached.enemy_at(post)
							local_posts.append({"tile":post,"walkable":cached.cells.has(post),"safe":cached.enemy_ambush_safe_tile(post),"enemy":cached.enemies[occupant].duplicate(true) if occupant>=0 else {},"ally_index":cached.ally_at(post)})
						remaining_context={"posts":local_posts,"sample":sample,"round":round_index,"uid":uid,"species":e.get("species",""),"actor":e.duplicate(true),"player":cached.player,"shield_kind":cached.shield_kind,"shield_turns":cached.shield_turns,"charge_phase":cached.charge_phase,"visible":cached.enemy_live_contact(e,cached.player),"current_attack":cached.enemy_strategy_attack_tile(e,e.pos,cached.player),"occupied":cached.enemy_occupied_frontline(e,cached.player),"encircled":cached.enemy_encircled_frontline(e,cached.player)}
					unexplained_open[uid]=int(unexplained_open.get(uid,0))+1 if observation=="open" and not verified_reserve else 0
					if int(unexplained_open[uid])>unexplained_open_peak:
						unexplained_open_peak=int(unexplained_open[uid])
						var residual_board:Array[String]=[]
						for y in range(1,10):
							var line:String=""
							for x in range(1,10):
								var tile:=Vector2i(x,y)
								var glyph:String="." if cached.cells.has(tile) else "#"
								if cached.traps.has(tile) or cached.player_traps.has(tile):glyph="T"
								if cached.ally_at(tile)>=0:glyph="A"
								if cached.enemy_at(tile)>=0:glyph="E"
								if tile==e.pos:glyph="L"
								if tile==cached.player:glyph="P"
								line+=glyph
							residual_board.append(line)
						unexplained_context={"board":residual_board,"sample":sample,"round":round_index,"uid":uid,"species":e.get("species",""),"position":e.pos,"player":cached.player,"actor":e.duplicate(true),"charge_phase":cached.charge_phase,"shield_turns":cached.shield_turns,"shield_kind":cached.shield_kind,"current_attack":cached.enemy_strategy_attack_tile(e,e.pos,cached.player),"encircled":cached.enemy_encircled_frontline(e,cached.player)}
				else:
					idle_open[uid]=0;unexplained_open[uid]=0;unresolved_after_congestion[uid]=0
					residual_history.erase(uid)
				idle_peak=maxi(idle_peak,int(idle[uid]))
			samples+=1
	for personality in expected:
		if not personalities.has(personality):failures.append("integration missing personality "+personality)
		checks_local+=1
	if not cached_times.is_empty():
		cached_times.sort();reference_times.sort()
		var percentile:int=int((cached_times.size()-1)*.95)
		print("KINDRIA_AI_INTEGRATION turns=",samples," personalities=",personalities.size()," checks=",checks_local," cached_p95_usec=",cached_times[percentile]," reference_p95_usec=",reference_times[percentile]," max_visible_idle=",idle_peak," reversals=",reversal_count)
		print("KINDRIA_AI_STALL_DIAGNOSTICS open_idle_peak=",idle_open_peak," observations=",idle_observations," peak_context=",idle_peak_context," reversal_species=",reversal_species)
		print("KINDRIA_CONGESTION_DIAGNOSTICS verified_physical_congestion=",congestion_observations)
		print("KINDRIA_RESERVE_DIAGNOSTICS verified_open_reserve=",reserve_idle_observations," unexplained_open_peak=",unexplained_open_peak," context=",unexplained_context)
		print("KINDRIA_REMAINING_IDLE unresolved_after_congestion_peak=",unresolved_after_congestion_peak," context=",remaining_context)
		print("KINDRIA_RESIDUAL_IDLE_TRACE peak_history=",residual_trace)
		print("KINDRIA_RECOVERY_MODES committed=",recovery_modes)
	checks_local+=replay_recovery_case(failures)
	return checks_local

func replay_recovery_case(failures:Array[String])->int:
	var traced=ai_cache_fixture(2,true)
	var plain=ai_cache_fixture(2,true)
	var species:Array=["rootgnawer","bramble_pup","mossmite","sporeling","leafwisp","fungal_monarch"]
	for arena in [traced,plain]:
		arena.ai_legacy_cardinal_replay=true
		arena.belly_tenths=1000
		for index in range(mini(species.size(),arena.enemies.size())):
			var actor:Dictionary=arena.enemies[index]
			actor.species=species[index]
			actor["personality_enabled"]=true
			actor["house_role"]=arena.house_tactical_role(actor)
	traced.ai_recovery_trace_uid=201
	traced.ai_wait_audit_enabled=true
	var wait_evidence:Dictionary={}
	var trace_count:int=0
	for round_index in range(8):
		enemy_integration_input(traced,round_index,2)
		enemy_integration_input(plain,round_index,2)
		traced.enemy_turn_actions();plain.enemy_turn_actions()
		if round_index in [3,4,5]:wait_evidence[round_index]=traced.ai_wait_audit.get(201,{}).duplicate(true)
		if not plain.ai_wait_audit.is_empty():failures.append("disabled wait audit captured data")
		if traced.enemies!=plain.enemies or traced.allies!=plain.allies or traced.player!=plain.player or traced.hp!=plain.hp or traced.enemy_actions!=plain.enemy_actions or traced.rng.state!=plain.rng.state or traced.player_boons!=plain.player_boons or traced.traps!=plain.traps or traced.finished!=plain.finished or not plain.ai_recovery_trace.is_empty():failures.append("recovery trace alters game state %d"%round_index)
		if not traced.ai_recovery_trace.is_empty():
			trace_count+=1
			print("KINDRIA_RECOVERY_DECISION round=",round_index," trace=",traced.ai_recovery_trace)
	if trace_count==0:failures.append("recovery replay captured no decision")
	var protected_wait:Dictionary=wait_evidence.get(3,{})
	var guarded_wait:Dictionary=wait_evidence.get(4,{})
	var firing_wait:Dictionary=wait_evidence.get(5,{})
	if protected_wait.get("reason","")!="protect":failures.append("wait replay missing actual protect evidence")
	if guarded_wait.get("reason","")!="opposing_guard" or int(guarded_wait.get("guards",0))<1:failures.append("wait replay missing opposing guard evidence")
	if firing_wait.get("reason","")!="friendly_lane" or int(firing_wait.get("lanes",0))<1:failures.append("wait replay missing live firing lane evidence")
	print("KINDRIA_WAIT_REPLAY evidence=",wait_evidence)
	print("KINDRIA_RECOVERY_REPLAY cardinal_historical turns=8 traces=",trace_count)
	var modern_trace=ai_cache_fixture(2,true)
	var modern_plain=ai_cache_fixture(2,true)
	for arena in [modern_trace,modern_plain]:
		arena.belly_tenths=1000
		for index in range(mini(species.size(),arena.enemies.size())):
			var actor:Dictionary=arena.enemies[index]
			actor.species=species[index]
			actor["personality_enabled"]=true
			actor["house_role"]=arena.house_tactical_role(actor)
	modern_trace.ai_recovery_trace_uid=201
	modern_trace.ai_wait_audit_enabled=true
	for round_index in range(8):
		enemy_integration_input(modern_trace,round_index,2)
		enemy_integration_input(modern_plain,round_index,2)
		modern_trace.enemy_turn_actions();modern_plain.enemy_turn_actions()
		if modern_trace.enemies!=modern_plain.enemies or modern_trace.allies!=modern_plain.allies or modern_trace.player!=modern_plain.player or modern_trace.hp!=modern_plain.hp or modern_trace.enemy_actions!=modern_plain.enemy_actions or modern_trace.rng.state!=modern_plain.rng.state or modern_trace.player_boons!=modern_plain.player_boons or modern_trace.traps!=modern_plain.traps or modern_trace.finished!=modern_plain.finished or not modern_plain.ai_recovery_trace.is_empty() or not modern_plain.ai_wait_audit.is_empty():failures.append("eight direction replay instrumentation purity")
	print("KINDRIA_EIGHT_DIRECTION_REPLAY turns=8")
	return 20

# V27.1: ordinary ecology actors, not just Monster House actors, in constrained
# topology. Run identical inputs with and without caches and compare outcomes.
func living_dungeon_gauntlet(failures:Array[String])->int:
	var checks_local:int=0
	var rounds:int=0
	var timings:Array[int]=[]
	for sample in range(12):
		var variants:Array=[]
		for enabled in [true,false]:
			var arena=Rules.new()
			arena.ai_cache_enabled=enabled
			arena.rng.seed=927100+sample
			arena.hp=10000;arena.max_hp=10000;arena.belly_tenths=1000
			arena.player=Vector2i(6,4);arena.stairs=Vector2i(9,7);arena.relic=Vector2i(9,6)
			for y in range(1,8):
				for x in range(1,10):
					if x!=5 or y==4 or (sample%2==0 and y==2):arena.cells[Vector2i(x,y)]=true
			arena.rooms.append(Rect2i(1,1,4,7));arena.rooms.append(Rect2i(6,1,4,7))
			var species:Array=["bramble_pup","leafwisp","thornbeetle","mossmite","rootgnawer","eelstrix"]
			var posts:Array=[Vector2i(3,4),Vector2i(4,3),Vector2i(7,4),Vector2i(8,5),Vector2i(4,5),Vector2i(7,2)]
			for index in range(species.size()):
				arena.enemies.append({"uid":400+index,"pos":posts[index],"hp":30,"max_hp":30,"kind":0,"species":species[(index+sample)%species.size()],"ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":10})
			arena.traps[Vector2i(5,4)]="snare" if sample%3==0 else "spike"
			variants.append(arena)
		var cached=variants[0];var reference=variants[1]
		for tick in range(16):
			if cached.finished or reference.finished:break
			for arena in variants:
				arena.charge_phase="vanish" if tick%5==2 else ""
				arena.shield_kind="protect" if tick%5==3 else ""
				arena.shield_turns=1 if tick%5==3 else 0
				if tick%4==0:
					for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT]:
						var q:Vector2i=arena.player+d
						if arena.cells.has(q) and arena.enemy_at(q)<0 and arena.ally_at(q)<0:
							arena.adaptive_walk_from=arena.player;arena.adaptive_walk_to=q;arena.adaptive_walk_turn=arena.turns;arena.player=q;break
				if tick==4 and not arena.enemies.is_empty():
					arena.enemies[0]["hp"]=6
				if tick==8 and arena.enemies.size()>1:
					arena.enemies[1]["pp_primary"]=0;arena.enemies[1]["pp_secondary"]=0
			var start:int=Time.get_ticks_usec()
			cached.enemy_turn_actions()
			timings.append(Time.get_ticks_usec()-start)
			reference.enemy_turn_actions()
			if cached.enemies!=reference.enemies or cached.player!=reference.player or cached.hp!=reference.hp or cached.enemy_actions!=reference.enemy_actions or cached.rng.state!=reference.rng.state or cached.finished!=reference.finished:failures.append("living gauntlet differential %d:%d"%[sample,tick])
			checks_local+=1
			var occupied:Dictionary={}
			var valid:bool=true
			for e in cached.enemies:
				if int(e.hp)<=0:continue
				if not cached.cells.has(e.pos) or occupied.has(e.pos) or e.pos==cached.player:valid=false
				occupied[e.pos]=true
			if not valid:failures.append("living gauntlet occupancy %d:%d"%[sample,tick])
			checks_local+=1
			var acted:Dictionary={}
			var duplicate_action:bool=false
			for action in cached.enemy_actions:
				var uid:int=int(action.get("uid",-1))
				if acted.has(uid):duplicate_action=true
				acted[uid]=true
			if duplicate_action:failures.append("living gauntlet duplicate action %d:%d"%[sample,tick])
			checks_local+=1
			if cached.ai_actor_cache_active or cached.ai_cache_active or not cached.ai_footprint_cache.is_empty():failures.append("living gauntlet cache leak %d:%d"%[sample,tick])
			checks_local+=1;rounds+=1
	if not timings.is_empty():
		timings.sort()
		print("KINDRIA_LIVING_GAUNTLET turns=",rounds," checks=",checks_local," p95_usec=",timings[int((timings.size()-1)*.95)])
	return checks_local

# Compare actual gameplay turns separately from the isolated action scheduler.
func full_turn_intelligence_gauntlet(failures:Array[String])->int:
	var checks_local:int=0
	var rounds:int=0
	var idle_peak:int=0
	var leaf_trace:Array[String]=[]
	for sample in [0,1,4,7,11,17]:
		var cached=ai_cache_fixture(sample,true)
		var reference=ai_cache_fixture(sample,false)
		for arena in [cached,reference]:
			arena.belly_tenths=1000
			var species:Array=["rootgnawer","bramble_pup","mossmite","sporeling","leafwisp","fungal_monarch"]
			for index in range(mini(species.size(),arena.enemies.size())):
				var e:Dictionary=arena.enemies[index]
				e.species=species[index];e["personality_enabled"]=true
				e["house_role"]=arena.house_tactical_role(e)
		var idle:Dictionary={}
		for tick in range(32):
			if cached.finished or reference.finished:break
			enemy_integration_input(cached,tick,sample)
			enemy_integration_input(reference,tick,sample)
			var old_turn:int=cached.turns
			cached.enemy_turn();reference.enemy_turn()
			if cached.enemies!=reference.enemies or cached.allies!=reference.allies or cached.player!=reference.player or cached.hp!=reference.hp or cached.enemy_actions!=reference.enemy_actions or cached.rng.state!=reference.rng.state or cached.player_boons!=reference.player_boons or cached.traps!=reference.traps or cached.finished!=reference.finished or cached.shield_turns!=reference.shield_turns:failures.append("full turn differential %d:%d"%[sample,tick])
			checks_local+=1
			if cached.turns!=old_turn+1 or cached.ai_cache_active or cached.ai_actor_cache_active:failures.append("full turn counter or cache scope %d:%d"%[sample,tick])
			checks_local+=1
			var acted:Dictionary={}
			var duplicate:bool=false
			for action in cached.enemy_actions:
				var uid:int=int(action.get("uid",-1))
				if acted.has(uid):duplicate=true
				acted[uid]=true
			if duplicate:failures.append("full turn duplicate action %d:%d"%[sample,tick])
			checks_local+=1
			var occupied:Dictionary={}
			var overlap:bool=false
			for e in cached.enemies:
				var uid:int=int(e.uid)
				if int(e.hp)<=0:continue
				if not cached.cells.has(e.pos) or e.pos==cached.player or occupied.has(e.pos) or cached.ally_at(e.pos)>=0:overlap=true
				occupied[e.pos]=true
				var visible:bool=cached.enemy_alert_eligible(e) and cached.distance(e.pos,cached.player)<=cached.enemy_awareness(e) and cached.enemy_line_of_sight(e.pos,cached.player)
				idle[uid]=int(idle.get(uid,0))+1 if visible and not acted.has(uid) else 0
				idle_peak=maxi(idle_peak,int(idle[uid]))
				if sample==7 and uid==204:
					if tick in [6,15,31]:
						print("KINDRIA_LEAFWISP_RESERVE tick=",tick," hold_turn=",e.get("reserve_hold_turn",-1)," current_turn=",cached.turns," target=",e.get("reserve_hold_target",Vector2i.ZERO))
						var board:Array[String]=[]
						for y in range(1,10):
							var line:String=""
							for x in range(1,10):
								var tile:=Vector2i(x,y)
								var ch:String="." if cached.cells.has(tile) else "#"
								if cached.traps.has(tile) or cached.player_traps.has(tile):ch="T"
								if tile==cached.stairs or tile==cached.relic or tile in cached.side_rewards:ch="R"
								if cached.ally_at(tile)>=0:ch="A"
								if cached.enemy_at(tile)>=0:ch="E"
								if tile==e.pos:ch="L"
								if tile==cached.player:ch="P"
								line+=ch
							board.append(line)
						var posts:Array[String]=[]
						var reserved:Dictionary=cached.enemy_pack_reserved_posts(e,cached.player)
						for tile in cached.cells:
							if not cached.enemy_ambush_safe_tile(tile) or not cached.enemy_strategy_attack_tile(e,tile,cached.player):continue
							var blockers:Array[int]=[]
							for other in cached.enemies:
								if cached.enemy_squad_partner(e,other) and cached.enemy_relief_blocks_lane(other,tile,cached.player):blockers.append(int(other.uid))
							posts.append("%s reserved=%s blockers=%s"%[str(tile),str(reserved.has(tile)),str(blockers)])
						var old_turn_for_probe:int=cached.turns
						cached.turns+=1
						var probe:Vector2i=cached.enemy_unstall_step(e,cached.player)
						cached.turns=old_turn_for_probe
						print("KINDRIA_LEAFWISP_BOARD tick=",tick," map=",board," actor=",e," eligible=",cached.enemy_opportunity_eligible(e)," current_attack=",cached.enemy_strategy_attack_tile(e,e.pos,cached.player)," recovery_probe=",probe," posts=",posts)
					leaf_trace.append("%d pos=%s target=%s action=%s pp=%d/%d cd=%d/%d stall=%d stuck=%d slow=%d"%[tick,str(e.pos),str(cached.player),str(acted.has(uid)),cached.enemy_move_pp(e,"primary"),cached.enemy_move_pp(e,"secondary"),int(e.get("cooldown",0)),int(e.get("alt_cooldown",0)),int(e.get("stall_count",0)),int(e.get("stuck_turns",0)),int(e.get("slow_turns",0))])
			if overlap:failures.append("full turn illegal occupancy %d:%d"%[sample,tick])
			checks_local+=1;rounds+=1
	if rounds==0:failures.append("full turn audit executed no turns")
	checks_local+=1
	print("KINDRIA_FULL_TURN_GAUNTLET turns=",rounds," checks=",checks_local," max_visible_idle=",idle_peak)
	for entry in leaf_trace:print("KINDRIA_LEAFWISP_FULL_TURN ",entry)
	return checks_local

# Exercise real public player inputs on generated floors, rather than
# teleporting the player or invoking the enemy scheduler in isolation.
func generated_gameplay_replay(failures:Array[String])->int:
	var checks_local:int=0
	var moves:int=0
	var attacks:int=0
	var power_attacks:int=0
	var diagonals:int=0
	var timings:Array[int]=[]
	# Keep all 18 original traces; the next 18 exercise powered attacks.
	for sample in range(36):
		var cached=Rules.new()
		var reference=Rules.new()
		cached.ai_cache_enabled=true;reference.ai_cache_enabled=false
		for arena in [cached,reference]:
			arena.setup(sample%3,24,0,false,false,932100+sample,sample%3,false)
		if cached.cells!=reference.cells or cached.player!=reference.player or cached.enemies!=reference.enemies:failures.append("generated replay initial parity %d"%sample)
		checks_local+=1
		for tick in range(48):
			if cached.finished or reference.finished:break
			var aim:=Vector2i.ZERO
			for d in Rules.DIR8:
				if cached.step_clear(cached.player,d) and cached.enemy_at(cached.player+d)>=0:
					aim=d;break
			var walk:=Vector2i.ZERO
			if aim==Vector2i.ZERO:
				# Rotate the search preference deterministically; periodically
				# prioritize a diagonal to exercise actual corner checks.
				var best_score:int=2147483647
				for offset in range(8):
					var d:Vector2i=Rules.DIR8[(sample+tick+offset)%8]
					var q:Vector2i=cached.player+d
					if not cached.step_clear(cached.player,d) or cached.ally_at(q)>=0 or cached.enemy_at(q)>=0:continue
					var nearest:int=100
					for other in cached.enemies:
						if int(other.hp)>0:nearest=mini(nearest,cached.enemy_step_distance(q,other.pos))
					var score:int=nearest*4+offset
					if tick%4==0 and d not in Rules.DIR:score-=12
					if score<best_score:best_score=score;walk=d
				if walk==Vector2i.ZERO:break
			var before:Vector2i=cached.player
			var power:bool=sample>=18 and aim!=Vector2i.ZERO and tick%3==0 and cached.energy>=2
			var start:int=Time.get_ticks_usec()
			var accepted:bool=cached.attack(power,aim) if aim!=Vector2i.ZERO else cached.move(before+walk)
			timings.append(Time.get_ticks_usec()-start)
			var replay_accepted:bool=reference.attack(power,aim) if aim!=Vector2i.ZERO else reference.move(before+walk)
			if accepted!=replay_accepted or cached.player!=reference.player or cached.enemies!=reference.enemies or cached.allies!=reference.allies or cached.hp!=reference.hp or cached.energy!=reference.energy or cached.turns!=reference.turns or cached.enemy_actions!=reference.enemy_actions or cached.rng.state!=reference.rng.state or cached.traps!=reference.traps or cached.player_traps!=reference.player_traps or cached.finished!=reference.finished or cached.belly_tenths!=reference.belly_tenths:failures.append("generated gameplay public input parity %d:%d"%[sample,tick])
			checks_local+=1
			if accepted:
				if aim!=Vector2i.ZERO:
					attacks+=1
					if power:power_attacks+=1
				else:
					moves+=1
					var delta:Vector2i=cached.player-before
					if absi(delta.x)==1 and absi(delta.y)==1:diagonals+=1
			var occupied:Dictionary={}
			var overlap:bool=false
			for other in cached.enemies:
				if int(other.hp)<=0:continue
				if not cached.cells.has(other.pos) or other.pos==cached.player or occupied.has(other.pos) or cached.ally_at(other.pos)>=0:overlap=true
				occupied[other.pos]=true
			if overlap or not cached.cells.has(cached.player):failures.append("generated gameplay occupancy %d:%d"%[sample,tick])
			checks_local+=1
			if cached.ai_cache_active or cached.ai_actor_cache_active or reference.ai_cache_active or reference.ai_actor_cache_active:failures.append("generated gameplay cache escaped input %d:%d"%[sample,tick])
			checks_local+=1
	if moves<=0 or attacks<=0 or diagonals<=0 or power_attacks<=0:failures.append("generated gameplay input coverage")
	checks_local+=1
	timings.sort()
	var p95:int=0 if timings.is_empty() else timings[int((timings.size()-1)*0.95)]
	print("KINDRIA_GENERATED_GAMEPLAY moves=",moves," attacks=",attacks," power_attacks=",power_attacks," diagonals=",diagonals," checks=",checks_local," p95_usec=",p95)
	return checks_local

# Rejected commands must not advance enemy turns, spend resources or roll RNG.
# UI messages may change; they are intentionally excluded from this snapshot.
func rejected_input_snapshot(arena)->Array:
	return [arena.player,arena.turns,arena.hp,arena.energy,arena.belly_tenths,arena.rng.state,arena.enemies.duplicate(true),arena.allies.duplicate(true),arena.move_pp.duplicate(true),arena.enemy_actions.duplicate(true),arena.finished]

func rejected_gameplay_inputs(failures:Array[String])->int:
	var checks_local:int=0
	for cache_mode in [true,false]:
		for sample in range(9):
			var arena=Rules.new()
			arena.ai_cache_enabled=cache_mode
			arena.setup(sample%3,24,0,false,false,943200+sample,sample%3,false)
			var before:Array=rejected_input_snapshot(arena)
			if arena.move(arena.player+Vector2i(2,0)) or rejected_input_snapshot(arena)!=before:failures.append("invalid long movement changed gameplay state")
			checks_local+=1
			if arena.attack(false,Vector2i(2,1)) or rejected_input_snapshot(arena)!=before:failures.append("invalid attack direction changed gameplay state")
			checks_local+=1
			if arena.cast_move("__invalid_kindria_move__",Vector2i(1,0)) or rejected_input_snapshot(arena)!=before:failures.append("unknown move changed gameplay state")
			checks_local+=1
			arena.energy=0
			before=rejected_input_snapshot(arena)
			if arena.attack(true,Vector2i(1,0)) or rejected_input_snapshot(arena)!=before:failures.append("unaffordable power attack changed gameplay state")
			checks_local+=1
		# Explicit corner obstruction, rotated across all four diagonals.
		for d in Rules.DIR8:
			if d in Rules.DIR:continue
			for side in range(2):
				var arena=Rules.new()
				arena.ai_cache_enabled=cache_mode
				arena.player=Vector2i(5,5)
				arena.cells[arena.player]=true
				arena.cells[arena.player+d]=true
				var open_side:Vector2i=Vector2i(d.x,0) if side==0 else Vector2i(0,d.y)
				arena.cells[arena.player+open_side]=true
				var before:Array=rejected_input_snapshot(arena)
				if arena.move(arena.player+d) or rejected_input_snapshot(arena)!=before:failures.append("blocked diagonal moved or advanced turn")
				checks_local+=1
				if arena.ai_cache_active or arena.ai_actor_cache_active:failures.append("rejected input leaked cache")
				checks_local+=1
	print("KINDRIA_REJECTED_GAMEPLAY_INPUTS checks=",checks_local)
	return checks_local

func run_checks()->void:
	if "--ai-integration" in OS.get_cmdline_user_args():
		var integration_failures:Array[String]=[]
		var integration_checks:int=enemy_adversarial_gauntlet(integration_failures)+enemy_integration_gauntlet(integration_failures)+living_dungeon_gauntlet(integration_failures)+full_turn_intelligence_gauntlet(integration_failures)+generated_gameplay_replay(integration_failures)+rejected_gameplay_inputs(integration_failures)
		print("KINDRIA_AI_INTEGRATION_RESULT checks=",integration_checks," failures=",integration_failures.size())
		for failure in integration_failures:push_error(failure)
		quit(0 if integration_failures.is_empty() else 1);return
	for mode in ["--history-write","--history-read"]:
		if mode in OS.get_cmdline_user_args():restart_check(mode);return
	var failures:Array[String]=[]
	var signatures:Dictionary={}
	var families:Dictionary={}
	var profiles:Dictionary={}
	var timings:Array[int]=[]
	var history:Array[String]=[]
	var retries:int=0
	var checks:int=0
	var lucky:int=0
	var optional_chambers:int=0
	var encounter_profiles:Dictionary={}
	var treasure_seen:Dictionary={}
	var treasure_ranks:Dictionary={}
	var treasure_floors:int=0
	var encounter_moves:Dictionary={}
	var expedition_count:int=1152 if "--long" in OS.get_cmdline_user_args() else 256
	var expected_floors:int=expedition_count*4
	var rollover_checks:int=0
	var forced_retries:int=0
	for expedition in range(expedition_count):
		var run=Rules.new()
		run.recent_shapes.assign(history)
		for floor_id in range(1,5):
			var start:int=Time.get_ticks_usec()
			if floor_id==1:
				run.setup(expedition%3,24,0,false,false,97121+expedition*97,0,false)
			else:
				run.floor_number=floor_id
				run.generate_floor()
			timings.append(Time.get_ticks_usec()-start)
			var context:String="expedition=%d floor=%d seed=%d"%[expedition,floor_id,run.seed_value]
			if signatures.has(run.shape_signature):failures.append("duplicate "+context)
			signatures[run.shape_signature]=true
			families[run.topology_family]=true
			profiles[Vector2i(run.structure_profile,run.network_profile)]=true
			retries+=run.layout_retries
			if run.player==run.stairs:lucky+=1
			optional_chambers+=run.side_chambers.size()
			if not run.stairs_available() or not run.cells.has(run.player) or not run.cells.has(run.stairs):failures.append("stairs "+context)
			var visited:Dictionary={}
			var queue:Array[Vector2i]=[run.player]
			visited[run.player]=true
			var cursor:int=0
			var bounds_ok:bool=true
			while cursor<queue.size():
				var tile:Vector2i=queue[cursor];cursor+=1
				if not run.floor_bounds.has_point(tile):bounds_ok=false
				for direction in run.DIR:
					var next:Vector2i=tile+direction
					if run.cells.has(next) and not visited.has(next):
						visited[next]=true;queue.append(next)
			if visited.size()!=run.cells.size() or not visited.has(run.stairs):failures.append("connectivity "+context)
			if not bounds_ok or run.rooms.size()<3 or run.rooms.size()>12:failures.append("bounds "+context)
			var spawns_ok:bool=true
			var occupied:Dictionary={}
			for enemy in run.enemies:
				var q:Vector2i=enemy.pos
				if occupied.has(q) or not run.cells.has(q) or q==run.player or q==run.stairs:spawns_ok=false
				occupied[q]=true
			for reward in run.side_rewards:
				if run.loot.get(reward,"")!="material" or occupied.has(reward) or run.traps.has(reward):spawns_ok=false
			if not spawns_ok:failures.append("spawn integrity "+context)
			if not run.recent_shapes.has(run.shape_signature):failures.append("history "+context)
			var encounter:int=run.encounter_profile
			encounter_profiles[encounter]=int(encounter_profiles.get(encounter,0))+1
			var moved:=Vector3i(run.encounter_enemy_count,run.encounter_loot_count,run.encounter_trap_count)
			encounter_moves[encounter]=encounter_moves.get(encounter,Vector3i.ZERO)+moved
			var caps:Vector3i=[Vector3i.ZERO,Vector3i(3,0,0),Vector3i(0,4,0),Vector3i(2,3,0),Vector3i(0,1,3)][encounter]
			if moved.x<0 or moved.y<0 or moved.z<0 or moved.x>caps.x or moved.y>caps.y or moved.z>caps.z:failures.append("encounter relocation budget "+context)
			if encounter==0:
				if run.encounter_room!=-1 or moved!=Vector3i.ZERO:failures.append("classic isolation "+context)
			elif run.encounter_room<0 or run.encounter_room>=run.rooms.size():failures.append("encounter room index "+context)
			else:
				var encounter_bounds:Rect2i=run.rooms[run.encounter_room]
				if encounter_bounds.has_point(run.player) or encounter_bounds.has_point(run.stairs) or encounter_bounds.has_point(run.relic) or run.encounter_room==run.monster_house_room:failures.append("encounter isolation "+context)
				var local_enemies:int=0
				var local_loot:int=0
				var local_traps:int=0
				for e in run.enemies:
					if encounter_bounds.has_point(e.pos):local_enemies+=1
				for p in run.loot:
					if encounter_bounds.has_point(p):local_loot+=1
				for p in run.traps:
					if encounter_bounds.has_point(p):local_traps+=1
				if local_enemies<moved.x or local_loot<moved.y or local_traps<moved.z:failures.append("encounter relocation integrity "+context)
			if (floor_id==1 or run.floor_kind==3) and encounter!=0:failures.append("protected floor encounter "+context)
			var treasure_ok:bool=run.treasure_tiles.size()==run.treasure_kinds.size() and run.treasure_tiles.size()<=(2 if floor_id>=3 else 1)
			if not run.treasure_tiles.is_empty():treasure_floors+=1
			var found:Dictionary={}
			for i in range(run.treasure_tiles.size()):
				var tile:Vector2i=run.treasure_tiles[i]
				var item:String=run.treasure_kinds[i]
				if found.has(tile) or run.loot.get(tile,"")!=item or tile==run.player or tile==run.stairs or tile==run.relic or tile in run.side_rewards or run.enemy_at(tile)>=0 or run.traps.has(tile):treasure_ok=false
				found[tile]=true
				treasure_seen[item]=int(treasure_seen.get(item,0))+1
				if item.begins_with("manual:"):
					var id:String=item.trim_prefix("manual:")
					if not Rules.MOVE_LIBRARY.has(id):treasure_ok=false;continue
					var move:Dictionary=Rules.MOVE_LIBRARY[id]
					var level:int=int(move.learn_level)
					treasure_ranks[level]=true
					if move.type not in Rules.TREASURE_TYPES[run.region] or (level>=8 and floor_id<3) or (level>=15 and floor_id<4):treasure_ok=false
				elif item not in ["ward_band","force_band"]:treasure_ok=false
			if (floor_id==1 or run.floor_kind==3) and not found.is_empty():treasure_ok=false
			if not treasure_ok:failures.append("treasure integrity "+context)
			checks+=11
		if history.size()+4>run.SHAPE_HISTORY_CAP:
			var dropped:int=history.size()+4-run.SHAPE_HISTORY_CAP
			if run.recent_shapes.size()!=run.SHAPE_HISTORY_CAP or run.recent_shapes.front()!=history[dropped]:failures.append("history rollover ordering")
			rollover_checks+=1;checks+=1
		history.assign(run.recent_shapes)
	if treasure_floors==0 or treasure_seen.size()<18 or treasure_ranks.size()!=3 or not treasure_seen.has("ward_band") or not treasure_seen.has("force_band"):failures.append("treasure coverage")
	checks+=1
	print("KINDRIA_TREASURES floors=",treasure_floors," distinct=",treasure_seen.size()," ranks=",treasure_ranks.keys()," items=",treasure_seen)
	if encounter_profiles.size()!=Rules.ENCOUNTER_PROFILES.size():failures.append("encounter profile coverage")
	for profile in range(1,Rules.ENCOUNTER_PROFILES.size()):
		if encounter_moves.get(profile,Vector3i.ZERO)==Vector3i.ZERO:failures.append("encounter realization "+str(profile))
	checks+=5
	print("KINDRIA_ROOM_ENCOUNTERS ",encounter_profiles," relocated=",encounter_moves)
	if signatures.size()!=expected_floors or history.size()!=mini(expected_floors,Rules.SHAPE_HISTORY_CAP):failures.append("unique history coverage")
	if families.size()!=23:failures.append("normal family coverage")
	if lucky==0:failures.append("same tile stairs not observed")
	if optional_chambers==0:failures.append("optional chambers not observed")
	checks+=4
	for region_id in range(3):
		var final_run=Rules.new()
		final_run.setup(region_id,24,0,true,false,90117+region_id,0,false)
		final_run.floor_number=final_run.floor_count
		final_run.generate_floor()
		if final_run.stairs_available() or final_run.player==final_run.stairs:failures.append("guardian finale isolation")
		checks+=1
	# Re-enter the same seeded floor with only canonical history supplied.
	for seed_index in range(64):
		var original=Rules.new()
		original.setup(seed_index%3,24,0,false,false,840001+seed_index,0,false)
		var replay=Rules.new()
		replay.recent_shapes.assign(original.recent_shapes)
		replay.setup(seed_index%3,24,0,false,false,840001+seed_index,0,false)
		if replay.shape_history_hits<1 or replay.shape_signature==original.shape_signature or replay.layout_retries<1:failures.append("forced canonical retry "+str(seed_index))
		forced_retries+=replay.layout_retries;checks+=1
	if expedition_count>256 and rollover_checks==0:failures.append("missing history rollover")
	checks+=1
	# Exercise every encounter recipe without relying on the natural event probability.
	var house_profiles:Dictionary={}
	for seed_id in range(192):
		var house=Rules.new()
		house.setup(seed_id%3,24,0,false,false,120003+seed_id,0,false)
		if not house.prepare_monster_house(true):continue
		var profile:int=house.monster_house_profile
		house_profiles[profile]=int(house_profiles.get(profile,0))+1
		var room:Rect2i=house.rooms[house.monster_house_room]
		var entry:Vector2i=room.get_center()
		if entry==house.stairs or entry==house.relic or house.enemy_at(entry)>=0 or not house.cells.has(entry):
			for tile in house.cells:
				if room.has_point(tile) and tile!=house.stairs and tile!=house.relic and house.enemy_at(tile)<0 and house.ally_at(tile)<0:
					entry=tile;break
		house.player=entry
		var before:int=house.enemies.size()
		if not house.trigger_monster_house():failures.append("house trigger "+str(seed_id))
		var count:int=house.monster_house_remaining()
		if count<1 or count>house.MONSTER_HOUSE_CAP or house.enemies.size()!=before+count:failures.append("house budget "+str(seed_id))
		var occupied:Dictionary={}
		for e in house.enemies:
			if occupied.has(e.pos) or not house.cells.has(e.pos) or e.pos==house.player or e.pos==house.stairs:failures.append("house placement "+str(seed_id))
			occupied[e.pos]=true
			if bool(e.get("monster_house",false)):
				var index:int=int(e.uid)-house.MONSTER_HOUSE_UID_BASE
				if profile in [1,2,3] and int(e.kind)!=house.house_enemy_kind(profile,index):failures.append("house composition "+str(seed_id))
		if house.trigger_monster_house() or not house.stairs_available():failures.append("house duplicate or stair lock "+str(seed_id))
		checks+=4
	if house_profiles.size()!=Rules.HOUSE_PROFILES.size():failures.append("house profile coverage")
	checks+=1
	print("KINDRIA_HOUSE_PROFILES ",house_profiles)
	# Exploration bookkeeping uses visits, not the minimap's reveal radius.
	var full_discoveries:int=0
	var side_discoveries:int=0
	for seed_id in range(128):
		var explorer=Rules.new()
		explorer.setup(seed_id%3,24,0,false,false,180003+seed_id,0,false)
		explorer.floor_number=explorer.floor_count
		explorer.generate_floor()
		if explorer.exploration_count()!=1 or explorer.exploration_coin_bonus()!=0 or explorer.exploration_material_bonus()!=0:failures.append("exploration initial progress")
		for room in explorer.rooms:
			explorer.player=explorer.center(room);explorer.reveal();explorer.reveal()
		if explorer.exploration_count()!=explorer.rooms.size():failures.append("exploration unique room visits")
		if not explorer.side_chambers.is_empty() and explorer.exploration_material_bonus()!=0:failures.append("side chamber required for full discovery")
		for room in explorer.side_chambers:
			explorer.player=explorer.center(room);explorer.reveal();explorer.reveal()
			side_discoveries+=1
		if explorer.exploration_count()!=explorer.exploration_total() or explorer.exploration_material_bonus()!=1:failures.append("full discovery payout eligibility")
		var coins_before:int=explorer.coins
		var materials_before:int=explorer.materials
		var expected_coins:int=explorer.exploration_coin_bonus()
		explorer.player=explorer.stairs
		if not explorer.descend() or not explorer.finished or explorer.coins!=coins_before+expected_coins or explorer.materials!=materials_before+1 or expected_coins>6:failures.append("exploration settlement")
		if explorer.descend() or explorer.coins!=coins_before+expected_coins or explorer.materials!=materials_before+1:failures.append("duplicate exploration settlement")
		full_discoveries+=1;checks+=6
	if side_discoveries==0:failures.append("side discovery coverage")
	checks+=1
	var skip=Rules.new()
	skip.setup(0,24,0,false,false,192021,0,false)
	var skip_materials:int=skip.materials
	skip.player=skip.stairs
	if not skip.descend() or skip.materials!=skip_materials or skip.explored_side_chambers.size()!=0 or skip.exploration_count()!=1:failures.append("optional exploration and next floor reset")
	checks+=1
	print("KINDRIA_EXPLORATION full=",full_discoveries," side_chambers=",side_discoveries)
	# Verify all trap effects, single-use settlement and protection.
	var trap_coverage:Dictionary={}
	for seed_id in range(128):
		var trap_run=Rules.new()
		trap_run.setup(seed_id%3,24,0,false,false,230003+seed_id,0,false)
		trap_run.floor_number=4;trap_run.generate_floor()
		for p in trap_run.traps:
			var kind:String=str(trap_run.traps[p])
			trap_coverage[kind]=int(trap_coverage.get(kind,0))+1
			if kind not in Rules.FLOOR_TRAP_KINDS or not trap_run.cells.has(p) or p==trap_run.player or p==trap_run.stairs or p==trap_run.relic or p in trap_run.side_rewards:failures.append("trap placement")
		checks+=1
	if trap_coverage.size()!=Rules.FLOOR_TRAP_KINDS.size():failures.append("trap coverage")
	checks+=1
	var fixture=Rules.new()
	var tile:=Vector2i(2,2)
	for kind in Rules.FLOOR_TRAP_KINDS+["legacy"]:
		fixture.hp=20;fixture.energy=5;fixture.belly_tenths=1000
		fixture.player_slow_turns=0;fixture.weakened_strikes=0
		fixture.traps[tile]=true if kind=="legacy" else kind
		if not fixture.trigger_floor_trap(tile) or fixture.trigger_floor_trap(tile):failures.append("trap single use "+kind)
		var valid:bool=true
		match kind:
			"snare":valid=fixture.player_slow_turns==4 and fixture.hp==20
			"drain":valid=fixture.energy==3 and fixture.hp==20
			"hunger":valid=fixture.belly_tenths==920 and fixture.hp==20
			"weaken":valid=fixture.weakened_strikes==2 and fixture.hp==20
			_:valid=fixture.hp==17
		if not valid:failures.append("trap effect "+kind)
		checks+=2
	fixture.shield_kind="safeguard";fixture.shield_turns=3
	fixture.player_slow_turns=0;fixture.weakened_strikes=0
	for kind in ["snare","weaken"]:
		fixture.traps[tile]=kind;fixture.trigger_floor_trap(tile)
	if fixture.player_slow_turns!=0 or fixture.weakened_strikes!=0:failures.append("trap safeguard")
	checks+=1
	fixture.hp=1;fixture.energy=0;fixture.belly_tenths=10
	for kind in ["spike","drain","hunger"]:
		fixture.traps[tile]=kind;fixture.trigger_floor_trap(tile)
	if fixture.hp!=1 or fixture.energy!=0 or fixture.belly_tenths!=10:failures.append("trap resource bounds")
	checks+=1
	print("KINDRIA_FLOOR_TRAPS ",trap_coverage)
	# Ordinary ecosystem roles must preserve original combat kits and spawn budgets.
	var role_coverage:Dictionary={}
	for seed_id in range(128):
		var ecosystem=Rules.new()
		ecosystem.setup(seed_id%3,24,0,false,false,270003+seed_id,0,false)
		for e in ecosystem.enemies:
			if e.has("ecology_role"):failures.append("first floor ecology isolation")
		ecosystem.floor_number=4;ecosystem.generate_floor()
		for e in ecosystem.enemies:
			if ecosystem.floor_kind==3:
				if e.has("ecology_role"):failures.append("restorative ecology isolation")
				continue
			var role:String=str(e.get("ecology_role",""))
			role_coverage[role]=int(role_coverage.get(role,0))+1
			if role not in Rules.ENEMY_ECOLOGY_ROLES or e.get("ecology_home")!=e.pos or not ecosystem.cells.has(e.pos):failures.append("ecology role integrity")
			if ecosystem.enemy_awareness(e)!=(8 if role=="scout" else 4 if role=="sentry" else 6):failures.append("ecology awareness")
		checks+=2
	if role_coverage.size()!=Rules.ENEMY_ECOLOGY_ROLES.size():failures.append("ecology coverage")
	checks+=1
	var patrol_fixture=Rules.new()
	patrol_fixture.player=Vector2i(14,14)
	patrol_fixture.stairs=Vector2i(5,4)
	patrol_fixture.relic=Vector2i(4,5)
	patrol_fixture.cells.clear()
	for y in range(1,17):
		for x in range(1,17):patrol_fixture.cells[Vector2i(x,y)]=true
	var home:=Vector2i(4,4)
	patrol_fixture.traps[Vector2i(3,4)]="spike"
	patrol_fixture.enemies.append({"uid":0,"pos":home,"hp":20,"kind":0,"ecology_role":"roamer","ecology_home":home})
	var steps:int=0
	for tick in range(16):
		var old:Vector2i=patrol_fixture.enemies[0].pos
		patrol_fixture.enemy_turn_actions()
		var next:Vector2i=patrol_fixture.enemies[0].pos
		if next!=old:steps+=1
		if patrol_fixture.distance(next,home)>3 or patrol_fixture.distance(next,old)>1 or next==patrol_fixture.stairs or next==patrol_fixture.relic or patrol_fixture.traps.has(next):failures.append("patrol movement bounds")
		checks+=1
	if steps==0:failures.append("patrol realization")
	patrol_fixture.enemies[0]["stuck_turns"]=3
	if patrol_fixture.enemy_patrol_destination(patrol_fixture.enemies[0])!=patrol_fixture.enemies[0].pos:failures.append("patrol immobilization")
	if patrol_fixture.enemy_awareness({"monster_house":true})<100:failures.append("house pursuit isolation")
	checks+=3
	print("KINDRIA_ENEMY_ECOLOGY ",role_coverage," patrol_steps=",steps)
	# Real corridor congestion: a blocked route may still have a useful prefix.
	var navigation=Rules.new()
	navigation.cells.clear()
	for x in range(1,10):navigation.cells[Vector2i(x,3)]=true
	navigation.player=Vector2i(9,3)
	var origin:=Vector2i(1,3)
	navigation.enemies.append({"uid":0,"pos":origin,"hp":20,"kind":0})
	navigation.enemies.append({"uid":1,"pos":Vector2i(5,3),"hp":20,"kind":0})
	if not navigation.route(origin,navigation.player,true).is_empty():failures.append("blocked corridor direct route")
	var partial:Array[Vector2i]=navigation.enemy_approach_route(origin,navigation.player)
	if partial!=[Vector2i(2,3),Vector2i(3,3),Vector2i(4,3)]:failures.append("blocked corridor partial approach")
	if not navigation.enemy_approach_route(Vector2i(4,3),navigation.player).is_empty():failures.append("blocked corridor wait")
	checks+=3
	# A detour is preferred when an unobstructed full route exists.
	for x in range(4,7):navigation.cells[Vector2i(x,2)]=true
	var detour:Array[Vector2i]=navigation.enemy_approach_route(origin,navigation.player)
	if detour.is_empty() or detour.back()!=navigation.player or Vector2i(5,3) in detour or Vector2i(5,2) not in detour:failures.append("congestion detour")
	checks+=1
	# Live allies block traversal; defeated allies do not.
	navigation.allies.append({"pos":Vector2i(5,2),"hp":5})
	var blocked_detour:Array[Vector2i]=navigation.enemy_approach_route(origin,navigation.player)
	if blocked_detour.is_empty() or blocked_detour.back()==navigation.player or Vector2i(5,2) in blocked_detour:failures.append("ally occupancy")
	navigation.allies[0].hp=0
	if navigation.enemy_approach_route(origin,navigation.player)!=detour:failures.append("defeated ally occupancy")
	checks+=2
	# Seeded routes must retain valid adjacency, determinism and target semantics.
	for seed_id in range(128):
		var walker=Rules.new()
		walker.setup(seed_id%3,24,0,false,false,290003+seed_id,0,false)
		for e in walker.enemies:
			var p:Vector2i=e.pos
			var route_a:Array[Vector2i]=walker.enemy_approach_route(p,walker.player)
			var route_b:Array[Vector2i]=walker.enemy_approach_route(p,walker.player)
			var direct_route:Array[Vector2i]=walker.route(p,walker.player,true,true,true)
			if route_a!=route_b or (not direct_route.is_empty() and route_a!=direct_route):failures.append("navigation determinism")
			for q in route_a:
				if not walker.step_clear(p,q-p) or walker.enemy_at(q)>=0 or walker.ally_at(q)>=0:failures.append("navigation path integrity")
				p=q
		checks+=2
	print("KINDRIA_NAVIGATION congestion=3 detour=1 occupancy=2 seeded_floors=128")
	# The shortest legal pursuit now uses diagonals in open terrain; a wall
	# on either orthogonal side prohibits the corresponding corner crossing.
	var octant_route=Rules.new()
	for oct_y in range(1,8):
		for oct_x in range(1,8):octant_route.cells[Vector2i(oct_x,oct_y)]=true
	var oct_start:=Vector2i(4,4)
	for oct_dir in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		octant_route.player=oct_start+oct_dir*2
		var oct_path:Array[Vector2i]=octant_route.enemy_approach_route(oct_start,octant_route.player)
		if oct_path!=[oct_start+oct_dir,octant_route.player]:failures.append("pursuit shortest diagonal direction")
		checks+=1
		var oct_wall:Vector2i=oct_start+Vector2i(oct_dir.x,0)
		octant_route.cells.erase(oct_wall)
		var oct_blocked:Array[Vector2i]=octant_route.enemy_approach_route(oct_start,octant_route.player)
		if oct_blocked.is_empty() or oct_blocked[0]==oct_start+oct_dir or oct_blocked.back()!=octant_route.player:failures.append("pursuit blocked diagonal corner")
		var oct_previous:Vector2i=oct_start
		for oct_tile in oct_blocked:
			if not octant_route.step_clear(oct_previous,oct_tile-oct_previous):failures.append("pursuit blocked corner path integrity")
			oct_previous=oct_tile
		checks+=1
		octant_route.cells[oct_wall]=true
	print("KINDRIA_OCTANT_PURSUIT checks=8")
	# Real zero-PP melee dispatch from each octant, not just geometric aim.
	for melee_dir in Rules.DIR8:
		var melee_arena=Rules.new()
		for melee_y in range(1,8):
			for melee_x in range(1,8):melee_arena.cells[Vector2i(melee_x,melee_y)]=true
		melee_arena.player=Vector2i(4,4)
		melee_arena.hp=100;melee_arena.max_hp=100;melee_arena.belly_tenths=1000
		var melee_actor:Dictionary={"uid":990,"pos":melee_arena.player-melee_dir,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0,"stages":{"accuracy":10}}
		melee_arena.enemies.append(melee_actor)
		var melee_origin:Vector2i=melee_actor.pos
		if not melee_arena.enemy_melee_adjacent(melee_origin,melee_arena.player):failures.append("eight direction basic strike geometry")
		melee_arena.enemy_turn_actions()
		if melee_arena.enemy_actions.size()!=1 or str(melee_arena.enemy_actions[0].get("phase",""))!="attack" or melee_actor.pos!=melee_origin or melee_actor.pp_primary!=0:failures.append("eight direction zero PP basic strike dispatch")
		checks+=2
		if melee_dir.x!=0 and melee_dir.y!=0:
			melee_arena.cells.erase(melee_origin+Vector2i(melee_dir.x,0))
			if melee_arena.enemy_melee_adjacent(melee_origin,melee_arena.player):failures.append("basic strike cannot cross closed corner")
			checks+=1
	print("KINDRIA_OCTANT_BASIC_STRIKE checks=20")
	# Modern recovery: no redundant movement from an already legal diagonal
	# strike, and a diagonal opening is usable when every other step is unsafe.
	var recovery8=Rules.new()
	for ry in range(1,8):
		for rx in range(1,8):recovery8.cells[Vector2i(rx,ry)]=true
	recovery8.player=Vector2i(4,4);recovery8.hp=100;recovery8.max_hp=100
	recovery8.stairs=Vector2i(7,7);recovery8.relic=Vector2i(7,6);recovery8.turns=22
	var recovery8_actor:Dictionary={"uid":991,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	recovery8.enemies.append(recovery8_actor)
	if recovery8.enemy_immediate_recovery_step(recovery8_actor,recovery8.player)!=recovery8_actor.pos:failures.append("modern recovery keeps legal diagonal melee")
	checks+=1
	recovery8_actor.pos=Vector2i(2,2)
	for rd in Rules.DIR8:
		if rd!=Vector2i(1,1):recovery8.traps[recovery8_actor.pos+rd]="snare"
	if recovery8.enemy_immediate_recovery_step(recovery8_actor,recovery8.player)!=Vector2i(3,3):failures.append("modern recovery uses diagonal opening")
	checks+=1
	recovery8_actor["squad_loss_turn"]=21;recovery8_actor["squad_loss_tile"]=Vector2i(3,3)
	if recovery8.enemy_witnessed_vacancy_step(recovery8_actor,recovery8.player)!=Vector2i(3,3):failures.append("modern casualty diagonal replacement")
	checks+=1
	recovery8.cells.erase(Vector2i(3,2))
	if recovery8.enemy_immediate_recovery_step(recovery8_actor,recovery8.player)!=recovery8_actor.pos or recovery8.enemy_witnessed_vacancy_step(recovery8_actor,recovery8.player)!=recovery8_actor.pos:failures.append("modern recovery rejects closed diagonal corner")
	checks+=1
	if recovery8_actor.pos!=Vector2i(2,2) or recovery8_actor.pp_primary!=0 or not recovery8.enemy_actions.is_empty():failures.append("modern recovery planning purity")
	checks+=1
	var lane8=Rules.new()
	for ly in range(1,9):
		for lx in range(1,9):lane8.cells[Vector2i(lx,ly)]=true
	lane8.player=Vector2i(4,4);lane8.hp=100;lane8.turns=22;lane8.ai_wait_audit_enabled=true
	var lane8_actor:Dictionary={"uid":992,"pos":Vector2i(4,6),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	lane8.enemies.append(lane8_actor)
	var lane8_shooter:Dictionary={"uid":993,"pos":Vector2i(6,4),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	lane8.enemies.append(lane8_shooter)
	for ld in Rules.DIR8:
		if ld!=Vector2i.RIGHT:
			lane8.enemies.append({"uid":994+lane8.enemies.size(),"pos":lane8.player+ld,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	if not lane8.enemy_firing_lane_frontline(lane8_actor,lane8.player):failures.append("modern lane hold complete octant formation")
	checks+=1
	lane8.enemy_audit_frontline_wait(lane8_actor,lane8.player)
	if lane8.ai_wait_audit.get(992,{}).get("reason","")!="friendly_lane":failures.append("modern lane audit closed octant formation")
	checks+=1
	lane8.enemies.pop_back()
	if lane8.enemy_firing_lane_frontline(lane8_actor,lane8.player) or not lane8.enemy_released_firing_post(lane8_actor,lane8.player):failures.append("modern lane hold releases open diagonal")
	checks+=1
	lane8.enemy_audit_frontline_wait(lane8_actor,lane8.player)
	if int(lane8.ai_wait_audit.get(992,{}).get("free",0))<1:failures.append("modern lane audit records free diagonal")
	checks+=1
	print("KINDRIA_OCTANT_RECOVERY checks=9")
	# Memory follows only the last observed position and expires by global turn.
	var memory_fixture=Rules.new()
	for x in range(1,18):memory_fixture.cells[Vector2i(x,3)]=true
	var memory_origin:=Vector2i(2,3)
	var known:=Vector2i(5,3)
	var hidden:=Vector2i(17,3)
	for role in Rules.ENEMY_ECOLOGY_ROLES:
		var actor:Dictionary={"pos":memory_origin,"ecology_role":role}
		memory_fixture.turns=10
		var duration:int=memory_fixture.enemy_memory_duration(actor)
		if memory_fixture.enemy_pursuit_target(actor,known)!=known or actor.get("last_seen_player")!=known:failures.append("memory acquisition "+role)
		memory_fixture.turns=11
		if memory_fixture.enemy_pursuit_target(actor,hidden)!=known or int(actor.get("last_seen_until",-1))!=10+duration:failures.append("memory no hidden refresh "+role)
		memory_fixture.turns=10+duration
		if memory_fixture.enemy_pursuit_target(actor,hidden)!=known:failures.append("memory last valid turn "+role)
		memory_fixture.turns+=1
		if memory_fixture.enemy_pursuit_target(actor,hidden)!=memory_origin or actor.has("last_seen_player"):failures.append("memory expiry "+role)
		memory_fixture.enemy_pursuit_target(actor,known)
		actor.pos=known
		if memory_fixture.enemy_pursuit_target(actor,hidden)!=known or actor.has("last_seen_player"):failures.append("memory reached target "+role)
		checks+=5
	var legacy_actor:Dictionary={"pos":memory_origin}
	if memory_fixture.enemy_pursuit_target(legacy_actor,hidden)!=memory_origin or legacy_actor.has("last_seen_player"):failures.append("legacy memory isolation")
	if memory_fixture.enemy_pursuit_target({"pos":memory_origin,"monster_house":true},hidden)!=hidden:failures.append("house memory isolation")
	checks+=2
	# Exercise the real enemy turn branch: approach old target then stop, not the new location.
	memory_fixture.turns=0
	memory_fixture.player=Vector2i(7,3)
	memory_fixture.enemies.append({"uid":0,"pos":memory_origin,"hp":20,"kind":0,"ecology_role":"hunter","ecology_home":memory_origin})
	memory_fixture.enemy_turn_actions()
	if memory_fixture.enemies[0].pos!=Vector2i(3,3):failures.append("memory initial pursuit")
	memory_fixture.player=hidden
	for expected_x in range(4,8):
		memory_fixture.enemy_turn_actions()
		if memory_fixture.enemies[0].pos!=Vector2i(expected_x,3):failures.append("memory movement")
		checks+=1
	memory_fixture.enemy_turn_actions()
	if memory_fixture.enemies[0].pos!=Vector2i(7,3) or memory_fixture.enemies[0].has("last_seen_player"):failures.append("memory stop after search")
	checks+=2
	print("KINDRIA_ENEMY_MEMORY roles=4 pursuit_steps=5 expiry=4")
	# Visibility must be reciprocal, reject walls and strict diagonal corners.
	var sight=Rules.new()
	for y in range(1,10):
		for x in range(1,10):sight.cells[Vector2i(x,y)]=true
	var eye:=Vector2i(2,3)
	var visible:=Vector2i(5,3)
	var sight_hidden:=Vector2i(5,5)
	if not sight.enemy_line_of_sight(eye,visible) or not sight.enemy_line_of_sight(visible,eye):failures.append("open sight")
	sight.cells.erase(Vector2i(4,3))
	if sight.enemy_line_of_sight(eye,visible) or sight.enemy_line_of_sight(visible,eye):failures.append("wall sight")
	sight.cells[Vector2i(4,3)]=true
	sight.cells.erase(Vector2i(3,3))
	if sight.enemy_line_of_sight(eye,Vector2i(3,4)) or sight.enemy_line_of_sight(Vector2i(3,4),eye):failures.append("corner sight")
	sight.cells[Vector2i(3,3)]=true
	if not sight.enemy_line_of_sight(eye,Vector2i(3,4)):failures.append("open diagonal sight")
	checks+=4
	var watcher:Dictionary={"pos":eye,"ecology_role":"scout"}
	sight.turns=1
	if sight.enemy_pursuit_target(watcher,visible)!=visible:failures.append("sight acquisition")
	sight.cells.erase(Vector2i(3,4))
	sight.turns=2
	if sight.enemy_line_of_sight(eye,sight_hidden) or sight.enemy_pursuit_target(watcher,sight_hidden)!=visible or int(watcher.get("last_seen_until",0))!=7:failures.append("wall memory")
	sight.cells[Vector2i(3,4)]=true
	if sight.enemy_pursuit_target(watcher,sight_hidden)!=sight_hidden or watcher.get("last_seen_player")!=sight_hidden:failures.append("sight reacquisition")
	checks+=3
	var sight_pairs:int=0
	for seed_id in range(128):
		var layout=Rules.new()
		layout.setup(seed_id%3,24,0,false,false,310003+seed_id,0,false)
		for e in layout.enemies:
			var p:Vector2i=e.pos
			for d in [Vector2i(1,1),Vector2i(3,2),Vector2i(-2,3),Vector2i(0,-3),Vector2i(-3,-2)]:
				var q:Vector2i=p+d
				if layout.enemy_line_of_sight(p,q)!=layout.enemy_line_of_sight(q,p):failures.append("asymmetric sight")
				sight_pairs+=1
		checks+=1
	print("KINDRIA_ENEMY_SIGHT seeded_pairs=",sight_pairs," fixtures=7")
	# Local search explores only the remembered neighborhood with a finite turn budget.
	var search_fixture=Rules.new()
	search_fixture.ai_legacy_cardinal_replay=true # Archived cardinal search behavior.
	for y in range(1,10):
		for x in range(1,20):search_fixture.cells[Vector2i(x,y)]=true
	var search_anchor:=Vector2i(4,4)
	var remote_player:=Vector2i(19,9)
	search_fixture.player=remote_player
	search_fixture.stairs=Vector2i(5,4)
	search_fixture.relic=Vector2i(4,5)
	search_fixture.traps[Vector2i(3,4)]="spike"
	var search_steps:int=0
	for role in Rules.ENEMY_ECOLOGY_ROLES:
		var search_actor:Dictionary={"uid":0,"pos":search_anchor,"hp":20,"ecology_role":role,"ecology_search_enabled":true,"last_seen_player":search_anchor,"last_seen_until":20}
		search_fixture.turns=10
		var budget:int=3 if role=="scout" else 1 if role=="sentry" else 2
		var visited_search:Dictionary={search_anchor:true}
		for tick in range(budget):
			var from:Vector2i=search_actor.pos
			var candidate:Vector2i=search_fixture.enemy_pursuit_target(search_actor,remote_player)
			if candidate==from or visited_search.has(candidate) or search_fixture.distance(from,candidate)!=1 or search_fixture.distance(search_anchor,candidate)>(3 if role=="scout" else 2) or candidate==search_fixture.stairs or candidate==search_fixture.relic or search_fixture.traps.has(candidate):failures.append("local search step "+role)
			visited_search[candidate]=true;search_actor.pos=candidate
			search_fixture.turns+=1;search_steps+=1
			checks+=1
		if search_fixture.enemy_pursuit_target(search_actor,remote_player)!=search_actor.pos or search_actor.has("search_anchor"):failures.append("local search expiry "+role)
		checks+=1
	var reacquire_actor:Dictionary={"uid":0,"pos":search_anchor,"hp":20,"ecology_role":"scout","ecology_search_enabled":true,"last_seen_player":search_anchor,"last_seen_until":20}
	search_fixture.turns=10
	search_fixture.enemy_pursuit_target(reacquire_actor,remote_player)
	var new_target:=Vector2i(4,2)
	if not reacquire_actor.has("search_anchor") or search_fixture.enemy_pursuit_target(reacquire_actor,new_target)!=new_target or reacquire_actor.has("search_anchor") or reacquire_actor.get("last_seen_player")!=new_target:failures.append("local search reacquisition")
	checks+=1
	print("KINDRIA_ENEMY_SEARCH roles=4 steps=",search_steps)
	# Tactical ranged enemy must sidestep to acquire a real firing lane, not gain an extra action.
	var tactics_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,9):tactics_fixture.cells[Vector2i(x,y)]=true
	var firing_origin:=Vector2i(2,3)
	var firing_tile:=Vector2i(2,4)
	tactics_fixture.player=Vector2i(5,4)
	tactics_fixture.stairs=Vector2i(8,7)
	tactics_fixture.relic=Vector2i(8,6)
	var ranged_actor:Dictionary={"uid":0,"pos":firing_origin,"hp":20,"kind":1,"species":"leafwisp","ecology_role":"scout","ecology_search_enabled":true}
	tactics_fixture.enemies.append(ranged_actor)
	tactics_fixture.enemies.append({"uid":1,"pos":Vector2i(3,3),"hp":20,"kind":0,"sleep_turns":99})
	if tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)!=firing_tile:failures.append("tactical firing lane")
	checks+=1
	tactics_fixture.traps[firing_tile]="spike"
	var trap_alternative:Vector2i=tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)
	if trap_alternative==firing_tile or (trap_alternative!=firing_origin and (not tactics_fixture.step_clear(firing_origin,trap_alternative-firing_origin) or not tactics_fixture.enemy_ambush_safe_tile(trap_alternative) or tactics_fixture.enemy_projected_attack_aim(ranged_actor,trap_alternative,tactics_fixture.player,"line",3)==Vector2i.ZERO)):failures.append("tactical trap avoidance")
	tactics_fixture.traps.clear()
	tactics_fixture.cells.erase(Vector2i(3,4))
	if tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)!=firing_origin:failures.append("tactical occlusion")
	tactics_fixture.cells[Vector2i(3,4)]=true
	checks+=2
	# A tactical sidestep must not enter a teammate's committed attack.
	var tactical_shooter:Dictionary={"uid":2,"pos":Vector2i(2,5),"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i.UP}
	tactics_fixture.enemies.append(tactical_shooter)
	var lane_alternative:Vector2i=tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)
	if not tactics_fixture.enemy_relief_blocks_lane(tactical_shooter,firing_tile,tactics_fixture.player) or (lane_alternative!=firing_origin and (tactics_fixture.enemy_relief_blocks_lane(tactical_shooter,lane_alternative,tactics_fixture.player) or not tactics_fixture.step_clear(firing_origin,lane_alternative-firing_origin) or not tactics_fixture.enemy_ambush_safe_tile(lane_alternative) or tactics_fixture.enemy_projected_attack_aim(ranged_actor,lane_alternative,tactics_fixture.player,"line",3)==Vector2i.ZERO)):failures.append("tactical respects committed friendly ray")
	checks+=1
	tactical_shooter["windup"]=false;tactical_shooter.erase("aim")
	if tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)!=firing_tile:failures.append("tactical uses released lane")
	checks+=1
	tactics_fixture.enemies.pop_back()
	for hidden_phase in ["underground","airborne","vanish"]:
		tactics_fixture.charge_phase=hidden_phase
		if tactics_fixture.enemy_tactical_step(ranged_actor,tactics_fixture.player,"line",3)!=firing_origin:failures.append("tactical rejects concealed player "+hidden_phase)
	tactics_fixture.charge_phase=""
	checks+=1
	if ranged_actor.pos!=firing_origin or not tactics_fixture.enemy_actions.is_empty():failures.append("tactical projected planning purity")
	checks+=1
	tactics_fixture.enemy_turn_actions()
	if ranged_actor.pos!=firing_tile:failures.append("tactical real turn movement")
	var tactical_moves:int=0
	var tactical_attacks:int=0
	for action in tactics_fixture.enemy_actions:
		if int(action.get("uid",-1))!=0:continue
		if action.get("phase","")=="move":tactical_moves+=1
		if action.get("phase","")=="attack":tactical_attacks+=1
	if tactical_moves!=1 or tactical_attacks!=0:failures.append("tactical one action")
	checks+=2
	tactics_fixture.enemy_turn_actions()
	var acquired_attack:bool=false
	for action in tactics_fixture.enemy_actions:
		if int(action.get("uid",-1))==0 and action.get("phase","")=="attack":acquired_attack=true
	if not acquired_attack:failures.append("tactical next turn attack")
	checks+=1
	print("KINDRIA_TACTICAL_AI lane=1 forbidden=2 turn_actions=3")
	# Elemental choice must use legal moves and never consume PP while evaluating.
	var choice_fixture=Rules.new()
	for y in range(1,7):
		for x in range(1,7):choice_fixture.cells[Vector2i(x,y)]=true
	choice_fixture.player=Vector2i(4,3)
	choice_fixture.trained_profile={"types":["ground"],"level":24,"nature":0,"ev":[0,0,0,0,0,0]}
	var choice_actor:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":30,"kind":1,"species":"jellymancer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":10}
	choice_fixture.enemies.append(choice_actor)
	var primary_skill:Array=choice_fixture.signature_skill(choice_actor)
	var secondary_skill:Array=[1,false,3,-1,"none",0,"alt_jellymancer"]
	var score_primary:float=choice_fixture.enemy_attack_score(choice_actor,primary_skill,false)
	var score_secondary:float=choice_fixture.enemy_attack_score(choice_actor,secondary_skill,true)
	if score_secondary<=score_primary+.25:failures.append("combat elemental ranking")
	if choice_actor.pp_primary!=12 or choice_actor.pp_secondary!=10:failures.append("combat scoring PP purity")
	checks+=2
	choice_fixture.enemy_turn_actions()
	if choice_actor.get("last_move_slot","")!="secondary" or choice_actor.pp_secondary!=9 or choice_actor.pp_primary!=12:failures.append("combat actual secondary choice")
	checks+=1
	choice_actor["alt_cooldown"]=0;choice_actor["pp_secondary"]=0
	choice_fixture.enemy_turn_actions()
	if choice_actor.get("last_move_slot","")!="primary" or choice_actor.pp_primary!=11 or choice_actor.pp_secondary!=0:failures.append("combat depleted PP fallback")
	checks+=1
	choice_fixture.trained_profile["types"]=["water"]
	if choice_fixture.enemy_attack_score(choice_actor,primary_skill,false)<=choice_fixture.enemy_attack_score(choice_actor,secondary_skill,true):failures.append("combat matchup reversal")
	checks+=1
	choice_actor["pp_secondary"]=10
	var abundant_score:float=choice_fixture.enemy_attack_score(choice_actor,secondary_skill,true)
	choice_actor["pp_secondary"]=1
	if choice_fixture.enemy_attack_score(choice_actor,secondary_skill,true)>=abundant_score:failures.append("combat scarce PP conservation")
	checks+=1
	print("KINDRIA_COMBAT_CHOICE elemental=2 pp=3 action=1")
	# A blocked melee creature must take a separate route, not stack behind its partner.
	var pack_fixture=Rules.new()
	pack_fixture.ai_legacy_cardinal_replay=true # Historical cardinal flank path.
	for y in range(1,8):
		for x in range(1,8):pack_fixture.cells[Vector2i(x,y)]=true
	pack_fixture.player=Vector2i(5,4)
	pack_fixture.stairs=Vector2i(7,7)
	pack_fixture.relic=Vector2i(7,6)
	var pack_origin:=Vector2i(3,4)
	var pack_actor:Dictionary={"uid":0,"pos":pack_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	var pack_partner:Dictionary={"uid":1,"pos":Vector2i(4,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true}
	pack_fixture.enemies.append(pack_actor);pack_fixture.enemies.append(pack_partner)
	# Compare bounded flanking against the original exhaustive planner in
	# both movement modes, across hazards and changing firing commitments.
	var coop_fast:Dictionary={"nodes":0}
	var coop_ref:Dictionary={"nodes":0}
	var coop_shooter:Dictionary={"uid":88,"pos":Vector2i(5,2),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	pack_fixture.enemies.append(coop_shooter)
	var coop_cases:int=0
	var coop_winners:int=0
	var coop_rng:int=pack_fixture.rng.state
	for coop_legacy in [true,false]:
		pack_fixture.ai_legacy_cardinal_replay=coop_legacy
		for coop_trap in [Vector2i.ZERO,Vector2i(3,3),Vector2i(3,5),Vector2i(4,3)]:
			if coop_trap!=Vector2i.ZERO:pack_fixture.traps[coop_trap]="snare"
			for coop_state in range(3):
				coop_shooter["windup"]=coop_state==0
				coop_shooter["aim"]=Vector2i.DOWN
				coop_shooter["cooldown"]=1 if coop_state==1 else 0
				coop_shooter["sleep_turns"]=2 if coop_state==2 else 0
				for coop_pattern in ["front","line","fan"]:
					var coop_reach:int=1 if coop_pattern=="front" else 2
					var coop_actual:Vector2i=pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,coop_pattern,coop_reach,true,coop_fast)
					var coop_expected:Vector2i=pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,coop_pattern,coop_reach,false,coop_ref)
					if coop_actual!=coop_expected:failures.append("cooperative score bound exact first step parity")
					if coop_actual!=pack_origin:coop_winners+=1
					coop_cases+=1;checks+=1
			pack_fixture.traps.erase(coop_trap)
	if int(coop_fast.nodes)>=int(coop_ref.nodes) or coop_winners<=0:failures.append("cooperative score bound work coverage")
	checks+=1
	if pack_fixture.rng.state!=coop_rng or pack_actor.pos!=pack_origin or pack_actor.pp_primary!=12 or not pack_fixture.enemy_actions.is_empty():failures.append("cooperative score bound purity")
	checks+=1
	pack_fixture.enemies.pop_back()
	pack_fixture.ai_legacy_cardinal_replay=true
	print("KINDRIA_COOPERATIVE_BOUND cases=%d winners=%d optimized=%d reference=%d"%[coop_cases,coop_winners,int(coop_fast.nodes),int(coop_ref.nodes)])
	var pack_step:Vector2i=pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)
	if pack_step not in [Vector2i(3,3),Vector2i(3,5)] or pack_actor.pos!=pack_origin or pack_actor.pp_primary!=12:failures.append("cooperative flank and purity")
	checks+=1
	pack_fixture.traps[pack_step]="spike"
	var safer_step:Vector2i=pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)
	if safer_step==pack_step or safer_step==pack_origin:failures.append("cooperative alternate safe flank")
	pack_fixture.traps.clear()
	checks+=1
	# A flanking route cannot obstruct a currently executable friendly ray.
	var pack_shooter:Dictionary={"uid":2,"pos":Vector2i(5,2),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	pack_fixture.enemies.append(pack_shooter)
	pack_fixture.traps[Vector2i(3,5)]="spike"
	var protected_flank:Vector2i=pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)
	if not pack_fixture.enemy_relief_blocks_lane(pack_shooter,Vector2i(5,3),pack_fixture.player) or (protected_flank!=pack_origin and (pack_fixture.enemy_relief_blocks_lane(pack_shooter,protected_flank,pack_fixture.player) or not pack_fixture.enemy_ambush_safe_tile(protected_flank))):failures.append("cooperative preserves friendly firing lane")
	checks+=1
	pack_shooter["cooldown"]=1
	if pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)!=Vector2i(3,3):failures.append("cooperative uses released friendly lane")
	checks+=1
	pack_fixture.traps.clear();pack_fixture.enemies.pop_back()
	for hidden_phase in ["underground","airborne","vanish"]:
		pack_fixture.charge_phase=hidden_phase
		if pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)!=pack_origin:failures.append("cooperative hidden target "+hidden_phase)
	pack_fixture.charge_phase=""
	checks+=1
	if pack_actor.pos!=pack_origin or pack_actor.pp_primary!=12 or not pack_fixture.enemy_actions.is_empty():failures.append("cooperative coordinated route purity")
	checks+=1
	pack_partner["sleep_turns"]=99
	if pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)!=pack_origin:failures.append("cooperative inactive partner")
	pack_partner.erase("sleep_turns")
	checks+=1
	pack_fixture.cells.erase(Vector2i(3,3));pack_fixture.cells.erase(Vector2i(3,5))
	if pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)!=pack_origin:failures.append("cooperative blocked corridor")
	pack_fixture.cells[Vector2i(3,3)]=true;pack_fixture.cells[Vector2i(3,5)]=true
	checks+=1
	pack_fixture.enemy_turn_actions()
	var pack_moves:int=0
	var pack_attacks:int=0
	for action in pack_fixture.enemy_actions:
		if int(action.get("uid",-1))!=0:continue
		if action.get("phase","")=="move":pack_moves+=1
		if action.get("phase","")=="attack":pack_attacks+=1
	if pack_moves!=1 or pack_attacks!=0 or pack_actor.pos not in [Vector2i(3,3),Vector2i(3,5)] or pack_actor.pp_primary!=12:failures.append("cooperative actual one turn")
	checks+=1
	# Already valid attack lanes must never be abandoned just for formation spacing.
	pack_actor.pos=Vector2i(5,3)
	if pack_fixture.enemy_cooperative_step(pack_actor,pack_fixture.player,"front",1)!=pack_actor.pos:failures.append("cooperative preserve valid attack")
	checks+=1
	print("KINDRIA_COOPERATIVE_AI flank=2 gates=2 turn=1 preserve=1")
	# Injured cautious species retreat briefly; aggressive and boss species stand their ground.
	var survival_fixture=Rules.new()
	survival_fixture.ai_legacy_cardinal_replay=true # Historical cardinal retreat scoring.
	for y in range(1,8):
		for x in range(1,8):survival_fixture.cells[Vector2i(x,y)]=true
	survival_fixture.player=Vector2i(4,4)
	survival_fixture.stairs=Vector2i(7,7)
	survival_fixture.relic=Vector2i(7,6)
	var survival_origin:=Vector2i(3,4)
	var survivor:Dictionary={"uid":0,"pos":survival_origin,"hp":6,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"scout","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":10,"cooldown":2}
	survival_fixture.enemies.append(survivor)
	# Compare retreat geometry and fresh occupancy with the uncached path.
	var rt52_fast:Dictionary={"checks":0,"hits":0,"occupancy_scans":0}
	var rt52_ref:Dictionary={"checks":0,"hits":0,"occupancy_scans":0}
	var rt52_peer:Dictionary={"uid":952,"pos":Vector2i(2,3),"hp":20}
	var rt52_ally:Dictionary={"uid":1952,"pos":Vector2i(2,5),"hp":20}
	survival_fixture.enemies.append(rt52_peer);survival_fixture.allies.append(rt52_ally)
	var rt52_rng:int=survival_fixture.rng.state
	var rt52_cases:int=0
	var rt52_winners:int=0
	for rt52_mode in [true,false]:
		survival_fixture.ai_legacy_cardinal_replay=rt52_mode
		for rt52_pos in [Vector2i(2,3),Vector2i(3,3),Vector2i(2,4)]:
			rt52_peer.pos=rt52_pos
			for rt52_state in range(4):
				rt52_peer.hp=0 if rt52_state>=2 else 20
				rt52_ally.hp=0 if rt52_state%2==1 else 20
				for rt52_trap in [Vector2i.ZERO,Vector2i(2,4),Vector2i(3,5)]:
					if rt52_trap!=Vector2i.ZERO:survival_fixture.player_traps[rt52_trap]="snare"
					var rt52_actual:Vector2i=survival_fixture.enemy_retreat_step(survivor,survival_fixture.player,true,rt52_fast)
					var rt52_expected:Vector2i=survival_fixture.enemy_retreat_step(survivor,survival_fixture.player,false,rt52_ref)
					if rt52_actual!=rt52_expected:failures.append("retreat local safety exact step parity")
					if rt52_actual!=survival_origin:rt52_winners+=1
					survival_fixture.player_traps.erase(rt52_trap)
					rt52_cases+=1;checks+=1
	if int(rt52_fast.checks)>=int(rt52_ref.checks) or int(rt52_fast.hits)<=0 or int(rt52_fast.occupancy_scans)!=0 or rt52_winners<=0:failures.append("retreat local safety work coverage")
	checks+=1
	if survival_fixture.rng.state!=rt52_rng or survivor.pos!=survival_origin or survivor.hp!=6 or not survival_fixture.enemy_actions.is_empty():failures.append("retreat local safety purity")
	checks+=1
	survival_fixture.enemies.pop_back();survival_fixture.allies.pop_back();survival_fixture.ai_legacy_cardinal_replay=true
	print("KINDRIA_RETREAT_SAFETY cases=%d winners=%d checks_fast=%d checks_ref=%d hits=%d scans_ref=%d"%[rt52_cases,rt52_winners,int(rt52_fast.checks),int(rt52_ref.checks),int(rt52_fast.hits),int(rt52_ref.occupancy_scans)])
	var retreat_step:Vector2i=survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)
	if survival_fixture.distance(retreat_step,survival_fixture.player)!=2 or survivor.pos!=survival_origin or survivor.hp!=6 or survivor.pp_primary!=12:failures.append("survival cautious retreat purity")
	checks+=1
	survivor["species"]="bramble_pup"
	if survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)!=survival_origin:failures.append("survival aggressive courage")
	survivor["species"]="shellguard"
	if survival_fixture.enemy_survival_profile(survivor)!="defensive" or survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)!=survival_origin:failures.append("survival defensive hold")
	survivor["species"]="leafwisp"
	checks+=2
	for gate in ["windup","monster_house","stuck_turns","retreat_steps"]:
		survivor[gate]=2 if gate=="retreat_steps" else 1 if gate=="stuck_turns" else true
		if survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)!=survival_origin:failures.append("survival gate "+gate)
		survivor.erase(gate)
		checks+=1
	survivor["hp"]=15
	if survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)!=survival_origin:failures.append("survival healthy hold")
	survivor["hp"]=6
	checks+=1
	survival_fixture.traps[retreat_step]="spike"
	var alternative_retreat:Vector2i=survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)
	if alternative_retreat==retreat_step or alternative_retreat==survival_origin:failures.append("survival trap avoidance")
	survival_fixture.traps.clear()
	checks+=1
	survival_fixture.enemy_turn_actions()
	var survival_moves:int=0
	var survival_attacks:int=0
	for action in survival_fixture.enemy_actions:
		if int(action.get("uid",-1))!=0:continue
		if action.get("phase","")=="move":survival_moves+=1
		if action.get("phase","")=="attack":survival_attacks+=1
	if survival_moves!=1 or survival_attacks!=0 or survivor.get("retreat_steps",0)!=1 or survivor.pp_primary!=12 or survivor.cooldown!=1:failures.append("survival actual retreat turn")
	checks+=1
	survival_fixture.enemy_turn_actions()
	if survivor.get("retreat_steps",0)!=2 or survival_fixture.enemy_retreat_step(survivor,survival_fixture.player)!=survivor.pos:failures.append("survival bounded retreat")
	checks+=1
	survivor["hp"]=20
	survival_fixture.enemy_turn_actions()
	if survivor.has("retreat_steps"):failures.append("survival rearm after recovery")
	checks+=1
	print("KINDRIA_SURVIVAL_AI profiles=3 gates=5 turn=1 budget=2 safety=1")
	# A defensive creature physically occupies the attack lane of an injured partner.
	var protector_fixture=Rules.new()
	protector_fixture.ai_legacy_cardinal_replay=true # Archived cardinal positioning.
	for y in range(1,8):
		for x in range(1,8):protector_fixture.cells[Vector2i(x,y)]=true
	protector_fixture.player=Vector2i(5,4)
	protector_fixture.stairs=Vector2i(7,7)
	protector_fixture.relic=Vector2i(7,6)
	var protector_origin:=Vector2i(3,3)
	var screen_tile:=Vector2i(3,4)
	var defender:Dictionary={"uid":0,"pos":protector_origin,"hp":30,"max_hp":30,"kind":2,"species":"shellguard","ecology_role":"sentry","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":10}
	var wounded_friend:Dictionary={"uid":1,"pos":Vector2i(2,4),"hp":5,"max_hp":30,"kind":1,"species":"leafwisp","major_status":"freeze"}
	protector_fixture.enemies.append(defender);protector_fixture.enemies.append(wounded_friend)
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=screen_tile or defender.pos!=protector_origin or defender.pp_primary!=12:failures.append("protector screen selection purity")
	checks+=1
	wounded_friend["hp"]=20
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=protector_origin:failures.append("protector healthy partner")
	wounded_friend["hp"]=5
	checks+=1
	defender["species"]="bramble_pup"
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=protector_origin:failures.append("protector personality")
	defender["species"]="shellguard"
	checks+=1
	protector_fixture.traps[screen_tile]="spike"
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=protector_origin:failures.append("protector hazard")
	protector_fixture.traps.clear()
	checks+=1
	protector_fixture.cells.erase(Vector2i(4,4))
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=protector_origin:failures.append("protector occlusion")
	protector_fixture.cells[Vector2i(4,4)]=true
	checks+=1
	protector_fixture.enemies.append({"uid":2,"pos":Vector2i(4,4),"hp":20,"kind":0})
	if protector_fixture.enemy_protector_step(defender,protector_fixture.player)!=protector_origin:failures.append("protector existing screen")
	protector_fixture.enemies.pop_back()
	checks+=1
	var before_screen:Dictionary=protector_fixture.attack_footprint(protector_fixture.player,Vector2i.LEFT,"line",4,true)
	if not before_screen.has(wounded_friend.pos):failures.append("protector initial open attack lane")
	checks+=1
	protector_fixture.enemy_turn_actions()
	var screen_moves:int=0
	var screen_attacks:int=0
	for action in protector_fixture.enemy_actions:
		if int(action.get("uid",-1))!=0:continue
		if action.get("phase","")=="move":screen_moves+=1
		if action.get("phase","")=="attack":screen_attacks+=1
	if defender.pos!=screen_tile or screen_moves!=1 or screen_attacks!=0 or defender.pp_primary!=12 or defender.pp_secondary!=10:failures.append("protector actual movement turn")
	checks+=1
	var after_screen:Dictionary=protector_fixture.attack_footprint(protector_fixture.player,Vector2i.LEFT,"line",4,true)
	if not after_screen.has(screen_tile) or after_screen.has(wounded_friend.pos):failures.append("protector physical attack interception")
	checks+=1
	print("KINDRIA_PROTECTOR_AI selection=1 gates=5 lane=2 action=1")
	# Terrain control is a learned, PP-limited move, not a universal enemy power.
	var control_fixture=Rules.new()
	for y in range(1,6):
		for x in range(1,9):control_fixture.cells[Vector2i(x,y)]=true
	control_fixture.player=Vector2i(3,3)
	control_fixture.stairs=Vector2i(8,5)
	control_fixture.relic=Vector2i(8,4)
	var controller:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":1,"species":"sylphowl","ecology_role":"scout","ecology_search_enabled":true,"control_move":"eos_268","pp_control":5}
	control_fixture.enemies.append(controller)
	control_fixture.traps[Vector2i(5,3)]="snare"
	var push_plan:Dictionary=control_fixture.enemy_push_plan(controller,control_fixture.player)
	if push_plan.get("kind","")!="trap" or push_plan.get("destination")!=Vector2i(5,3) or controller.pp_control!=5 or control_fixture.player!=Vector2i(3,3):failures.append("control prediction and purity")
	checks+=1
	controller.erase("control_move")
	if control_fixture.enemy_execute_control(0):failures.append("control unlearned move")
	controller["control_move"]="eos_268"
	checks+=1
	controller["pp_control"]=0
	if control_fixture.enemy_execute_control(0):failures.append("control no PP")
	controller["pp_control"]=5
	checks+=1
	controller["sealed_moves"]=["control"]
	if control_fixture.enemy_execute_control(0):failures.append("control sealed move")
	controller.erase("sealed_moves")
	checks+=1
	control_fixture.shield_kind="protect";control_fixture.shield_turns=2
	if control_fixture.enemy_execute_control(0):failures.append("control protected player")
	control_fixture.shield_kind="";control_fixture.shield_turns=0
	checks+=1
	# Guaranteed misses and credible direct finishes must not spend control PP.
	controller["stages"]={"accuracy":10}
	var control_rng:int=control_fixture.rng.state
	controller["whiffer_turns"]=2
	if control_fixture.enemy_execute_control(0) or controller.pp_control!=5 or control_fixture.rng.state!=control_rng or not control_fixture.enemy_actions.is_empty():failures.append("control guaranteed whiff preserves resources")
	controller.erase("whiffer_turns")
	checks+=1
	var saved_control_hp:int=control_fixture.hp
	controller["personality_enabled"]=true
	control_fixture.hp=1
	if not control_fixture.enemy_risk_has_finisher(controller) or control_fixture.enemy_execute_control(0) or controller.pp_control!=5 or control_fixture.hp!=1:failures.append("control prefers credible direct finish")
	control_fixture.hp=saved_control_hp
	controller.erase("personality_enabled")
	checks+=1
	# Nonlethal attack vs control uses a shared tactical score and respects PP.
	var choice_push=Rules.new()
	for y in range(1,7):
		for x in range(1,8):choice_push.cells[Vector2i(x,y)]=true
	choice_push.player=Vector2i(3,3);choice_push.hp=100;choice_push.max_hp=100
	choice_push.tier=5;choice_push.traps[Vector2i(5,3)]="snare"
	var choice_controller:Dictionary={"uid":51,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":1,"species":"sylphowl","ecology_search_enabled":true,"personality_enabled":true,"control_move":"eos_268","pp_control":5,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10,"sp_attack":10}}
	choice_push.enemies.append(choice_controller)
	var choice_plan:Dictionary=choice_push.enemy_push_plan(choice_controller,choice_push.player)
	if int(choice_plan.get("score",0))!=8 or choice_push.enemy_decision_attack_value(choice_controller,choice_controller.pos,choice_push.player)<=8.0 or choice_push.enemy_push_preferred(choice_controller,choice_plan):failures.append("control stronger nonlethal attack preferred")
	checks+=1
	var choice_rng:int=choice_push.rng.state
	if choice_push.enemy_execute_control(0) or choice_controller.pp_control!=5 or choice_push.rng.state!=choice_rng or not choice_push.enemy_actions.is_empty():failures.append("control rejected choice preserves action and PP")
	checks+=1
	choice_controller.pp_primary=0
	if not choice_push.enemy_push_preferred(choice_controller,choice_plan):failures.append("control strong hazard when learned attack exhausted")
	checks+=1
	choice_controller.pp_control=1
	var borderline:Dictionary={"score":choice_push.enemy_decision_attack_value(choice_controller,choice_controller.pos,choice_push.player)+.5}
	if choice_push.enemy_push_preferred(choice_controller,borderline):failures.append("control scarce PP near tie")
	checks+=1
	# The preparation decision must agree with the projected execution value.
	choice_controller.pp_control=5;choice_controller.pp_primary=12
	choice_controller.pos=Vector2i(2,2)
	if choice_push.enemy_control_setup_step(choice_controller,choice_push.player)!=choice_controller.pos:failures.append("control preparation avoids inferior future knockback")
	checks+=1
	choice_controller.pp_primary=0
	if choice_push.enemy_control_setup_step(choice_controller,choice_push.player)!=Vector2i(2,3):failures.append("control preparation preserves useful hazard angle")
	checks+=1
	if choice_controller.pos!=Vector2i(2,2) or choice_controller.pp_control!=5 or choice_push.rng.state!=choice_rng or not choice_push.enemy_actions.is_empty():failures.append("control preparation comparison purity")
	checks+=1
	choice_controller.pos=Vector2i(2,3)
	choice_controller.pp_control=5
	if not choice_push.enemy_execute_control(0) or choice_controller.pp_control!=4 or choice_push.player!=Vector2i(5,3) or choice_push.enemy_actions.size()!=1:failures.append("control actual favorable hazard choice")
	checks+=1
	# Setup is also unnecessary when its learned control move cannot connect.
	controller.pos=Vector2i(2,2);controller["whiffer_turns"]=2
	if control_fixture.enemy_control_setup_step(controller,control_fixture.player)!=controller.pos or controller.pp_control!=5:failures.append("control setup rejects guaranteed whiff")
	controller.pos=Vector2i(2,3);controller.erase("whiffer_turns")
	checks+=1
	control_fixture.enemy_turn_actions()
	var control_actions:int=0
	for action in control_fixture.enemy_actions:
		if int(action.get("uid",-1))==0:control_actions+=1
	if control_actions!=1 or controller.pp_control!=4 or controller.get("control_cooldown",0)!=3 or control_fixture.player!=Vector2i(5,3) or control_fixture.traps.has(Vector2i(5,3)) or control_fixture.player_slow_turns<=0:failures.append("control actual trap push")
	checks+=1
	control_fixture.player=Vector2i(3,3)
	controller["control_cooldown"]=0
	control_fixture.allies.append({"pos":Vector2i(5,3),"hp":20,"max_hp":20})
	var party_plan:Dictionary=control_fixture.enemy_push_plan(controller,control_fixture.player)
	if party_plan.get("kind","")!="party" or party_plan.get("destination")!=Vector2i(4,3):failures.append("control party collision prediction")
	checks+=1
	if not control_fixture.enemy_execute_control(0) or control_fixture.player!=Vector2i(4,3) or int(control_fixture.allies[0].hp)!=15 or controller.pp_control!=3:failures.append("control party collision execution")
	checks+=1
	control_fixture.allies.clear()
	control_fixture.player=Vector2i(3,3)
	control_fixture.enemies.append({"uid":1,"pos":Vector2i(5,3),"hp":20,"kind":0})
	if int(control_fixture.enemy_push_plan(controller,control_fixture.player).get("score",0))>=5:failures.append("control avoid friendly collision")
	checks+=1
	# A learned push may be prepared and executed on all four diagonals.
	# Validate the same path against real trap and opposing-ally collisions.
	var ce76_cases:int=0
	for ce76_dir in [Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ce76=Rules.new()
		for ce76_y in range(1,14):
			for ce76_x in range(1,14):ce76.cells[Vector2i(ce76_x,ce76_y)]=true
		var ce76_target:=Vector2i(7,7)
		var ce76_origin:Vector2i=ce76_target-ce76_dir*2
		var ce76_post:Vector2i=ce76_target-ce76_dir
		var ce76_landing:Vector2i=ce76_target+ce76_dir*2
		ce76.player=ce76_target;ce76.stairs=Vector2i(13,13);ce76.relic=Vector2i(13,12);ce76.hp=100;ce76.max_hp=100
		var ce76_actor:Dictionary={"uid":761,"pos":ce76_origin,"hp":30,"max_hp":30,"kind":1,"species":"sylphowl","ecology_role":"scout","ecology_search_enabled":true,"personality_enabled":true,"control_move":"eos_268","pp_control":5,"pp_primary":0,"pp_secondary":0,"stages":{"accuracy":10}}
		ce76.enemies.append(ce76_actor)
		ce76.traps[ce76_landing]="snare"
		var ce76_rng:int=ce76.rng.state
		if ce76.enemy_control_setup_step(ce76_actor,ce76.player)!=ce76_post:failures.append("diagonal control chooses useful setup")
		checks+=1
		if ce76_actor.pos!=ce76_origin or ce76_actor.pp_control!=5 or ce76.rng.state!=ce76_rng or not ce76.enemy_actions.is_empty():failures.append("diagonal control setup purity")
		checks+=1
		ce76_actor.pos=ce76_post
		var ce76_plan:Dictionary=ce76.enemy_push_plan(ce76_actor,ce76.player)
		if ce76_plan.get("kind")!="trap" or ce76_plan.get("destination")!=ce76_landing or ce76_plan.get("path",[]).size()!=2:failures.append("diagonal control exact trap path")
		checks+=1
		ce76.ai_legacy_cardinal_replay=true
		if not ce76.enemy_push_plan(ce76_actor,ce76.player).is_empty():failures.append("diagonal control legacy replay")
		checks+=1
		ce76.ai_legacy_cardinal_replay=false
		var ce76_corner:Vector2i=ce76_target+Vector2i(ce76_dir.x,0)
		ce76.cells.erase(ce76_corner)
		var ce76_wall:Dictionary=ce76.enemy_push_plan(ce76_actor,ce76.player)
		if ce76_wall.get("kind")!="wall" or ce76_wall.get("destination")!=ce76_target or not ce76_wall.get("path",[]).is_empty():failures.append("diagonal control cannot push through corner")
		checks+=1
		ce76.cells[ce76_corner]=true
		ce76_actor.pp_control=0
		if ce76.enemy_execute_control(0) or ce76.player!=ce76_target or ce76.rng.state!=ce76_rng:failures.append("diagonal control depleted PP")
		checks+=1
		ce76_actor.pp_control=5
		if not ce76.enemy_execute_control(0) or ce76.player!=ce76_landing or ce76.traps.has(ce76_landing) or ce76_actor.pp_control!=4 or ce76.enemy_actions.size()!=1:failures.append("diagonal control actual trap execution")
		checks+=1
		ce76.player=ce76_target;ce76_actor["control_cooldown"]=0
		var ce76_ally:Dictionary={"uid":762,"pos":ce76_landing,"hp":20,"max_hp":20}
		ce76.allies.append(ce76_ally)
		var ce76_party:Dictionary=ce76.enemy_push_plan(ce76_actor,ce76.player)
		if ce76_party.get("kind")!="party" or ce76_party.get("collision")!=ce76_landing or ce76_party.get("destination")!=ce76_target+ce76_dir:failures.append("diagonal control party collision geometry")
		checks+=1
		if not ce76.enemy_execute_control(0) or ce76.player!=ce76_target+ce76_dir or ce76_ally.hp!=15 or ce76_actor.pp_control!=3 or ce76.enemy_actions.size()!=2:failures.append("diagonal control actual opposing collision")
		checks+=1
		ce76_cases+=9
	print("KINDRIA_DIAGONAL_CONTROL checks=%d"%ce76_cases)
	var exit_fixture=Rules.new()
	exit_fixture.ai_legacy_cardinal_replay=true # Archived cardinal interception cases.
	for x in range(1,7):exit_fixture.cells[Vector2i(x,3)]=true
	exit_fixture.player=Vector2i(3,3)
	var exit_actor:Dictionary={"uid":0,"pos":Vector2i(5,3),"hp":20,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	exit_fixture.enemies.append(exit_actor)
	if exit_fixture.enemy_exit_block_step(exit_actor,exit_fixture.player)!=Vector2i(4,3):failures.append("control exit interception")
	checks+=1
	exit_fixture.traps[Vector2i(4,3)]="snare"
	if exit_fixture.enemy_exit_block_step(exit_actor,exit_fixture.player)!=exit_actor.pos:failures.append("control exit hazard")
	exit_fixture.traps.clear()
	checks+=1
	exit_fixture.enemy_turn_actions()
	if exit_actor.pos!=Vector2i(4,3) or exit_fixture.enemy_actions.size()!=1 or exit_fixture.enemy_actions[0].get("phase","")!="move":failures.append("control actual exit block")
	checks+=1
	# Prepare a knockback angle without executing the move in the same turn.
	control_fixture.enemies.pop_back()
	control_fixture.player=Vector2i(3,3)
	controller.pos=Vector2i(2,2);controller["control_cooldown"]=0
	control_fixture.player_slow_turns=0
	control_fixture.traps[Vector2i(5,3)]="snare"
	var setup_tile:Vector2i=control_fixture.enemy_control_setup_step(controller,control_fixture.player)
	if setup_tile!=Vector2i(2,3) or controller.pos!=Vector2i(2,2) or controller.pp_control!=3:failures.append("control setup angle and purity")
	checks+=1
	controller["control_cooldown"]=1
	if control_fixture.enemy_control_setup_step(controller,control_fixture.player)!=controller.pos:failures.append("control setup cooldown")
	controller["control_cooldown"]=0
	checks+=1
	exit_fixture.rooms.append(Rect2i(1,2,3,3))
	exit_fixture.cells[Vector2i(4,2)]=true
	exit_fixture.cells[Vector2i(3,2)]=true
	exit_actor.pos=Vector2i(4,2)
	if exit_fixture.enemy_exit_block_step(exit_actor,exit_fixture.player)!=Vector2i(4,3):failures.append("control side doorway intercept")
	checks+=1
	# Two genuine exit gates are reachable from the same tile. A visible
	# frontline actor should bias the guard toward complementary coverage.
	var ce82_cases:int=0
	for ce82_axis in Rules.DIR:
		var ce82=Rules.new()
		var ce82_side:=Vector2i(-ce82_axis.y,ce82_axis.x)
		var ce82_target:=Vector2i(7,7)
		var ce82_gate_a:Vector2i=ce82_target-ce82_axis
		var ce82_gate_b:Vector2i=ce82_target-ce82_side
		var ce82_origin:Vector2i=ce82_target-ce82_axis-ce82_side
		var ce82_min:=Vector2i(99,99)
		var ce82_max:=Vector2i(-99,-99)
		for ce82_x in range(2):
			for ce82_y in range(2):
				var ce82_tile:Vector2i=ce82_target+ce82_axis*ce82_x+ce82_side*ce82_y
				ce82.cells[ce82_tile]=true
				ce82_min=Vector2i(mini(ce82_min.x,ce82_tile.x),mini(ce82_min.y,ce82_tile.y))
				ce82_max=Vector2i(maxi(ce82_max.x,ce82_tile.x),maxi(ce82_max.y,ce82_tile.y))
		ce82.rooms.append(Rect2i(ce82_min,ce82_max-ce82_min+Vector2i.ONE))
		for ce82_tile in [ce82_gate_a,ce82_gate_b,ce82_origin,ce82_gate_a-ce82_axis,ce82_gate_b-ce82_side]:ce82.cells[ce82_tile]=true
		ce82.player=ce82_target;ce82.stairs=Vector2i(13,13);ce82.relic=Vector2i(13,12);ce82.turns=20;ce82.hp=100;ce82.max_hp=100
		var ce82_actor:Dictionary={"uid":821,"pos":ce82_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		var ce82_peer:Dictionary={"uid":822,"pos":ce82_target+ce82_axis,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		ce82.enemies.append(ce82_actor);ce82.enemies.append(ce82_peer)
		var ce82_rng:int=ce82.rng.state
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("exit coordination opposite first gate")
		checks+=1
		ce82_peer.pos=ce82_target+ce82_side
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_b:failures.append("exit coordination opposite second gate")
		checks+=1
		ce82.traps[ce82_gate_b]="snare"
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("exit coordination prefers safe alternative")
		checks+=1
		ce82.traps.clear()
		ce82_actor.personality_enabled=false
		var ce82_first:Vector2i=ce82.enemy_exit_block_step(ce82_actor,ce82_target)
		ce82_actor.personality_enabled=true;ce82_peer["sleep_turns"]=2
		if ce82_first not in [ce82_gate_a,ce82_gate_b] or ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_first:failures.append("exit coordination ignores sleeping peer")
		checks+=1
		ce82_peer.erase("sleep_turns");ce82_peer.hp=0
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_first:failures.append("exit coordination ignores defeated peer")
		checks+=1
		ce82_peer.hp=30
		ce82.traps[ce82_gate_a]="snare";ce82.traps[ce82_gate_b]="snare"
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_origin:failures.append("exit coordination rejects all hazardous gates")
		checks+=1
		ce82.traps.clear()
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_b or ce82_actor.pos!=ce82_origin or ce82_actor.pp_primary!=0 or ce82.rng.state!=ce82_rng or not ce82.enemy_actions.is_empty():failures.append("exit coordination fresh geometry and purity")
		checks+=1
		ce82_cases+=7
		# The opposite gate's continuation is unsafe, so the real exit wins.
		var ce83_end:Vector2i=ce82_gate_b-ce82_side
		ce82.traps[ce83_end]="snare"
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("exit coverage rejects trapped continuation")
		checks+=1
		ce82.traps.clear()
		ce82.player_traps[ce83_end]="snare"
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("exit coverage rejects player trap continuation")
		checks+=1
		ce82.player_traps.clear()
		ce82.allies.append({"uid":823,"pos":ce83_end,"hp":20})
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("exit coverage rejects occupied continuation")
		checks+=1
		ce82.allies.clear()
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_b or ce82.rng.state!=ce82_rng:failures.append("exit coverage fresh continuation")
		checks+=1
		# A peer at the opposite diagonal has symmetric separation from
		# both gates; its current flank claim resolves that tie.
		ce82_peer.pos=ce82_target+ce82_axis+ce82_side
		ce82_peer["pack_target"]=ce82_target;ce82_peer["pack_turn"]=ce82.turns
		ce82_peer["pack_post"]=ce82_target+ce82_axis
		if not ce82.enemy_pack_reserved_posts(ce82_actor,ce82_target).has(ce82_peer.pack_post) or ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a:failures.append("surround current first flank claim")
		checks+=1
		ce82_peer["pack_post"]=ce82_target+ce82_side
		if not ce82.enemy_pack_reserved_posts(ce82_actor,ce82_target).has(ce82_peer.pack_post) or ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_b:failures.append("surround changed flank claim")
		checks+=1
		ce82_peer["pack_turn"]=ce82.turns-2
		var ce86_baseline:Vector2i=ce82.enemy_exit_block_step(ce82_actor,ce82_target)
		if ce86_baseline not in [ce82_gate_a,ce82_gate_b] or not ce82.enemy_pack_reserved_posts(ce82_actor,ce82_target).is_empty():failures.append("surround expired flank claim")
		checks+=1
		ce82_peer["pack_turn"]=ce82.turns;ce82_peer["pack_target"]=ce82_target+ce82_axis
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce86_baseline:failures.append("surround obsolete target claim")
		checks+=1
		ce82_peer["pack_target"]=ce82_target;ce82_peer["slow_turns"]=2
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce86_baseline:failures.append("surround skipped peer claim")
		checks+=1
		ce82_peer.erase("slow_turns")
		ce82_peer["pack_post"]=ce82_target+ce82_axis
		var ce86_occupied:Dictionary=ce82.navigation_occupancy(false)
		var ce86_routes:Dictionary=ce82.enemy_exit_route_index(ce82_target,ce82_origin,ce86_occupied)
		if ce86_occupied.has(ce82_peer.pack_post) or ce86_routes.routes.is_empty() or ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce82_gate_a or ce82_actor.pos!=ce82_origin or ce82.rng.state!=ce82_rng or not ce82.enemy_actions.is_empty():failures.append("surround advisory reservation and purity")
		checks+=1
		# The two gates have symmetric geometry after releasing the flank
		# claim. Only a fresh personal retreat forecast breaks that tie.
		ce82_peer.erase("pack_post");ce82_peer.erase("pack_target");ce82_peer.erase("pack_turn")
		var ce87_baseline:Vector2i=ce82.enemy_exit_block_step(ce82_actor,ce82_target)
		var ce87_other:Vector2i=ce82_gate_b if ce87_baseline==ce82_gate_a else ce82_gate_a
		ce82_actor["adaptive_seen"]=ce82_target;ce82_actor["adaptive_seen_turn"]=ce82.turns
		ce82_actor["adaptive_heading"]=ce87_other-ce82_target;ce82_actor["adaptive_streak"]=2
		if ce82.enemy_retreat_prediction(ce82_actor,ce82_target)!=ce87_other or ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_other:failures.append("formation redistribution follows personal forecast")
		checks+=1
		ce82_actor["adaptive_streak"]=1
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_baseline:failures.append("formation redistribution insufficient evidence")
		checks+=1
		ce82_actor["adaptive_streak"]=2;ce82_actor["adaptive_seen_turn"]=ce82.turns-1
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_baseline:failures.append("formation redistribution stale evidence")
		checks+=1
		ce82_actor["adaptive_seen_turn"]=ce82.turns;ce82_actor["prediction_retry"]=ce82.turns+2
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_baseline:failures.append("formation redistribution prediction cooldown")
		checks+=1
		ce82_actor.erase("prediction_retry")
		ce82.traps[ce87_other]="snare"
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_baseline:failures.append("formation redistribution hazard overrides forecast")
		checks+=1
		ce82.traps.clear()
		ce82_actor["adaptive_heading"]=ce87_baseline-ce82_target
		if ce82.enemy_exit_block_step(ce82_actor,ce82_target)!=ce87_baseline or ce82_actor.pos!=ce82_origin or ce82.rng.state!=ce82_rng or not ce82.enemy_actions.is_empty() or ce82_actor.has("prediction_turn"):failures.append("formation redistribution reversed forecast and purity")
		checks+=1
	print("KINDRIA_PREDICTIVE_FORMATION checks=24")
	# The forecast is redundant only while a visible, capable squadmate
	# actually covers it. Occupied positions alone do not imply attack coverage.
	var ce88_cases:int=0
	for ce88_axis in Rules.DIR:
		var ce88=Rules.new()
		var ce88_target:=Vector2i(7,7)
		var ce88_side:=Vector2i(-ce88_axis.y,ce88_axis.x)
		var ce88_future:Vector2i=ce88_target+ce88_axis
		var ce88_origin:Vector2i=ce88_target-ce88_axis
		for ce88_x in range(-3,4):
			for ce88_y in range(-3,4):ce88.cells[ce88_target+Vector2i(ce88_x,ce88_y)]=true
		ce88.player=ce88_target;ce88.hp=100;ce88.max_hp=100;ce88.turns=20;ce88.stairs=Vector2i(13,13);ce88.relic=Vector2i(13,12)
		var ce88_actor:Dictionary={"uid":881,"pos":ce88_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"adaptive_seen":ce88_target,"adaptive_seen_turn":20,"adaptive_heading":ce88_axis,"adaptive_streak":2}
		var ce88_peer:Dictionary={"uid":882,"pos":ce88_future+ce88_side,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		ce88.enemies.append(ce88_actor);ce88.enemies.append(ce88_peer)
		var ce88_peers:Array[Dictionary]=[ce88_peer]
		var ce88_rng:int=ce88.rng.state
		if ce88.enemy_retreat_prediction(ce88_actor,ce88_target)!=ce88_future or ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_target:failures.append("predictive coverage ready teammate suppresses redundancy")
		checks+=1
		ce88_peer["sleep_turns"]=2
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_future:failures.append("predictive coverage sleeping teammate")
		checks+=1
		ce88_peer.erase("sleep_turns");ce88_peer["slow_turns"]=2
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_future:failures.append("predictive coverage skipped teammate")
		checks+=1
		ce88_peer.erase("slow_turns");ce88.enemy_phase_spent[882]=true
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_future:failures.append("predictive coverage spent teammate")
		checks+=1
		ce88.enemy_phase_spent.clear();ce88_peer["whiffer_turns"]=2
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_future:failures.append("predictive coverage impaired teammate")
		checks+=1
		ce88_peer.erase("whiffer_turns");ce88_peer.pos=ce88_future+ce88_side*2
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_future:failures.append("predictive coverage out of attack range")
		checks+=1
		ce88_peer.pos=ce88_future+ce88_side
		ce88_actor["adaptive_seen_turn"]=ce88.turns-1
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_target:failures.append("predictive coverage stale personal evidence")
		checks+=1
		ce88_actor["adaptive_seen_turn"]=ce88.turns
		if ce88.enemy_exit_uncovered_forecast(ce88_actor,ce88_target,ce88_peers)!=ce88_target or ce88_actor.pos!=ce88_origin or ce88_actor.pp_primary!=0 or ce88.rng.state!=ce88_rng or not ce88.enemy_actions.is_empty():failures.append("predictive coverage fresh pure decision")
		checks+=1
		ce88_cases+=8
		# The early movement branch must defer rather than duplicate a
		# ready teammate's pressure; legacy callers retain their policy.
		ce88_actor.pos=ce88_target-ce88_side
		var ce89_origin:Vector2i=ce88_actor.pos
		if ce88.enemy_adaptive_intercept_step(ce88_actor,ce88_target)!=ce88_future or ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce89_origin:failures.append("role allocation defers covered direct intercept")
		checks+=1
		ce88_peer["sleep_turns"]=2
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("role allocation restores uncovered intercept")
		checks+=1
		ce88_peer.erase("sleep_turns");ce88.enemy_phase_spent[882]=true
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("role allocation ignores spent coverage")
		checks+=1
		ce88.enemy_phase_spent.clear()
		ce88_actor.personality_enabled=false
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("role allocation personality compatibility")
		checks+=1
		ce88_actor.personality_enabled=true;ce88.traps[ce88_future]="snare"
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce89_origin:failures.append("role allocation hazard safety")
		checks+=1
		ce88.traps.clear()
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce89_origin or ce88_actor.pos!=ce89_origin or ce88_actor.pp_primary!=0 or ce88.rng.state!=ce88_rng or not ce88.enemy_actions.is_empty() or ce88_actor.has("prediction_turn"):failures.append("role allocation fresh pure decision")
		checks+=1
		# A valid flank claim is independent of immediate attack coverage.
		ce88_peer.pos=ce88_future+ce88_side*2
		ce88_peer["pack_post"]=ce88_future;ce88_peer["pack_target"]=ce88_target;ce88_peer["pack_turn"]=ce88.turns
		if not ce88.enemy_pack_reserved_posts(ce88_actor,ce88_target).has(ce88_future) or ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce89_origin:failures.append("tactical commander respects flank claim")
		checks+=1
		ce88_peer["pack_turn"]=ce88.turns-2
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("tactical commander releases expired claim")
		checks+=1
		ce88_peer["pack_turn"]=ce88.turns;ce88_peer["pack_target"]=ce88_target-ce88_axis
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("tactical commander releases obsolete target claim")
		checks+=1
		ce88_peer["pack_target"]=ce88_target;ce88_peer["slow_turns"]=2
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future:failures.append("tactical commander skipped claimant")
		checks+=1
		ce88_peer.erase("slow_turns");ce88_peer.erase("pack_post")
		# An announced firing lane remains protected even if its actor
		# already spent the current phase and cannot supply ordinary coverage.
		ce88_peer.pos=ce88_target+ce88_axis*2
		ce88_peer.species="leafwisp";ce88_peer.pp_primary=12
		ce88_peer["windup"]=true;ce88_peer["aim"]=-ce88_axis
		ce88.enemy_phase_spent[882]=true
		if not ce88.enemy_relief_blocks_lane(ce88_peer,ce88_future,ce88_target) or ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce89_origin:failures.append("tactical commander preserves announced ray")
		checks+=1
		ce88_peer.erase("windup")
		if ce88.enemy_role_predictive_step(ce88_actor,ce88_target)!=ce88_future or ce88_actor.pos!=ce89_origin or ce88.rng.state!=ce88_rng or not ce88.enemy_actions.is_empty():failures.append("tactical commander releases completed ray and stays pure")
		checks+=1
	# Compare the boolean short circuit against the complete bearing mask.
	# Each call uses fresh actors, occupancy and phase state.
	var ce91_cases:int=0
	var ce91_fast_checks:int=0
	var ce91_reference_checks:int=0
	for ce91_axis in Rules.DIR8:
		var ce91=Rules.new()
		var ce91_target:=Vector2i(7,7)
		var ce91_future:Vector2i=ce91_target+ce91_axis
		for ce91_x in range(-4,5):
			for ce91_y in range(-4,5):ce91.cells[ce91_target+Vector2i(ce91_x,ce91_y)]=true
		ce91.player=ce91_target;ce91.hp=100;ce91.max_hp=100
		var ce91_actor:Dictionary={"uid":910,"pos":ce91_target-ce91_axis,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		ce91.enemies.append(ce91_actor)
		var ce91_peers:Array[Dictionary]=[]
		for ce91_d in Rules.DIR:
			var ce91_pos:Vector2i=ce91_future+ce91_d
			if ce91_pos==ce91_target or ce91_pos==ce91_actor.pos:continue
			var ce91_peer:Dictionary={"uid":911+ce91_peers.size(),"pos":ce91_pos,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
			ce91.enemies.append(ce91_peer);ce91_peers.append(ce91_peer)
		var ce91_rng:int=ce91.rng.state
		for ce91_mode in range(6):
			ce91.enemy_phase_spent.clear()
			for ce91_peer in ce91_peers:
				ce91_peer.erase("sleep_turns");ce91_peer.erase("slow_turns");ce91_peer.erase("whiffer_turns")
				if ce91_mode==1:ce91_peer["sleep_turns"]=2
				if ce91_mode==2:ce91_peer["slow_turns"]=2
				if ce91_mode==3:ce91.enemy_phase_spent[int(ce91_peer.uid)]=true
				if ce91_mode==4:ce91_peer["whiffer_turns"]=2
			var ce91_query:Vector2i=ce91_target if ce91_mode==5 else ce91_future
			var ce91_full:Dictionary={"forecast_checks":0}
			var ce91_fast:Dictionary={"forecast_checks":0}
			var ce91_expected:bool=not ce91.enemy_regroup_forecast_headings(ce91_actor,ce91_target,ce91_query,ce91_peers,ce91_full).is_empty()
			var ce91_actual:bool=ce91.enemy_forecast_has_coverage(ce91_actor,ce91_target,ce91_query,ce91_peers,ce91_fast)
			var ce91_valid:Array[Dictionary]=[]
			for ce91_peer in ce91_peers:
				if ce91.enemy_squad_partner(ce91_actor,ce91_peer):ce91_valid.append(ce91_peer)
			if ce91_expected!=ce91_actual or ce91_expected!=ce91.enemy_forecast_has_coverage(ce91_actor,ce91_target,ce91_query,ce91_valid,{},true) or int(ce91_fast.forecast_checks)>int(ce91_full.forecast_checks):failures.append("forecast coverage short circuit equivalence")
			checks+=1;ce91_cases+=1
			ce91_fast_checks+=int(ce91_fast.forecast_checks);ce91_reference_checks+=int(ce91_full.forecast_checks)
		if ce91.rng.state!=ce91_rng or not ce91.enemy_actions.is_empty():failures.append("forecast coverage planning purity")
		checks+=1;ce91_cases+=1
	if ce91_fast_checks>=ce91_reference_checks:failures.append("forecast coverage short circuit reduces attack checks")
	checks+=1;ce91_cases+=1
	print("KINDRIA_FORECAST_COVERAGE_OPTIMIZATION checks=%d optimized=%d reference=%d"%[ce91_cases,ce91_fast_checks,ce91_reference_checks])
	var ce92_cases:int=0
	var ce92_fast_total:int=0
	var ce92_ref_total:int=0
	for ce92_dir in Rules.DIR8:
		var ce92=Rules.new()
		var ce92_target:=Vector2i(7,7)
		var ce92_future:Vector2i=ce92_target+ce92_dir
		var ce92_origin:Vector2i=ce92_target+Vector2i(-ce92_dir.y,ce92_dir.x)
		for ce92_x in range(-4,5):
			for ce92_y in range(-4,5):ce92.cells[ce92_target+Vector2i(ce92_x,ce92_y)]=true
		ce92.player=ce92_target;ce92.hp=100;ce92.max_hp=100;ce92.turns=20;ce92.stairs=Vector2i(13,13);ce92.relic=Vector2i(13,12)
		var ce92_actor:Dictionary={"uid":920,"pos":ce92_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"adaptive_seen":ce92_target,"adaptive_seen_turn":20,"adaptive_heading":ce92_dir,"adaptive_streak":2}
		ce92.enemies.append(ce92_actor)
		var ce92_rng:int=ce92.rng.state
		for ce92_mode in range(8):
			ce92_actor.pos=ce92_origin if ce92_mode!=1 else ce92_target-ce92_dir
			ce92_actor["adaptive_seen_turn"]=ce92.turns-1 if ce92_mode==2 else ce92.turns
			ce92_actor["adaptive_streak"]=1 if ce92_mode==3 else 2
			ce92_actor["windup"]=ce92_mode==5
			ce92_actor["personality_enabled"]=ce92_mode!=6
			ce92.ai_legacy_cardinal_replay=ce92_mode==7
			ce92.traps.clear()
			if ce92_mode==4:ce92.traps[ce92_future]="snare"
			var ce92_fast:Dictionary={"prediction_checks":0}
			var ce92_ref:Dictionary={"prediction_checks":0}
			var ce92_before:Vector2i=ce92_actor.pos
			var ce92_expected:Vector2i=ce92.enemy_role_predictive_step(ce92_actor,ce92_target,false,ce92_ref)
			var ce92_actual:Vector2i=ce92.enemy_role_predictive_step(ce92_actor,ce92_target,true,ce92_fast)
			if ce92_actual!=ce92_expected or int(ce92_fast.prediction_checks)>int(ce92_ref.prediction_checks) or ce92_actor.pos!=ce92_before or ce92.rng.state!=ce92_rng or not ce92.enemy_actions.is_empty():failures.append("predictive decision snapshot equivalence")
			checks+=1;ce92_cases+=1
			ce92_fast_total+=int(ce92_fast.prediction_checks);ce92_ref_total+=int(ce92_ref.prediction_checks)
	if ce92_fast_total>=ce92_ref_total:failures.append("predictive decision snapshot reduces validation")
	checks+=1;ce92_cases+=1
	print("KINDRIA_PREDICTION_SNAPSHOT checks=%d optimized=%d reference=%d"%[ce92_cases,ce92_fast_total,ce92_ref_total])
	# Compare a prefiltered local roster against the complete enemy scan.
	var ce93_cases:int=0
	var ce93_fast_total:int=0
	var ce93_ref_total:int=0
	for ce93_axis in Rules.DIR8:
		var ce93=Rules.new()
		var ce93_target:=Vector2i(10,10)
		var ce93_post:Vector2i=ce93_target+ce93_axis
		var ce93_origin:Vector2i=ce93_target-ce93_axis
		for ce93_x in range(-7,8):
			for ce93_y in range(-7,8):ce93.cells[ce93_target+Vector2i(ce93_x,ce93_y)]=true
		ce93.player=ce93_target;ce93.hp=100;ce93.max_hp=100;ce93.turns=20;ce93.stairs=Vector2i(19,19);ce93.relic=Vector2i(19,18)
		var ce93_actor:Dictionary={"uid":930,"pos":ce93_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true}
		ce93.enemies.append(ce93_actor)
		var ce93_side:=Vector2i(-ce93_axis.y,ce93_axis.x)
		var ce93_peer:Dictionary={"uid":931,"pos":ce93_target+Vector2i(signi(ce93_side.x),signi(ce93_side.y)),"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pack_post":ce93_post,"pack_target":ce93_target,"pack_turn":20}
		ce93.enemies.append(ce93_peer)
		for ce93_i in range(8):
			ce93.enemies.append({"uid":940+ce93_i,"pos":ce93_target+Rules.DIR8[ce93_i]*6,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pack_post":ce93_post,"pack_target":ce93_target,"pack_turn":20})
		var ce93_rng:int=ce93.rng.state
		for ce93_mode in range(7):
			ce93_peer["sleep_turns"]=2 if ce93_mode==1 else 0
			ce93_peer["slow_turns"]=2 if ce93_mode==2 else 0
			ce93_peer["pack_turn"]=18 if ce93_mode==3 else 20
			ce93_peer["windup"]=ce93_mode==4
			ce93.traps.clear();ce93.allies.clear()
			if ce93_mode==5:ce93.traps[ce93_post]="snare"
			if ce93_mode==6:ce93.allies.append({"uid":959,"pos":ce93_post,"hp":20})
			var ce93_valid:Array[Dictionary]=[]
			for ce93_other in ce93.enemies:
				if ce93.enemy_squad_partner(ce93_actor,ce93_other):ce93_valid.append(ce93_other)
			var ce93_work:Dictionary={"claim_roster_checks":0,"claim_partner_checks":0}
			var ce93_reference:Dictionary={"claim_roster_checks":0,"claim_partner_checks":0}
			var ce93_occupied:Dictionary=ce93.navigation_occupancy(false)
			var ce93_expected:Dictionary=ce93.enemy_pack_reserved_posts(ce93_actor,ce93_target,ce93_occupied,true,ce93_reference)
			var ce93_actual:Dictionary=ce93.enemy_pack_reserved_posts(ce93_actor,ce93_target,ce93_occupied,true,ce93_work,ce93_valid)
			if ce93_expected!=ce93_actual or int(ce93_work.claim_partner_checks)!=0 or (ce93_mode==0 and not ce93_actual.has(ce93_post)) or (ce93_mode!=0 and not ce93_actual.is_empty()) or ce93.rng.state!=ce93_rng or not ce93.enemy_actions.is_empty():failures.append("reservation roster exact equivalence")
			checks+=1;ce93_cases+=1
			ce93_fast_total+=int(ce93_work.claim_roster_checks);ce93_ref_total+=int(ce93_reference.claim_roster_checks)
	if ce93_fast_total>=ce93_ref_total:failures.append("reservation roster scan reduction")
	checks+=1;ce93_cases+=1
	print("KINDRIA_RESERVATION_ROSTER checks=%d optimized=%d reference=%d"%[ce93_cases,ce93_fast_total,ce93_ref_total])
	# Rotate and reflect a two-step corridor, testing fresh occupancy,
	# hazards, direct intercepts and parity with the original linear queries.
	var ce94_cases:int=0
	var ce94_reads:int=0
	var ce94_scans:int=0
	var ce94_snapshots:int=0
	for ce94_axis in Rules.DIR:
		var ce94=Rules.new()
		var ce94_target:=Vector2i(10,10)
		var ce94_side:=Vector2i(-ce94_axis.y,ce94_axis.x)
		var ce94_post:Vector2i=ce94_target+ce94_axis*2
		var ce94_step:Vector2i=ce94_target+ce94_axis*3
		var ce94_origin:Vector2i=ce94_target+ce94_axis*4
		for ce94_x in range(-5,6):
			for ce94_y in range(-5,6):ce94.cells[ce94_target+Vector2i(ce94_x,ce94_y)]=true
		ce94.cells.erase(ce94_post+ce94_side);ce94.cells.erase(ce94_post-ce94_side)
		ce94.player=ce94_target;ce94.hp=100;ce94.max_hp=100;ce94.turns=20;ce94.stairs=Vector2i(19,19);ce94.relic=Vector2i(19,18)
		var ce94_actor:Dictionary={"uid":940,"pos":ce94_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"adaptive_seen":ce94_target,"adaptive_seen_turn":20,"adaptive_heading":ce94_axis,"adaptive_streak":2}
		ce94.enemies.append(ce94_actor)
		var ce94_rng:int=ce94.rng.state
		for ce94_mode in range(8):
			ce94_actor.pos=ce94_step if ce94_mode==7 else ce94_origin
			ce94.allies.clear();ce94.traps.clear();ce94.player_traps.clear()
			if ce94_mode==1:ce94.allies.append({"uid":941,"pos":ce94_step,"hp":20})
			if ce94_mode==2:ce94.allies.append({"uid":941,"pos":ce94_step,"hp":0})
			if ce94_mode==3:ce94.allies.append({"uid":941,"pos":ce94_post,"hp":20})
			if ce94_mode==4:ce94.traps[ce94_step]="snare"
			if ce94_mode==5:ce94.player_traps[ce94_post]="snare"
			if ce94_mode==6:ce94.enemies.append({"uid":942,"pos":ce94_step,"hp":30})
			var ce94_fast:Dictionary={"prediction_occupancy_reads":0,"prediction_occupancy_scans":0,"prediction_occupancy_snapshots":0}
			var ce94_ref:Dictionary={"prediction_occupancy_scans":0}
			var ce94_expected:Vector2i=ce94.enemy_predictive_cutoff_step(ce94_actor,ce94_target,{},[],null,ce94_ref,false)
			var ce94_actual:Vector2i=ce94.enemy_predictive_cutoff_step(ce94_actor,ce94_target,{},[],null,ce94_fast,true)
			if ce94_actual!=ce94_expected or (ce94_mode in [0,2] and ce94_actual!=ce94_step) or (ce94_mode==7 and (ce94_actual!=ce94_post or int(ce94_fast.prediction_occupancy_snapshots)!=0)) or ce94.rng.state!=ce94_rng or not ce94.enemy_actions.is_empty():failures.append("prediction occupancy exact parity")
			checks+=1;ce94_cases+=1
			ce94_reads+=int(ce94_fast.prediction_occupancy_reads);ce94_scans+=int(ce94_ref.prediction_occupancy_scans);ce94_snapshots+=int(ce94_fast.prediction_occupancy_snapshots)
			if ce94_mode==6:ce94.enemies.pop_back()
	if ce94_reads<=0 or ce94_snapshots<=0 or ce94_scans<=ce94_snapshots:failures.append("prediction occupancy staged scan reuse")
	checks+=1;ce94_cases+=1
	print("KINDRIA_PREDICTION_OCCUPANCY checks=%d reads=%d reference_scans=%d snapshots=%d"%[ce94_cases,ce94_reads,ce94_scans,ce94_snapshots])
	# Build a narrow diagonal corridor with actual orthogonal corner supports.
	var ce95_cases:int=0
	for ce95_axis in Rules.DIR8:
		if ce95_axis in Rules.DIR:continue
		var ce95=Rules.new()
		var ce95_target:=Vector2i(10,10)
		var ce95_future:Vector2i=ce95_target+ce95_axis
		var ce95_post:Vector2i=ce95_future+ce95_axis
		var ce95_origin:Vector2i=ce95_post+ce95_axis
		var ce95_x:=Vector2i(ce95_axis.x,0)
		var ce95_y:=Vector2i(0,ce95_axis.y)
		for ce95_i in range(4):
			var ce95_tile:Vector2i=ce95_target+ce95_axis*ce95_i
			ce95.cells[ce95_tile]=true
			if ce95_i<3:
				ce95.cells[ce95_tile+ce95_x]=true;ce95.cells[ce95_tile+ce95_y]=true
		ce95.player=ce95_target;ce95.hp=100;ce95.max_hp=100;ce95.turns=20;ce95.stairs=Vector2i(19,19);ce95.relic=Vector2i(19,18)
		var ce95_actor:Dictionary={"uid":950,"pos":ce95_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"personality_enabled":true,"adaptive_seen":ce95_target,"adaptive_seen_turn":20,"adaptive_heading":ce95_axis,"adaptive_streak":2}
		ce95.enemies.append(ce95_actor)
		var ce95_rng:int=ce95.rng.state
		if not ce95.enemy_diagonal_cutoff_mouth(ce95_post,ce95_axis) or ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_post:failures.append("diagonal prediction narrow legal corridor")
		checks+=1
		ce95.ai_legacy_cardinal_replay=true
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction legacy replay")
		checks+=1
		ce95.ai_legacy_cardinal_replay=false;ce95_actor.personality_enabled=false
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction personality compatibility")
		checks+=1
		ce95_actor.personality_enabled=true
		ce95.cells.erase(ce95_post+ce95_x)
		if ce95.enemy_diagonal_cutoff_mouth(ce95_post,ce95_axis) or ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction corner blocked")
		checks+=1
		ce95.cells[ce95_post+ce95_x]=true
		var ce95_lateral:Vector2i=ce95_post+ce95_x-ce95_y
		ce95.cells[ce95_lateral]=true
		if ce95.enemy_diagonal_cutoff_mouth(ce95_post,ce95_axis) or ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction lateral branch")
		checks+=1
		ce95.cells.erase(ce95_lateral)
		ce95.traps[ce95_post]="snare"
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction trapped post")
		checks+=1
		ce95.traps.clear()
		ce95.allies.append({"uid":951,"pos":ce95_post,"hp":20})
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_origin:failures.append("diagonal prediction occupied post")
		checks+=1
		ce95.allies.clear()
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target,{ce95_post:true})!=ce95_origin:failures.append("diagonal prediction reserved post")
		checks+=1
		if ce95.enemy_predictive_cutoff_step(ce95_actor,ce95_target)!=ce95_post or ce95_actor.pos!=ce95_origin or ce95.rng.state!=ce95_rng or not ce95.enemy_actions.is_empty():failures.append("diagonal prediction fresh pure decision")
		checks+=1
		ce95_cases+=9
	print("KINDRIA_DIAGONAL_PREDICTION checks=%d"%ce95_cases)
	# A third escape step can turn after a mixed cardinal/diagonal route.
	# Rotation/reflection fixtures explicitly distinguish alternative gates
	# from alternative paths through the same gate.
	var ce96_cases:int=0
	for ce96_axis in Rules.DIR:
		for ce96_sign in [-1,1]:
			var ce96=Rules.new()
			var ce96_target:=Vector2i(10,10)
			var ce96_side:=Vector2i(-ce96_axis.y,ce96_axis.x)*int(ce96_sign)
			var ce96_gate:Vector2i=ce96_target+ce96_axis
			var ce96_support_a:Vector2i=ce96_gate+ce96_axis
			var ce96_support_b:Vector2i=ce96_gate+ce96_side
			var ce96_middle:Vector2i=ce96_support_a+ce96_side
			var ce96_end:Vector2i=ce96_middle+ce96_axis
			var ce96_origin:Vector2i=ce96_end+ce96_axis
			for ce96_tile in [ce96_target,ce96_gate,ce96_support_a,ce96_support_b,ce96_middle,ce96_end,ce96_origin]:ce96.cells[ce96_tile]=true
			var ce96_rng:int=ce96.rng.state
			var ce96_short:Dictionary=ce96.enemy_exit_route_index(ce96_target,ce96_origin,{})
			var ce96_long:Dictionary=ce96.enemy_exit_extended_index(ce96_target,ce96_origin,{},ce96_short)
			if not ce96_long.routes.get(ce96_gate,{}).has(ce96_end) or int(ce96_long.frequency.get(ce96_end,0))!=1 or ce96.enemy_exit_exclusive_count(ce96_gate,ce96_long)!=1:failures.append("mixed escape extension unique gate")
			checks+=1
			ce96.cells[ce96_target+ce96_side]=true
			ce96_short=ce96.enemy_exit_route_index(ce96_target,ce96_origin,{})
			ce96_long=ce96.enemy_exit_extended_index(ce96_target,ce96_origin,{},ce96_short)
			if int(ce96_long.frequency.get(ce96_end,0))!=2 or ce96.enemy_exit_exclusive_count(ce96_gate,ce96_long)!=0:failures.append("mixed escape extension alternate gate")
			checks+=1
			ce96.cells.erase(ce96_target+ce96_side)
			ce96.traps[ce96_middle]="snare"
			ce96_short=ce96.enemy_exit_route_index(ce96_target,ce96_origin,{})
			ce96_long=ce96.enemy_exit_extended_index(ce96_target,ce96_origin,{},ce96_short)
			if ce96_long.frequency.has(ce96_end):failures.append("mixed escape extension middle hazard")
			checks+=1
			ce96.traps.clear()
			ce96_short=ce96.enemy_exit_route_index(ce96_target,ce96_origin,{ce96_end:true})
			ce96_long=ce96.enemy_exit_extended_index(ce96_target,ce96_origin,{ce96_end:true},ce96_short)
			if ce96_long.frequency.has(ce96_end):failures.append("mixed escape extension occupied destination")
			checks+=1
			ce96_short=ce96.enemy_exit_route_index(ce96_target,ce96_end,{ce96_end:true})
			ce96_long=ce96.enemy_exit_extended_index(ce96_target,ce96_end,{ce96_end:true},ce96_short)
			if int(ce96_long.frequency.get(ce96_end,0))!=1:failures.append("mixed escape extension vacated origin")
			checks+=1
			ce96.player_traps[ce96_end]="snare"
			ce96_long=ce96.enemy_exit_extended_index(ce96_target,ce96_end,{ce96_end:true},ce96_short)
			if ce96_long.frequency.has(ce96_end) or ce96.rng.state!=ce96_rng or not ce96.enemy_actions.is_empty():failures.append("mixed escape extension hazard and purity")
			checks+=1
			ce96_cases+=6
	print("KINDRIA_MIXED_ESCAPE_EXTENSION checks=%d"%ce96_cases)
	print("KINDRIA_TACTICAL_COMMANDER checks=24")
	print("KINDRIA_PREDICTIVE_ROLE_ALLOCATION checks=24")
	print("KINDRIA_COORDINATED_PREDICTIVE_COVERAGE checks=%d"%ce88_cases)
	print("KINDRIA_SURROUND_CLAIMS checks=24")
	print("KINDRIA_COORDINATED_EXIT checks=%d"%ce82_cases)
	# Independent rotated and reflected diagonal branches: no corner cutting,
	# no occupied or hazardous endpoints, and vacated origin is considered.
	var ce83_cases:int=16
	for ce83_axis in Rules.DIR:
		for ce83_sign in [-1,1]:
			var ce83=Rules.new()
			var ce83_target:=Vector2i(7,7)
			var ce83_side:=Vector2i(-ce83_axis.y,ce83_axis.x)*int(ce83_sign)
			var ce83_gate:Vector2i=ce83_target+ce83_axis
			var ce83_forward:Vector2i=ce83_gate+ce83_axis
			var ce83_flank:Vector2i=ce83_gate+ce83_side
			var ce83_diagonal:Vector2i=ce83_forward+ce83_side
			for ce83_tile in [ce83_target,ce83_gate,ce83_forward,ce83_flank,ce83_diagonal]:ce83.cells[ce83_tile]=true
			var ce83_occupied:Dictionary={ce83_forward:true}
			var ce83_origin:Vector2i=ce83_diagonal
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_origin,ce83_occupied)!=1:failures.append("exit coverage diagonal branch")
			checks+=1
			ce83.cells.erase(ce83_flank)
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_origin,ce83_occupied)!=0:failures.append("exit coverage diagonal corner")
			checks+=1
			ce83.cells[ce83_flank]=true
			ce83_occupied[ce83_diagonal]=true
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_origin,ce83_occupied)!=1:failures.append("exit coverage vacated origin")
			checks+=1
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_target,ce83_occupied)!=0:failures.append("exit coverage occupied diagonal")
			checks+=1
			ce83_occupied.erase(ce83_diagonal)
			ce83.traps[ce83_diagonal]="snare"
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_origin,ce83_occupied)!=0:failures.append("exit coverage diagonal hazard")
			checks+=1
			ce83.traps.clear()
			ce83_occupied[ce83_gate]=true
			if ce83.enemy_exit_onward_count(ce83_target,ce83_gate,ce83_origin,ce83_occupied)!=0:failures.append("exit coverage occupied gate")
			checks+=1
			ce83_cases+=6
	print("KINDRIA_ESCAPE_ROUTE_COVERAGE checks=%d"%ce83_cases)
	# Open terrain supplies redundant diagonal bypasses. Occupying or trapping
	# those alternate gates changes exclusive coverage on the next pure call.
	var ce84_cases:int=0
	for ce84_axis in Rules.DIR:
		var ce84=Rules.new()
		var ce84_target:=Vector2i(7,7)
		var ce84_side:=Vector2i(-ce84_axis.y,ce84_axis.x)
		var ce84_gate:Vector2i=ce84_target+ce84_axis
		var ce84_origin:=Vector2i(3,3)
		for ce84_x in range(-2,3):
			for ce84_y in range(-2,3):ce84.cells[ce84_target+Vector2i(ce84_x,ce84_y)]=true
		var ce84_occupied:Dictionary={}
		var ce84_index:Dictionary=ce84.enemy_exit_route_index(ce84_target,ce84_origin,ce84_occupied)
		if ce84_index.routes.size()!=8 or ce84_index.routes.get(ce84_gate,[]).size()!=3 or ce84.enemy_exit_exclusive_count(ce84_gate,ce84_index)!=0:failures.append("escape prediction open diagonal bypass")
		checks+=1
		var ce84_middle:Vector2i=ce84_target+ce84_axis*2
		if int(ce84_index.frequency.get(ce84_middle,0))!=3:failures.append("escape prediction convergent destination count")
		checks+=1
		var ce84_a:Vector2i=ce84_gate+ce84_side
		var ce84_b:Vector2i=ce84_gate-ce84_side
		ce84_occupied[ce84_a]=true;ce84_occupied[ce84_b]=true
		ce84_index=ce84.enemy_exit_route_index(ce84_target,ce84_origin,ce84_occupied)
		if ce84.enemy_exit_exclusive_count(ce84_gate,ce84_index)!=3 or int(ce84_index.frequency.get(ce84_middle,0))!=1:failures.append("escape prediction occupied alternate gates")
		checks+=1
		ce84_occupied.clear()
		ce84.traps[ce84_a]="snare";ce84.player_traps[ce84_b]="snare"
		ce84_index=ce84.enemy_exit_route_index(ce84_target,ce84_origin,ce84_occupied)
		if ce84.enemy_exit_exclusive_count(ce84_gate,ce84_index)!=3:failures.append("escape prediction hazardous alternate gates")
		checks+=1
		ce84.traps.clear();ce84.player_traps.clear()
		ce84.cells.erase(ce84_a);ce84.cells.erase(ce84_b)
		ce84_index=ce84.enemy_exit_route_index(ce84_target,ce84_origin,ce84_occupied)
		if ce84.enemy_exit_exclusive_count(ce84_gate,ce84_index)!=1:failures.append("escape prediction solid corners remove diagonal endpoints")
		checks+=1
		ce84.cells[ce84_a]=true;ce84.cells[ce84_b]=true
		var ce84_rng:int=ce84.rng.state
		ce84_index=ce84.enemy_exit_route_index(ce84_target,ce84_origin,ce84_occupied)
		if ce84.enemy_exit_exclusive_count(ce84_gate,ce84_index)!=0 or ce84.rng.state!=ce84_rng or not ce84.enemy_actions.is_empty():failures.append("escape prediction fresh pure route index")
		checks+=1
		ce84_cases+=6
	print("KINDRIA_ESCAPE_PREDICTION checks=%d"%ce84_cases)
	# A diagonal mouth is accessible to both actors without cutting corners.
	# Rotate and reflect the narrow approach, including every diagonal gate.
	var ce85_cases:int=0
	for ce85_axis in Rules.DIR:
		for ce85_sign in [-1,1]:
			var ce85=Rules.new()
			var ce85_target:=Vector2i(7,7)
			var ce85_side:=Vector2i(-ce85_axis.y,ce85_axis.x)*int(ce85_sign)
			var ce85_gate:Vector2i=ce85_target+ce85_axis+ce85_side
			var ce85_origin:Vector2i=ce85_gate+ce85_axis
			var ce85_corner:Vector2i=ce85_target+ce85_axis
			var ce85_other:Vector2i=ce85_target+ce85_side
			for ce85_tile in [ce85_target,ce85_gate,ce85_origin,ce85_corner,ce85_other]:ce85.cells[ce85_tile]=true
			ce85.player=ce85_target;ce85.hp=100;ce85.max_hp=100;ce85.turns=20;ce85.stairs=Vector2i(13,13);ce85.relic=Vector2i(13,12)
			var ce85_actor:Dictionary={"uid":851,"pos":ce85_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
			ce85.enemies.append(ce85_actor)
			var ce85_rng:int=ce85.rng.state
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_gate:failures.append("diagonal exit narrow mouth")
			checks+=1
			ce85.ai_legacy_cardinal_replay=true
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit legacy cardinal")
			checks+=1
			ce85.ai_legacy_cardinal_replay=false;ce85_actor.personality_enabled=false
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit personality gate")
			checks+=1
			ce85_actor.personality_enabled=true
			ce85.traps[ce85_gate]="snare"
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit hazard")
			checks+=1
			ce85.traps.clear()
			ce85.allies.append({"uid":852,"pos":ce85_gate,"hp":20})
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit occupancy")
			checks+=1
			ce85.allies.clear()
			ce85.cells.erase(ce85_other)
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit corner veto")
			checks+=1
			ce85.cells[ce85_other]=true
			var ce85_open:Vector2i=ce85_gate+ce85_side
			ce85.cells[ce85_open]=true
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_origin:failures.append("diagonal exit not open room")
			checks+=1
			ce85.cells.erase(ce85_open)
			if ce85.enemy_exit_block_step(ce85_actor,ce85_target)!=ce85_gate or ce85_actor.pos!=ce85_origin or ce85_actor.pp_primary!=0 or ce85.rng.state!=ce85_rng or not ce85.enemy_actions.is_empty():failures.append("diagonal exit fresh pure decision")
			checks+=1
			ce85_cases+=8
	print("KINDRIA_DIAGONAL_EXIT_INTERCEPTION checks=%d"%ce85_cases)
	# Control and exit specialists must not block a ready teammate's attack.
	var control_shooter:Dictionary={"uid":94,"pos":Vector2i(1,3),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	control_fixture.enemies.append(control_shooter)
	if not control_fixture.enemy_relief_blocks_lane(control_shooter,setup_tile,control_fixture.player) or control_fixture.enemy_control_setup_step(controller,control_fixture.player)==setup_tile:failures.append("control setup preserves friendly ray")
	checks+=1
	control_shooter["cooldown"]=1
	if control_fixture.enemy_control_setup_step(controller,control_fixture.player)!=setup_tile:failures.append("control setup uses released ray")
	checks+=1
	control_fixture.enemies.pop_back()
	var exit_shooter:Dictionary={"uid":95,"pos":Vector2i(6,3),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	exit_fixture.enemies.append(exit_shooter)
	# The side doorway initially hides the shooter behind a solid corner.
	# Open the observation tile without changing the doorway degree or ray.
	exit_fixture.cells[Vector2i(5,2)]=true
	if not exit_fixture.enemy_squad_partner(exit_actor,exit_shooter):failures.append("exit interception visible shooter fixture")
	checks+=1
	if not exit_fixture.enemy_relief_blocks_lane(exit_shooter,Vector2i(4,3),exit_fixture.player) or exit_fixture.enemy_exit_block_step(exit_actor,exit_fixture.player)!=exit_actor.pos:failures.append("exit interception preserves friendly ray")
	checks+=1
	exit_shooter["cooldown"]=1
	if exit_fixture.enemy_exit_block_step(exit_actor,exit_fixture.player)!=Vector2i(4,3):failures.append("exit interception uses released ray")
	checks+=1
	exit_fixture.enemies.pop_back()
	print("KINDRIA_TERRAIN_CONTROL push=9 exit=6 setup=4")
	# Learned status utility is compared to direct attacks, including shared recovery.
	var status_fixture=Rules.new()
	for y in range(1,7):
		for x in range(1,7):status_fixture.cells[Vector2i(x,y)]=true
	status_fixture.rooms.append(Rect2i(1,1,6,6))
	status_fixture.player=Vector2i(4,3)
	var status_actor:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"coralcrab","ecology_role":"hunter","ecology_search_enabled":true,"control_move":"eos_085","pp_control":5,"pp_primary":0,"pp_secondary":0,"stages":{"accuracy":10}}
	status_fixture.enemies.append(status_actor)
	var debuff_move:Dictionary=Rules.MOVE_LIBRARY["eos_085"]
	var solo_utility:float=status_fixture.enemy_status_utility(status_actor,debuff_move)
	status_fixture.enemies.append({"uid":1,"pos":Vector2i(4,4),"hp":20,"kind":0,"ecology_search_enabled":true,"pp_primary":10,"pp_secondary":0})
	if solo_utility<=0.0 or status_fixture.enemy_status_utility(status_actor,debuff_move)<=solo_utility or status_actor.pp_control!=5 or not status_fixture.player_stages.is_empty():failures.append("status utility team benefit and purity")
	checks+=1
	status_fixture.enemies.pop_back()
	status_fixture.shield_kind="safeguard";status_fixture.shield_turns=2
	if status_fixture.enemy_status_utility(status_actor,debuff_move)!=0.0:failures.append("status safeguard gate")
	status_fixture.shield_kind="";status_fixture.shield_turns=0
	checks+=1
	status_fixture.enemy_turn_actions()
	if status_actor.pp_control!=4 or status_actor.get("last_move_slot","")!="control" or int(status_fixture.player_stages.get("attack",0))!=-1 or int(status_fixture.player_stages.get("defense",0))!=-1 or status_fixture.enemy_actions.size()!=1:failures.append("status actual learned debuff action")
	checks+=1
	status_fixture.player_stages={"attack":-2,"defense":-2}
	if status_fixture.enemy_status_utility(status_actor,debuff_move)!=0.0:failures.append("status redundant debuff")
	checks+=1
	var sleep_move:Dictionary=Rules.MOVE_LIBRARY["eos_079"]
	var paralysis_move:Dictionary=Rules.MOVE_LIBRARY["eos_192"]
	if status_fixture.enemy_status_utility(status_actor,sleep_move)<=0.0 or status_fixture.enemy_status_utility(status_actor,paralysis_move)<=0.0:failures.append("status available control utility")
	checks+=1
	status_fixture.player_boons["hostile_control_recovery"]=8
	if status_fixture.enemy_status_utility(status_actor,sleep_move)!=0.0 or status_fixture.enemy_status_utility(status_actor,paralysis_move)!=0.0:failures.append("status shared recovery")
	status_fixture.player_boons.clear()
	checks+=1
	status_fixture.player_boons["sleepless"]=1
	if status_fixture.enemy_status_utility(status_actor,sleep_move)!=0.0:failures.append("status sleep immunity")
	status_fixture.player_boons.clear()
	checks+=1
	status_fixture.cells.erase(Vector2i(4,3))
	if status_fixture.enemy_status_utility(status_actor,debuff_move)!=0.0:failures.append("status occlusion")
	status_fixture.cells[Vector2i(4,3)]=true
	checks+=1
	status_actor["control_cooldown"]=0;status_actor["pp_control"]=0
	if status_fixture.enemy_execute_control(0):failures.append("status depleted PP")
	checks+=1
	status_fixture.player_stages.clear()
	status_actor["pp_control"]=4;status_actor["pp_primary"]=12;status_actor["pp_secondary"]=10
	status_fixture.tier=5
	if status_fixture.enemy_execute_control(0):failures.append("status stronger attack priority")
	checks+=1
	# A decoy must not permit real-target status control or consume PP/RNG.
	status_actor["pp_primary"]=0;status_actor["pp_secondary"]=0
	var status_contact_rng:int=status_fixture.rng.state
	var status_contact_actions:int=status_fixture.enemy_actions.size()
	status_fixture.player_boons["decoy"]=2
	if status_fixture.enemy_status_utility(status_actor,debuff_move)!=0.0 or status_fixture.enemy_execute_control(0):failures.append("status decoy denies real target")
	checks+=1
	status_fixture.player_boons.erase("decoy")
	var status_contact_hp:int=status_fixture.hp
	status_fixture.hp=0
	if status_fixture.enemy_status_utility(status_actor,debuff_move)!=0.0 or status_fixture.enemy_execute_control(0):failures.append("status defeated target denied")
	checks+=1
	status_fixture.hp=status_contact_hp
	if status_fixture.enemy_status_utility(status_actor,debuff_move)<=0.0 or status_actor.pp_control!=4 or status_fixture.rng.state!=status_contact_rng or status_fixture.enemy_actions.size()!=status_contact_actions or not status_fixture.player_stages.is_empty():failures.append("status contact restoration and purity")
	checks+=1
	# Tactical utility must use the same two accuracy rolls as execution.
	var status_accuracy_move:Dictionary=debuff_move.duplicate()
	status_accuracy_move["acc1"]=80;status_accuracy_move["acc2"]=75
	var status_high_chance:float=status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move)
	var status_high_utility:float=status_fixture.enemy_status_utility(status_actor,status_accuracy_move)
	status_actor.stages["accuracy"]=-10
	var status_low_chance:float=status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move)
	if status_low_chance>=status_high_chance or status_fixture.enemy_status_utility(status_actor,status_accuracy_move)>=status_high_utility:failures.append("status tactical accuracy stage")
	checks+=1
	status_fixture.player_stages["evasion"]=10
	if status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move)>=status_low_chance:failures.append("status tactical evasion stage")
	checks+=1
	status_accuracy_move["acc2"]=125
	if not is_equal_approx(status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move),.8):failures.append("status second accuracy sentinel")
	checks+=1
	status_accuracy_move["acc1"]=125
	if not is_equal_approx(status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move),1.0):failures.append("status both accuracy sentinels")
	checks+=1
	status_actor["whiffer_turns"]=1
	if status_fixture.enemy_status_hit_chance(status_actor,status_accuracy_move)!=0.0:failures.append("status guaranteed whiff forecast")
	checks+=1
	status_actor.erase("whiffer_turns");status_actor.stages["accuracy"]=10;status_fixture.player_stages.clear()
	if status_fixture.rng.state!=status_contact_rng or status_actor.pp_control!=4 or status_fixture.enemy_actions.size()!=status_contact_actions:failures.append("status accuracy forecast purity")
	checks+=1
	# A blocked direct attack must not crowd out a viable learned status move.
	status_actor.species="rootgnawer";status_actor.pp_primary=12
	if status_fixture.enemy_execute_control(0) or status_actor.pp_control!=4 or status_fixture.rng.state!=status_contact_rng:failures.append("status real direct attack remains preferred")
	checks+=1
	status_fixture.player_boons["magnet"]=3
	status_fixture.gravity_active=true
	if status_fixture.enemy_execute_control(0) or status_actor.pp_control!=4 or status_fixture.rng.state!=status_contact_rng:failures.append("status gravity restores direct competition")
	checks+=1
	status_fixture.gravity_active=false
	if not status_fixture.enemy_execute_control(0) or status_actor.pp_control!=3 or status_actor.pp_primary!=12 or status_fixture.enemy_actions.size()!=status_contact_actions+1 or int(status_fixture.player_stages.get("defense",0))!=-1:failures.append("status viable debuff replaces immune attack")
	checks+=1
	# A tactical actor with no ready signature can still choose a free basic hit.
	var basic_status=Rules.new()
	for y in range(1,6):
		for x in range(1,6):basic_status.cells[Vector2i(x,y)]=true
	basic_status.player=Vector2i(3,3);basic_status.hp=100;basic_status.max_hp=100;basic_status.tier=5
	var basic_status_actor:Dictionary={"uid":91,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_search_enabled":true,"personality_enabled":true,"control_move":"eos_085","pp_control":5,"pp_primary":0,"pp_secondary":0,"stages":{"accuracy":10}}
	basic_status.enemies.append(basic_status_actor)
	var basic_status_rng:int=basic_status.rng.state
	if basic_status.enemy_execute_control(0) or basic_status_actor.pp_control!=5 or basic_status.rng.state!=basic_status_rng or not basic_status.enemy_actions.is_empty():failures.append("status strong free basic preferred")
	checks+=1
	basic_status_actor.pp_primary=10;basic_status_actor["cooldown"]=2
	if basic_status.enemy_execute_control(0) or basic_status_actor.pp_primary!=10 or basic_status_actor.pp_control!=5 or basic_status_actor.cooldown!=2:failures.append("status cooldown fallback basic preferred")
	checks+=1
	basic_status_actor.pp_primary=0;basic_status_actor.erase("cooldown");basic_status.tier=0
	if not basic_status.enemy_execute_control(0) or basic_status_actor.pp_control!=4 or basic_status.enemy_actions.size()!=1 or int(basic_status.player_stages.get("defense",0))!=-1:failures.append("status useful debuff beats weak basic")
	checks+=1
	# Sight alone does not make a short-range or cardinal-only move legal.
	var geometry_status=Rules.new()
	for y in range(1,7):
		for x in range(1,7):geometry_status.cells[Vector2i(x,y)]=true
	geometry_status.player=Vector2i(5,3);geometry_status.hp=100
	var geometry_actor:Dictionary={"uid":92,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"coralcrab","ecology_search_enabled":true,"control_move":"eos_085","pp_control":5,"pp_primary":0,"pp_secondary":0,"stages":{"accuracy":10}}
	geometry_status.enemies.append(geometry_actor)
	var geometry_rng:int=geometry_status.rng.state
	if not geometry_status.enemy_live_contact(geometry_actor,geometry_status.player) or geometry_status.enemy_status_utility(geometry_actor,debuff_move)!=0.0 or geometry_status.enemy_execute_control(0):failures.append("status visible but out of reach")
	checks+=1
	geometry_status.player=Vector2i(4,4)
	if geometry_status.enemy_status_aim(geometry_actor.pos,debuff_move)!=Vector2i(1,1) or geometry_status.enemy_status_utility(geometry_actor,debuff_move)<=0.0:failures.append("status eight direction geometry accepted")
	checks+=1
	var diagonal_status:Dictionary=debuff_move.duplicate()
	diagonal_status["pattern"]="corner_front"
	if geometry_status.enemy_status_aim(geometry_actor.pos,diagonal_status)==Vector2i.ZERO or geometry_status.enemy_status_utility(geometry_actor,diagonal_status)<=0.0:failures.append("status legal diagonal geometry")
	checks+=1
	geometry_status.player=Vector2i(4,3)
	if geometry_status.enemy_status_utility(geometry_actor,debuff_move)<=0.0 or geometry_actor.pp_control!=5 or geometry_status.rng.state!=geometry_rng or not geometry_status.enemy_actions.is_empty():failures.append("status geometry restoration purity")
	checks+=1
	print("KINDRIA_STATUS_TACTICS utility=2 gates=7 action=1 redundancy=1 priority=1 contact_purity=1 accuracy=6 alternatives=3 basic=3 geometry=4")
	# Area attacks hit each party member once, without sharing the player's shield.
	var area_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):area_fixture.cells[Vector2i(x,y)]=true
	area_fixture.player=Vector2i(5,4)
	var area_actor:Dictionary={"uid":0,"pos":Vector2i(3,4),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	area_fixture.enemies.append(area_actor)
	area_fixture.allies.append({"uid":1000,"pos":Vector2i(3,3),"hp":20,"species":"reef_pup"})
	area_fixture.allies.append({"uid":1001,"pos":Vector2i(3,5),"hp":20,"species":"reef_pup"})
	area_fixture.allies.append({"uid":1002,"pos":Vector2i(7,7),"hp":20,"species":"reef_pup"})
	var area_aim:Vector2i=area_fixture.enemy_area_aim(area_actor,"radius",2)
	var area_tiles:Dictionary=area_fixture.attack_footprint(area_actor.pos,area_aim,"radius",2)
	if not area_tiles.has(area_fixture.player) or area_fixture.enemy_area_allies(area_actor.pos,area_tiles).size()!=2 or not area_fixture.enemy_has_party_area_attack(area_actor):failures.append("area target selection and ally priority")
	checks+=1
	if area_fixture.enemy_area_bonus(area_actor,"radius",2,area_aim)<=0.0 or area_fixture.enemy_area_bonus(area_actor,"line",2,area_aim)!=0.0 or area_actor.pp_primary!=12:failures.append("area score and purity")
	checks+=1
	var area_hp:int=area_fixture.hp
	area_fixture.shield_kind="protect";area_fixture.shield_turns=2
	area_fixture.enemy_turn_actions()
	if area_fixture.hp!=area_hp or int(area_fixture.allies[0].hp)>=20 or int(area_fixture.allies[1].hp)>=20 or int(area_fixture.allies[2].hp)!=20:failures.append("area independent party damage")
	checks+=1
	if area_fixture.enemy_actions.size()!=1 or area_actor.pp_primary!=11 or area_fixture.enemy_actions[0].get("party_hits",[]).size()!=2:failures.append("area single cast and PP")
	checks+=1
	var area_ids:Dictionary={}
	for result in area_fixture.enemy_actions[0].get("party_hits",[]):area_ids[result.uid]=true
	if area_ids.size()!=2 or not area_ids.has(1000) or not area_ids.has(1001):failures.append("area distinct impact metadata")
	checks+=1
	area_fixture.allies[0].hp=0
	if area_fixture.enemy_area_allies(area_actor.pos,area_tiles).size()!=1:failures.append("area exclude defeated ally")
	checks+=1
	area_fixture.cells.erase(Vector2i(3,5))
	if not area_fixture.enemy_area_allies(area_actor.pos,area_tiles).is_empty():failures.append("area exclude occluded ally")
	area_fixture.cells[Vector2i(3,5)]=true
	checks+=1
	var remaining_ally_hp:int=int(area_fixture.allies[1].hp)
	var single_hits:Array[Dictionary]=area_fixture.enemy_apply_area_damage(area_actor,area_actor.pos,area_tiles,"line",area_fixture.signature_skill(area_actor),false)
	if not single_hits.is_empty() or int(area_fixture.allies[1].hp)!=remaining_ally_hp:failures.append("area preserve single target move")
	checks+=1
	area_actor["ecology_search_enabled"]=false
	if area_fixture.enemy_has_party_area_attack(area_actor) or not area_fixture.enemy_apply_area_damage(area_actor,area_actor.pos,area_tiles,"radius",area_fixture.signature_skill(area_actor),false).is_empty():failures.append("area preserve legacy actor")
	checks+=1
	print("KINDRIA_AREA_TACTICS selection=2 damage=1 action=1 impacts=1 gates=4")
	# Learned single-target attacks prioritize an exposed vulnerable companion.
	var priority_fixture=Rules.new()
	for y in range(1,9):
		for x in range(1,9):priority_fixture.cells[Vector2i(x,y)]=true
	priority_fixture.player=Vector2i(7,7)
	var priority_actor:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"eelstrix","signature":"Static Lash","ecology_role":"scout","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	priority_fixture.enemies.append(priority_actor)
	priority_fixture.allies.append({"uid":1000,"pos":Vector2i(3,2),"hp":20,"max_hp":20,"species":"rootgnawer"})
	priority_fixture.allies.append({"uid":1001,"pos":Vector2i(5,3),"hp":2,"max_hp":20,"species":"reef_pup"})
	var priority_skill:Array=priority_fixture.signature_skill(priority_actor)
	var resistant:Dictionary=priority_fixture.enemy_party_damage_estimate(priority_actor,priority_fixture.allies[0],priority_skill,false)
	var vulnerable:Dictionary=priority_fixture.enemy_party_damage_estimate(priority_actor,priority_fixture.allies[1],priority_skill,false)
	if float(vulnerable.effectiveness)<=float(resistant.effectiveness) or int(vulnerable.damage)<=int(resistant.damage):failures.append("priority elemental damage estimate")
	checks+=1
	var priority_plan:Dictionary=priority_fixture.enemy_party_attack_plan(priority_actor)
	if priority_plan.get("targets",[])!=[1] or priority_actor.pp_primary!=12 or int(priority_fixture.allies[1].hp)!=2:failures.append("priority vulnerable selection purity")
	checks+=1
	priority_fixture.cells.erase(Vector2i(4,3))
	var blocked_plan:Dictionary=priority_fixture.enemy_party_attack_plan(priority_actor)
	if 1 in blocked_plan.get("targets",[]):failures.append("priority hidden target excluded")
	priority_fixture.cells[Vector2i(4,3)]=true
	checks+=1
	priority_actor["pp_primary"]=0
	if not priority_fixture.enemy_party_attack_plan(priority_actor).is_empty():failures.append("priority exhausted kit")
	priority_actor["pp_primary"]=12
	checks+=1
	priority_fixture.enemy_turn_actions()
	if priority_actor.pp_primary!=11 or int(priority_fixture.allies[1].hp)!=0 or int(priority_fixture.allies[0].hp)!=20 or priority_fixture.enemy_actions.size()!=1:failures.append("priority learned actual cast")
	checks+=1
	if not priority_fixture.enemy_actions.is_empty():
		var impact:Array=priority_fixture.enemy_actions[0].get("party_hits",[])
		if impact.size()!=1 or int(impact[0].get("uid",-1))!=1001:failures.append("priority exact target metadata")
	else:failures.append("priority missing cast")
	checks+=1
	# Area-only targeting can hit multiple allies without hitting the distant player.
	var party_only=Rules.new()
	for y in range(1,9):
		for x in range(1,9):party_only.cells[Vector2i(x,y)]=true
	party_only.player=Vector2i(7,7)
	var party_actor:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	party_only.enemies.append(party_actor)
	party_only.allies.append({"uid":1000,"pos":Vector2i(3,2),"hp":20,"max_hp":20,"species":"reef_pup"})
	party_only.allies.append({"uid":1001,"pos":Vector2i(4,3),"hp":20,"max_hp":20,"species":"reef_pup"})
	var party_plan_later:Dictionary=party_only.enemy_party_attack_plan(party_actor)
	if party_plan_later.get("targets",[]).size()!=2:failures.append("priority ally-only area selection")
	checks+=1
	var party_player_hp:int=party_only.hp
	party_only.enemy_turn_actions()
	if party_actor.pp_primary!=11 or party_only.hp!=party_player_hp or int(party_only.allies[0].hp)>=20 or int(party_only.allies[1].hp)>=20 or party_only.enemy_actions.size()!=1:failures.append("priority ally-only area execution")
	checks+=1
	party_actor["windup"]=true
	if not party_only.enemy_party_attack_plan(party_actor).is_empty():failures.append("priority preserve telegraphed attack")
	checks+=1
	print("KINDRIA_TARGET_PRIORITY elemental=1 selection=2 gates=3 execution=2 metadata=1")
	# Local coordination uses observed successful hits and legal escape interception.
	var squad_fixture=Rules.new()
	for y in range(1,9):
		for x in range(1,9):squad_fixture.cells[Vector2i(x,y)]=true
	squad_fixture.player=Vector2i(4,4)
	squad_fixture.stairs=Vector2i(8,8)
	squad_fixture.relic=Vector2i(8,7)
	var squad_origin:=Vector2i(5,6)
	var squad_actor:Dictionary={"uid":0,"pos":squad_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var squad_partner:Dictionary={"uid":1,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12}
	squad_fixture.enemies.append(squad_actor);squad_fixture.enemies.append(squad_partner)
	squad_fixture.turns=10
	squad_fixture.enemy_record_squad_focus(squad_partner,-1,0)
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)!=0.0:failures.append("squad miss does not signal")
	checks+=1
	squad_fixture.enemy_record_squad_focus(squad_partner,-1,3)
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)<=0.0:failures.append("squad observed focus")
	checks+=1
	squad_fixture.turns=13
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)!=0.0:failures.append("squad focus expiry")
	squad_fixture.turns=10
	checks+=1
	squad_fixture.allies.append({"uid":1000,"pos":Vector2i(6,4),"hp":20,"max_hp":20,"species":"reef_pup"})
	squad_fixture.enemy_record_squad_focus(squad_partner,1000,2)
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,1000,Vector2i(6,4))<=0.0 or squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)!=0.0:failures.append("squad target identity")
	checks+=1
	squad_fixture.allies[0].hp=0
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,1000,Vector2i(6,4))!=0.0:failures.append("squad no focus on defeated target")
	squad_fixture.allies.clear()
	checks+=1
	squad_fixture.enemy_record_squad_focus(squad_partner,-1,3)
	squad_partner["sleep_turns"]=2
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)!=0.0 or squad_fixture.enemy_squad_intercept_step(squad_actor,squad_fixture.player)!=squad_origin:failures.append("squad incapacitated partner")
	squad_partner.erase("sleep_turns")
	checks+=1
	var squad_step:Vector2i=squad_fixture.enemy_squad_intercept_step(squad_actor,squad_fixture.player)
	if squad_step==squad_origin or squad_fixture.distance(squad_origin,squad_step)!=1 or squad_actor.pos!=squad_origin or squad_actor.pp_primary!=0:failures.append("squad interception purity and bounded step")
	checks+=1
	squad_fixture.traps[squad_step]="snare"
	if squad_fixture.enemy_squad_intercept_step(squad_actor,squad_fixture.player)==squad_step:failures.append("squad avoid trapped route")
	squad_fixture.traps.clear()
	checks+=1
	squad_actor["stuck_turns"]=2
	if squad_fixture.enemy_squad_intercept_step(squad_actor,squad_fixture.player)!=squad_origin:failures.append("squad rooted actor")
	squad_actor.erase("stuck_turns")
	checks+=1
	squad_fixture.cells.erase(Vector2i(4,5))
	if squad_fixture.enemy_squad_focus_bonus(squad_actor,-1,squad_fixture.player)!=0.0 or squad_fixture.enemy_squad_intercept_step(squad_actor,squad_fixture.player)!=squad_origin:failures.append("squad no hidden player coordination")
	squad_fixture.cells[Vector2i(4,5)]=true
	checks+=1
	squad_fixture.enemy_turn_actions()
	var squad_actions:int=0
	for action in squad_fixture.enemy_actions:
		if int(action.get("uid",-1))==0:
			squad_actions+=1
			if action.get("phase","")!="move":failures.append("squad intercept no extra attack")
	if squad_actions!=1 or squad_actor.pos==squad_origin or squad_fixture.distance(squad_actor.pos,squad_origin)!=1:failures.append("squad actual interception turn")
	checks+=1
	print("KINDRIA_SQUAD_TACTICS focus=5 gates=3 movement=3")
	# Adaptive retreat recognition uses witnessed voluntary steps, not forced motion.
	var adaptive_fixture=Rules.new()
	adaptive_fixture.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(1,9):
		for x in range(1,9):adaptive_fixture.cells[Vector2i(x,y)]=true
	adaptive_fixture.stairs=Vector2i(8,8)
	adaptive_fixture.relic=Vector2i(8,7)
	var adaptive_actor:Dictionary={"uid":0,"pos":Vector2i(6,2),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var adaptive_partner:Dictionary={"uid":1,"pos":Vector2i(3,2),"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	adaptive_fixture.enemies.append(adaptive_actor);adaptive_fixture.enemies.append(adaptive_partner)
	adaptive_fixture.turns=20
	adaptive_fixture.player=Vector2i(3,3)
	adaptive_fixture.enemy_observe_movement(adaptive_actor,adaptive_fixture.player)
	adaptive_fixture.adaptive_walk_from=Vector2i(3,3);adaptive_fixture.adaptive_walk_to=Vector2i(4,3);adaptive_fixture.adaptive_walk_turn=20
	adaptive_fixture.player=Vector2i(4,3);adaptive_fixture.turns=21
	adaptive_fixture.enemy_observe_movement(adaptive_actor,adaptive_fixture.player)
	if adaptive_actor.get("adaptive_streak",0)!=1 or adaptive_fixture.enemy_retreat_prediction(adaptive_actor,adaptive_fixture.player)!=adaptive_fixture.player:failures.append("adaptive common requires repeat")
	checks+=1
	adaptive_actor["kind"]=2
	if adaptive_fixture.enemy_retreat_prediction(adaptive_actor,adaptive_fixture.player)!=Vector2i(5,3):failures.append("adaptive elite earlier recognition")
	adaptive_actor["kind"]=0
	checks+=1
	adaptive_fixture.adaptive_walk_from=Vector2i(4,3);adaptive_fixture.adaptive_walk_to=Vector2i(5,3);adaptive_fixture.adaptive_walk_turn=21
	adaptive_fixture.player=Vector2i(5,3);adaptive_fixture.turns=22
	adaptive_fixture.enemy_observe_movement(adaptive_actor,adaptive_fixture.player)
	if adaptive_fixture.enemy_retreat_prediction(adaptive_actor,adaptive_fixture.player)!=Vector2i(6,3) or adaptive_fixture.enemy_adaptive_intercept_step(adaptive_actor,adaptive_fixture.player)!=Vector2i(6,3):failures.append("adaptive observed flank intercept")
	checks+=1
	adaptive_fixture.traps[Vector2i(6,3)]="snare"
	if adaptive_fixture.enemy_adaptive_intercept_step(adaptive_actor,adaptive_fixture.player)!=adaptive_actor.pos:failures.append("adaptive hazard gate")
	adaptive_fixture.traps.clear()
	checks+=1
	adaptive_actor["kind"]=3
	if adaptive_fixture.enemy_retreat_prediction(adaptive_actor,adaptive_fixture.player)!=adaptive_fixture.player:failures.append("adaptive guardian exclusion")
	adaptive_actor["kind"]=0
	checks+=1
	adaptive_actor["windup"]=true
	if adaptive_fixture.enemy_adaptive_intercept_step(adaptive_actor,adaptive_fixture.player)!=adaptive_actor.pos:failures.append("adaptive preserve telegraph")
	adaptive_actor.erase("windup")
	checks+=1
	adaptive_fixture.turns=23;adaptive_fixture.player=Vector2i(6,3)
	adaptive_fixture.enemy_observe_movement(adaptive_actor,adaptive_fixture.player)
	if adaptive_actor.get("adaptive_streak",0)!=0:failures.append("adaptive forced displacement clears streak")
	checks+=1
	adaptive_fixture.cells.erase(Vector2i(6,3))
	adaptive_fixture.turns=24
	adaptive_fixture.enemy_observe_movement(adaptive_actor,adaptive_fixture.player)
	if adaptive_actor.has("adaptive_seen_turn"):failures.append("adaptive occlusion forgets observation")
	adaptive_fixture.cells[Vector2i(6,3)]=true
	checks+=1
	# Replay a witnessed two-step retreat through the real enemy turn path.
	adaptive_actor["adaptive_seen"]=Vector2i(4,3);adaptive_actor["adaptive_seen_turn"]=21
	adaptive_actor["adaptive_heading"]=Vector2i.RIGHT;adaptive_actor["adaptive_streak"]=1
	adaptive_fixture.turns=21;adaptive_fixture.player=Vector2i(5,3)
	adaptive_fixture.adaptive_walk_from=Vector2i(4,3);adaptive_fixture.adaptive_walk_to=Vector2i(5,3);adaptive_fixture.adaptive_walk_turn=21
	adaptive_fixture.enemy_turn_actions()
	var adaptive_moves:int=0
	for action in adaptive_fixture.enemy_actions:
		if int(action.get("uid",-1))==0:
			adaptive_moves+=1
			if action.get("phase","")!="move":failures.append("adaptive no bonus attack")
	if adaptive_actor.pos!=Vector2i(6,3) or adaptive_moves!=1:failures.append("adaptive real interception")
	checks+=1
	var defensive_skill:Array=adaptive_fixture.signature_skill(adaptive_actor)
	var neutral_score:float=adaptive_fixture.enemy_attack_score(adaptive_actor,defensive_skill,false)
	adaptive_fixture.player_stages={"defense":-2,"sp_defense":-2}
	if adaptive_fixture.enemy_attack_score(adaptive_actor,defensive_skill,false)<=neutral_score:failures.append("adaptive exploit defense debuff")
	checks+=1
	adaptive_fixture.shield_kind="protect";adaptive_fixture.shield_turns=2
	if adaptive_fixture.enemy_attack_score(adaptive_actor,defensive_skill,false)!=0.0:failures.append("adaptive active protection score")
	checks+=1
	print("KINDRIA_ADAPTIVE_TACTICS observation=3 gates=4 movement=2 scoring=2")
	# House tactical roles and placement preserve the encounter's original budget.
	var house_tactics=Rules.new()
	for y in range(1,10):
		for x in range(1,10):house_tactics.cells[Vector2i(x,y)]=true
	house_tactics.rooms.append(Rect2i(2,2,7,7))
	house_tactics.player=Vector2i(5,5);house_tactics.stairs=Vector2i(9,9);house_tactics.relic=Vector2i(9,8)
	house_tactics.monster_house_room=0;house_tactics.monster_house_profile=3
	house_tactics.floor_number=3;house_tactics.guardian_defeated=true
	var house_guard:Dictionary={"pos":Vector2i(4,7),"hp":30,"kind":1,"species":"mossmite","house_tactical":true,"house_role":"guard","monster_house":true,"monster_house_spawn_serial":1,"ecology_search_enabled":true}
	var house_ranged:Dictionary={"pos":Vector2i(5,7),"hp":30,"kind":1,"species":"leafwisp","house_tactical":true,"house_role":"ranged","monster_house":true,"monster_house_spawn_serial":1,"ecology_search_enabled":true}
	if house_tactics.house_tactical_role(house_guard)!="guard" or house_tactics.house_tactical_role(house_ranged)!="ranged" or house_tactics.house_tactical_role({"species":"sporeling","kind":1})!="controller" or house_tactics.house_tactical_role({"species":"reef_pup","kind":0})!="vanguard":failures.append("house tactical role mapping")
	checks+=1
	var house_spots:Array[Vector2i]=[Vector2i(5,6),Vector2i(5,8),Vector2i(8,5)]
	house_tactics.traps[Vector2i(5,8)]="snare"
	if house_tactics.house_spawn_tile(house_ranged,house_spots,house_tactics.rooms[0])!=Vector2i(8,5) or house_spots.size()!=3:failures.append("house tactical safe spawn selection")
	house_tactics.traps.clear()
	checks+=1
	if not house_tactics.trigger_monster_house() or house_tactics.monster_house_remaining()!=house_tactics.monster_house_spawn_count or house_tactics.monster_house_spawn_count>Rules.MONSTER_HOUSE_CAP:failures.append("house tactical actual spawn budget")
	checks+=1
	var house_seen_tiles:Dictionary={}
	for actor in house_tactics.enemies:
		if not bool(actor.get("house_tactical",false)) or not bool(actor.get("ecology_search_enabled",false)) or not actor.get("house_role","") in ["guard","ranged","controller","vanguard"] or house_seen_tiles.has(actor.pos):failures.append("house tactical spawn metadata")
		house_seen_tiles[actor.pos]=true
	checks+=1
	if not house_tactics.stairs_available() or house_tactics.trigger_monster_house():failures.append("house tactical stair freedom and one trigger")
	checks+=1
	house_tactics.enemies.clear()
	house_tactics.enemies.append(house_guard);house_tactics.enemies.append(house_ranged)
	house_tactics.player=Vector2i(5,5)
	house_ranged.pos=Vector2i(5,8);house_guard.pos=Vector2i(4,7)
	var guard_step:Vector2i=house_tactics.house_formation_step(house_guard,house_tactics.player)
	if guard_step==Vector2i(5,7) or house_guard.pos!=Vector2i(4,7):failures.append("house tactical guard avoids ranged lane")
	checks+=1
	house_ranged.pos=Vector2i(4,8);house_guard.pos=Vector2i(3,7)
	if house_tactics.house_formation_step(house_guard,house_tactics.player)!=Vector2i(4,7):failures.append("house tactical guard screening step")
	checks+=1
	house_guard["stuck_turns"]=2
	if house_tactics.house_formation_step(house_guard,house_tactics.player)!=house_guard.pos:failures.append("house tactical rooted guard")
	house_guard.erase("stuck_turns")
	checks+=1
	house_guard["ecology_role"]="hunter"
	house_tactics.turns=20
	house_guard["last_seen_player"]=Vector2i(5,5);house_guard["last_seen_until"]=21
	house_tactics.cells.erase(Vector2i(4,7));house_tactics.cells.erase(Vector2i(3,6))
	if house_tactics.enemy_pursuit_target(house_guard,Vector2i(5,5))!=Vector2i(5,5):failures.append("house tactical last known target")
	house_tactics.turns=22
	if house_tactics.enemy_pursuit_target(house_guard,Vector2i(5,5))==Vector2i(5,5):failures.append("house tactical memory expires behind wall")
	checks+=2
	print("KINDRIA_HOUSE_TACTICS roles=1 spawn=3 stairs=1 formation=3 memory=2")
	# Diagonal screening becomes available only when no cardinal post works.
	var house8=Rules.new()
	for h8_y in range(1,10):
		for h8_x in range(1,10):house8.cells[Vector2i(h8_x,h8_y)]=true
	house8.player=Vector2i(5,5);house8.stairs=Vector2i(9,9);house8.relic=Vector2i(9,8);house8.hp=30
	var h8_guard:Dictionary={"uid":880,"pos":Vector2i(3,7),"hp":30,"kind":1,"species":"mossmite","house_tactical":true,"house_role":"guard","monster_house":true,"monster_house_spawn_serial":1,"ecology_search_enabled":true}
	var h8_ranged:Dictionary={"uid":881,"pos":Vector2i(4,7),"hp":30,"kind":1,"species":"leafwisp","house_tactical":true,"house_role":"ranged","monster_house":true,"monster_house_spawn_serial":1,"ecology_search_enabled":true,"pp_primary":12}
	house8.enemies.append(h8_guard);house8.enemies.append(h8_ranged)
	var h8_rng:int=house8.rng.state
	if house8.house_formation_step(h8_guard,house8.player)!=Vector2i(4,6):failures.append("house diagonal guard screening")
	checks+=1
	house8.ai_legacy_cardinal_replay=true
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house diagonal legacy isolation")
	checks+=1
	house8.ai_legacy_cardinal_replay=false
	house8.traps[Vector2i(4,6)]="snare"
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house diagonal trap rejection")
	checks+=1
	house8.traps.clear();house8.cells.erase(Vector2i(3,6))
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house diagonal strict corner")
	checks+=1
	house8.cells[Vector2i(3,6)]=true;h8_ranged["windup"]=true;h8_ranged["aim"]=Vector2i.UP
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house guard protects announced shot")
	checks+=1
	h8_ranged.erase("windup");h8_ranged.erase("aim");h8_ranged["monster_house_spawn_serial"]=2
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house guard encounter isolation")
	checks+=1
	h8_ranged["monster_house_spawn_serial"]=1;h8_ranged.hp=0
	if house8.house_formation_step(h8_guard,house8.player)!=h8_guard.pos:failures.append("house guard defeated peer")
	checks+=1
	h8_ranged.hp=30
	if house8.house_formation_step(h8_guard,house8.player)!=Vector2i(4,6):failures.append("house guard refreshed peer")
	checks+=1
	if house8.rng.state!=h8_rng or h8_guard.pos!=Vector2i(3,7) or not house8.enemy_actions.is_empty():failures.append("house diagonal planner purity")
	checks+=1
	# The ranged actor can step back along its own firing line: its old
	# position is vacant in the projected board, not a phantom blocker.
	house8.enemies.clear();house8.enemies.append(h8_ranged)
	h8_ranged.pos=Vector2i(4,4);house8.player=Vector2i(6,4)
	if house8.house_formation_step(h8_ranged,house8.player)!=Vector2i(3,4):failures.append("house ranged projected retreat shot")
	checks+=1
	print("KINDRIA_HOUSE_OCTANT_FORMATION checks=10")
	# Guardian tactics change decisions, not the original combat action budget.
	var boss_fixture=Rules.new()
	for y in range(1,10):
		for x in range(1,10):boss_fixture.cells[Vector2i(x,y)]=true
	boss_fixture.player=Vector2i(5,3);boss_fixture.stairs=Vector2i(9,9);boss_fixture.relic=Vector2i(3,3)
	var boss_actor:Dictionary={"uid":99,"pos":Vector2i(3,3),"hp":30,"max_hp":30,"kind":3,"species":"abyss_colossus","name":"Abyss Colossus","pp_primary":0,"pp_secondary":0}
	boss_fixture.boss_initialize(boss_actor)
	boss_fixture.enemies.append(boss_actor)
	if boss_fixture.boss_combat_phase(boss_actor)!=0 or boss_actor.get("control_move","")!="eos_284" or int(boss_actor.get("pp_control",0))<=0:failures.append("boss initial phase and learned control")
	checks+=1
	boss_actor.hp=20
	boss_fixture.boss_observe_phase(boss_actor)
	if boss_actor.boss_phase!=1 or boss_fixture.boss_attack_preference(boss_actor,true)!=0.0:failures.append("boss pressure phase")
	checks+=1
	boss_actor.hp=10
	boss_fixture.boss_observe_phase(boss_actor)
	if boss_actor.boss_phase!=2 or boss_fixture.boss_attack_preference(boss_actor,true)<=0.0 or boss_actor.hp!=10 or boss_actor.max_hp!=30:failures.append("boss last stand no stat inflation")
	checks+=1
	if boss_fixture.boss_tactical_style({"species":"fungal_monarch"})!="zone" or boss_fixture.boss_tactical_style({"species":"tidal_sovereign"})!="crossfire" or boss_fixture.boss_tactical_style({"species":"celestial_guardian"})!="sentinel":failures.append("boss distinct styles")
	checks+=1
	var boss_step:Vector2i=boss_fixture.boss_reposition_step(boss_actor,boss_fixture.player)
	if boss_step!=Vector2i(4,3) or boss_actor.pos!=Vector2i(3,3):failures.append("boss legal movement purity")
	checks+=1
	boss_fixture.traps[boss_step]="snare"
	if boss_fixture.boss_reposition_step(boss_actor,boss_fixture.player)==boss_step:failures.append("boss avoids trap")
	boss_fixture.traps.clear()
	checks+=1
	boss_actor["windup"]=true
	if boss_fixture.boss_reposition_step(boss_actor,boss_fixture.player)!=boss_actor.pos:failures.append("boss telegraph not redirected")
	boss_actor.erase("windup")
	checks+=1
	boss_actor["stuck_turns"]=2
	if boss_fixture.boss_reposition_step(boss_actor,boss_fixture.player)!=boss_actor.pos:failures.append("boss rooted movement gate")
	boss_actor.erase("stuck_turns")
	checks+=1
	boss_actor["pp_control"]=0
	boss_fixture.enemy_turn_actions()
	if boss_actor.pos!=boss_step or boss_fixture.enemy_actions.size()!=1 or boss_fixture.enemy_actions[0].get("phase","")!="move":failures.append("boss real turn single movement")
	checks+=1
	boss_actor.pos=Vector2i(7,3);boss_fixture.player=Vector2i(9,3)
	if boss_fixture.boss_reposition_step(boss_actor,boss_fixture.player)==Vector2i(8,3):failures.append("boss home leash")
	checks+=1
	print("KINDRIA_BOSS_TACTICS phases=3 styles=1 movement=6")
	# V26.64: regression fixtures and a mixed-actor simulation.
	var stability=Rules.new()
	for y in range(1,10):
		for x in range(1,10):stability.cells[Vector2i(x,y)]=true
	stability.player=Vector2i(5,5)
	var stability_actor:Dictionary={"uid":0,"pos":Vector2i(3,5),"hp":20,"max_hp":20,"kind":0,"species":"bramble_pup","ecology_search_enabled":true,"ecology_role":"hunter","cooldown":3,"alt_cooldown":2,"support_cooldown":1,"control_cooldown":4}
	stability.enemies.append(stability_actor)
	stability.allies.append({"uid":1000,"pos":Vector2i(4,5),"hp":20,"max_hp":20})
	stability.apply_signature_effect(0,stability.signature_skill(stability_actor))
	if stability_actor.pos!=Vector2i(3,5):failures.append("stability pounce cannot overlap ally")
	checks+=1
	stability_actor["sleep_turns"]=2
	stability.enemy_turn_actions()
	if stability_actor.cooldown!=2 or stability_actor.alt_cooldown!=1 or stability_actor.support_cooldown!=0 or stability_actor.control_cooldown!=3 or not stability.enemy_actions.is_empty():failures.append("stability asleep cooldown ticking")
	checks+=1
	stability.player_boons={"hostile_sleep":3,"hostile_drowse":2,"hostile_paralysis":4,"hostile_control_recovery":8}
	stability.player_slow_turns=4
	if not stability.apply_player_boon({"boon_kind":"cure"}) or stability.boon_active("hostile_sleep") or stability.boon_active("hostile_drowse") or stability.boon_active("hostile_paralysis") or stability.player_slow_turns!=0 or not stability.boon_active("hostile_control_recovery"):failures.append("stability cure and recovery preservation")
	checks+=1
	stability.player_boons={"hostile_drowse":1}
	stability.shield_kind="safeguard";stability.shield_turns=2
	stability.tick_player_boons()
	if stability.boon_active("hostile_sleep"):failures.append("stability delayed sleep safeguard")
	checks+=1
	var stability_turns:int=0
	for sample in range(32):
		var arena=Rules.new()
		arena.rng.seed=21000+sample
		arena.monster_house_rng.seed=32000+sample
		for y in range(1,10):
			for x in range(1,10):arena.cells[Vector2i(x,y)]=true
		arena.rooms.append(Rect2i(1,1,9,9))
		arena.player=Vector2i(5,5);arena.stairs=Vector2i(9,9);arena.relic=Vector2i(9,8)
		arena.hp=10000;arena.max_hp=10000
		arena.region=sample%3;arena.floor_number=3;arena.tier=sample%3
		arena.monster_house_room=0;arena.monster_house_profile=sample%6
		arena.trigger_monster_house()
		for tick in range(16):
			if arena.finished:break
			arena.enemy_turn()
			stability_turns+=1
			var occupied_stability:Dictionary={arena.player:true}
			for actor in arena.enemies:
				if int(actor.hp)<=0:continue
				if not arena.cells.has(actor.pos) or occupied_stability.has(actor.pos):failures.append("stability occupied or invalid actor tile %d:%d"%[sample,tick])
				occupied_stability[actor.pos]=true
				for slot in ["primary","secondary","support","control"]:
					if arena.enemy_move_pp(actor,slot)<0:failures.append("stability negative PP")
				for key in ["cooldown","alt_cooldown","support_cooldown","control_cooldown"]:
					if int(actor.get(key,0))<0:failures.append("stability negative cooldown")
			var action_uids:Dictionary={}
			for action in arena.enemy_actions:
				var uid:int=int(action.get("uid",-1))
				if action_uids.has(uid):failures.append("stability duplicate actor action %d:%d"%[sample,tick])
				action_uids[uid]=true
				if action.get("phase","")=="move" and (action.get("from")==action.get("to") or not arena.cells.has(action.get("to"))):failures.append("stability invalid movement event")
			checks+=1
	print("KINDRIA_AI_STABILITY turns=",stability_turns," scenarios=32")
	checks+=ai_cache_regressions(failures)
	checks+=ai_path_regressions(failures)
	# Local lane yielding must open a real learned attack rather than wander.
	var crowd=Rules.new()
	crowd.ai_legacy_cardinal_replay=true # Archived cardinal lane yielding.
	for y in range(1,8):
		for x in range(1,8):crowd.cells[Vector2i(x,y)]=true
	crowd.player=Vector2i(5,3);crowd.stairs=Vector2i(7,7);crowd.relic=Vector2i(7,6)
	var crowd_front:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":20,"max_hp":20,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"hunter","pp_primary":0,"pp_secondary":0}
	var crowd_rear:Dictionary={"uid":1,"pos":Vector2i(2,3),"hp":20,"max_hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"ecology_role":"hunter","pp_primary":12,"pp_secondary":0}
	crowd.enemies.append(crowd_front);crowd.enemies.append(crowd_rear)
	crowd.traps[Vector2i(3,4)]="snare"
	# Congested lane yielding must preserve the original first step as
	# creatures move, die, sleep, or reserve a firing lane.
	var cy50_fast:Dictionary={"peer_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var cy50_ref:Dictionary={"peer_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var cy50_peer:Dictionary={"uid":90,"pos":Vector2i(1,2),"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"aim":Vector2i.RIGHT}
	var cy50_ally:Dictionary={"uid":1090,"pos":Vector2i(4,2),"hp":20}
	crowd.enemies.append(cy50_peer);crowd.allies.append(cy50_ally)
	var cy50_cases:int=0
	var cy50_winners:int=0
	var cy50_rng:int=crowd.rng.state
	for cy50_mode in [true,false]:
		crowd.ai_legacy_cardinal_replay=cy50_mode
		for cy50_pos in [Vector2i(1,2),Vector2i(4,2),Vector2i(2,4)]:
			cy50_peer.pos=cy50_pos
			for cy50_state in range(4):
				cy50_peer["windup"]=cy50_state==0
				cy50_peer["sleep_turns"]=2 if cy50_state==1 else 0
				cy50_peer.hp=0 if cy50_state==2 else 20
				cy50_ally.hp=0 if cy50_state>=2 else 20
				for cy50_trap in [Vector2i.ZERO,Vector2i(3,2),Vector2i(4,2)]:
					if cy50_trap!=Vector2i.ZERO:crowd.player_traps[cy50_trap]="snare"
					var cy50_result:Vector2i=crowd.enemy_crowd_yield_step(crowd_front,crowd.player,true,cy50_fast)
					var cy50_expected:Vector2i=crowd.enemy_crowd_yield_step(crowd_front,crowd.player,false,cy50_ref)
					if cy50_result!=cy50_expected:failures.append("crowd roster exact first step parity")
					if cy50_result!=crowd_front.pos:cy50_winners+=1
					crowd.player_traps.erase(cy50_trap)
					cy50_cases+=1;checks+=1
	if int(cy50_fast.peer_checks)>=int(cy50_ref.peer_checks) or int(cy50_fast.occupancy_scans)!=0 or int(cy50_fast.occupancy_reads)!=int(cy50_ref.occupancy_scans) or cy50_winners<=0:failures.append("crowd roster work coverage")
	checks+=1
	if crowd.rng.state!=cy50_rng or crowd_front.pos!=Vector2i(3,3) or crowd_rear.pp_primary!=12 or not crowd.enemy_actions.is_empty():failures.append("crowd roster purity")
	checks+=1
	crowd.enemies.pop_back();crowd.allies.pop_back();crowd.ai_legacy_cardinal_replay=true
	print("KINDRIA_CROWD_ROSTER cases=%d winners=%d peer_fast=%d peer_ref=%d scans_fast=%d scans_ref=%d"%[cy50_cases,cy50_winners,int(cy50_fast.peer_checks),int(cy50_ref.peer_checks),int(cy50_fast.occupancy_scans),int(cy50_ref.occupancy_scans)])
	var crowd_step:Vector2i=crowd.enemy_crowd_yield_step(crowd_front,crowd.player)
	if crowd_step!=Vector2i(3,2) or crowd_front.pos!=Vector2i(3,3) or crowd_rear.pp_primary!=12:failures.append("crowd safe lane yield purity")
	checks+=1
	crowd_rear["pp_primary"]=0
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd depleted rear kit")
	crowd_rear["pp_primary"]=12
	checks+=1
	crowd_rear["sleep_turns"]=2
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd sleeping partner")
	crowd_rear.erase("sleep_turns")
	checks+=1
	crowd.enemy_phase_spent[1]=true
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd rejects spent rear actor")
	crowd.enemy_phase_spent.clear()
	checks+=1
	crowd_rear["whiffer_turns"]=3
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd rejects inaccurate rear actor")
	crowd_rear.erase("whiffer_turns")
	checks+=1
	crowd_rear["slow_turns"]=2
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd rejects skipped slow phase")
	crowd_rear["slow_turns"]=3
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_step:failures.append("crowd allows executable slow phase")
	crowd_rear.erase("slow_turns")
	checks+=1
	for hidden_phase in ["underground","airborne","vanish"]:
		crowd.charge_phase=hidden_phase
		if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd rejects hidden target "+hidden_phase)
	crowd.charge_phase=""
	checks+=1
	crowd_front["stuck_turns"]=2
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd rooted front")
	crowd_front.erase("stuck_turns")
	checks+=1
	crowd.enemies.append({"uid":2,"pos":Vector2i(4,3),"hp":20,"kind":0})
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd second obstruction")
	crowd.enemies.pop_back()
	checks+=1
	crowd.player_traps[Vector2i(3,2)]="snare"
	if crowd.enemy_crowd_yield_step(crowd_front,crowd.player)!=crowd_front.pos:failures.append("crowd no safe pocket")
	crowd.player_traps.clear()
	checks+=1
	crowd.enemy_turn_actions()
	var crowd_front_actions:int=0
	var crowd_rear_attacks:int=0
	for action in crowd.enemy_actions:
		if int(action.get("uid",-1))==0:
			crowd_front_actions+=1
			if action.get("phase","")!="move":failures.append("crowd yield grants no attack")
		if int(action.get("uid",-1))==1 and action.get("phase","")=="attack":crowd_rear_attacks+=1
	if crowd_front.pos!=crowd_step or crowd_front_actions!=1 or crowd_rear_attacks!=1 or crowd_rear.pp_primary!=11:failures.append("crowd actual lane handoff")
	checks+=1
	crowd.turns+=1
	crowd_rear["cooldown"]=1
	if crowd.enemy_crowd_hold(crowd_front,Vector2i(3,3),crowd.player):failures.append("crowd releases unavailable firing lane")
	checks+=1
	crowd_rear["cooldown"]=0
	if not crowd.enemy_crowd_hold(crowd_front,Vector2i(3,3),crowd.player):failures.append("crowd one-turn anti-reversal")
	if crowd.enemy_crowd_hold(crowd_front,Vector2i(3,3),Vector2i(6,3)):failures.append("crowd changed target breaks hold")
	checks+=2
	crowd.turns+=1
	if crowd.enemy_crowd_hold(crowd_front,Vector2i(3,3),crowd.player):failures.append("crowd hold expiry")
	checks+=1
	print("KINDRIA_CROWD_NAVIGATION checks=15")
	# Diagonal line handoffs must open the actual ray, not just its Manhattan projection.
	for cy_diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var cy_dir:Vector2i=cy_diag
		var cy8=Rules.new()
		for cy_y in range(1,12):
			for cy_x in range(1,12):cy8.cells[Vector2i(cy_x,cy_y)]=true
		cy8.player=Vector2i(6,6);cy8.stairs=Vector2i(11,11);cy8.relic=Vector2i(11,10);cy8.hp=100;cy8.max_hp=100;cy8.turns=20
		var cy_origin:Vector2i=cy8.player+cy_dir*2
		var cy_lateral:=Vector2i(-cy_dir.y,cy_dir.x)
		var cy_post:Vector2i=cy_origin+cy_lateral
		var cy_front:Dictionary={"uid":890,"pos":cy_origin,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"hunter","pp_primary":0,"pp_secondary":0}
		var cy_rear:Dictionary={"uid":891,"pos":cy_origin+cy_dir,"hp":30,"max_hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"ecology_role":"hunter","pp_primary":12,"pp_secondary":0}
		cy8.enemies.append(cy_front);cy8.enemies.append(cy_rear)
		for cy_d in Rules.DIR8:
			if cy_d!=cy_lateral:cy8.player_traps[cy_origin+cy_d]="snare"
		var cy_rng:int=cy8.rng.state
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_post:failures.append("octant crowd opens diagonal ray "+str(cy_dir))
		checks+=1
		if cy_front.pos!=cy_origin or cy_rear.pp_primary!=12 or cy8.rng.state!=cy_rng or not cy8.enemy_actions.is_empty():failures.append("octant crowd purity "+str(cy_dir))
		checks+=1
		cy8.enemy_phase_spent[891]=true
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_origin:failures.append("octant crowd spent rear "+str(cy_dir))
		cy8.enemy_phase_spent.clear()
		checks+=1
		cy_rear.pp_primary=0
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_origin:failures.append("octant crowd depleted kit "+str(cy_dir))
		cy_rear.pp_primary=12
		checks+=1
		var cy_corner:Vector2i=cy_origin+Vector2i(cy_lateral.x,0)
		cy8.cells.erase(cy_corner)
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_origin:failures.append("octant crowd strict corner "+str(cy_dir))
		cy8.cells[cy_corner]=true
		checks+=1
		cy8.enemies.append({"uid":892,"pos":cy8.player+cy_dir,"hp":30,"kind":0})
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_origin:failures.append("octant crowd second blockage "+str(cy_dir))
		cy8.enemies.pop_back()
		checks+=1
		cy8.player_traps[cy_post]="snare"
		if cy8.enemy_crowd_yield_step(cy_front,cy8.player)!=cy_origin:failures.append("octant crowd trapped pocket "+str(cy_dir))
		cy8.player_traps.erase(cy_post)
		checks+=1
		cy_front.pos=cy_post
		cy_front["crowd_previous"]=cy_origin;cy_front["crowd_turn"]=20;cy_front["crowd_target"]=cy8.player;cy_front["crowd_partner"]=cy_rear.pos
		cy8.turns=21
		if not cy8.attack_ray_contains(cy_rear.pos,cy8.player,-cy_dir,3) or not cy8.enemy_crowd_hold(cy_front,cy_origin,cy8.player):failures.append("octant crowd actual ray and hold "+str(cy_dir))
		checks+=1
		cy8.turns=22
		if cy8.enemy_crowd_hold(cy_front,cy_origin,cy8.player):failures.append("octant crowd hold expiry "+str(cy_dir))
		checks+=1
	print("KINDRIA_OCTANT_CROWD checks=36")

	# Idle watch posts are selected from nearby geometry, never a hidden target.
	var ambush=Rules.new()
	ambush.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(2,7):
		for x in range(3,8):ambush.cells[Vector2i(x,y)]=true
	for x in range(1,3):ambush.cells[Vector2i(x,4)]=true
	ambush.rooms.append(Rect2i(3,2,5,5))
	ambush.cells[Vector2i(9,9)]=true
	ambush.cells[Vector2i(9,8)]=true
	ambush.player=Vector2i(9,9);ambush.stairs=Vector2i(10,9);ambush.relic=Vector2i(10,8)
	var ambush_actor:Dictionary={"uid":0,"pos":Vector2i(5,3),"hp":20,"max_hp":20,"kind":0,"species":"rootgnawer","ecology_role":"sentry","ecology_home":Vector2i(5,3),"ecology_search_enabled":true,"ambush_enabled":true,"pp_primary":12,"pp_secondary":0}
	ambush.enemies.append(ambush_actor)
	var ambush_plan:Dictionary=ambush.enemy_ambush_plan(ambush_actor)
	if ambush_plan.is_empty() or ambush_plan.get("gate")!=Vector2i(2,4) or ambush_plan.get("entry")!=Vector2i(3,4) or ambush.distance(ambush_plan.get("post",Vector2i.ZERO),Vector2i(3,4))!=1 or ambush_actor.has("ambush_post"):failures.append("ambush valid melee watch post and pure plan")
	checks+=1
	ambush.player=Vector2i(9,8)
	if ambush.enemy_ambush_plan(ambush_actor)!=ambush_plan:failures.append("ambush hidden target independence")
	checks+=1
	ambush_actor["ambush_enabled"]=false
	if not ambush.enemy_ambush_plan(ambush_actor).is_empty():failures.append("ambush opt-in ecology")
	ambush_actor["ambush_enabled"]=true
	checks+=1
	ambush_actor["stuck_turns"]=2
	if not ambush.enemy_ambush_plan(ambush_actor).is_empty():failures.append("ambush rooted actor")
	ambush_actor.erase("stuck_turns")
	checks+=1
	ambush_actor["windup"]=true
	if not ambush.enemy_ambush_plan(ambush_actor).is_empty():failures.append("ambush charged actor")
	ambush_actor.erase("windup")
	checks+=1
	var ambush_step:Vector2i=ambush_plan.get("step",ambush_actor.pos)
	ambush.traps[ambush_step]="snare"
	if ambush.enemy_ambush_plan(ambush_actor).get("step",Vector2i.ZERO)==ambush_step:failures.append("ambush avoids trapped approach")
	ambush.traps.clear()
	checks+=1
	ambush.enemy_turn_actions()
	if ambush_actor.pos!=ambush_step or ambush_actor.pp_primary!=12 or ambush.enemy_actions.size()!=1 or ambush.enemy_actions[0].get("phase","")!="move":failures.append("ambush actual single action")
	checks+=1
	for tick in range(3):ambush.enemy_turn_actions()
	if ambush_actor.pos!=ambush_plan.get("post") or not ambush_actor.has("ambush_post") or not ambush.enemy_actions.is_empty():failures.append("ambush holds chosen post")
	checks+=1
	ambush.player=Vector2i(3,4)
	if ambush.enemy_pursuit_target(ambush_actor,ambush.player)!=ambush.player or ambush_actor.has("ambush_post"):failures.append("ambush visible target cancels post")
	checks+=1
	ambush.enemy_turn_actions()
	if ambush.enemy_actions.size()!=1 or ambush.enemy_actions[0].get("phase","")!="attack" or ambush_actor.pp_primary!=11:failures.append("ambush normal learned attack after contact")
	checks+=1
	print("KINDRIA_AMBUSH_TACTICS checks=10")

	# Coordination claims depend on visible live peers and expire.
	var ambush_coord=Rules.new()
	ambush_coord.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(2,7):
		for x in range(3,8):ambush_coord.cells[Vector2i(x,y)]=true
	for x in range(1,3):ambush_coord.cells[Vector2i(x,4)]=true
	ambush_coord.rooms.append(Rect2i(3,2,5,5))
	ambush_coord.player=Vector2i(9,9);ambush_coord.cells[ambush_coord.player]=true
	ambush_coord.stairs=Vector2i(10,9);ambush_coord.relic=Vector2i(10,8);ambush_coord.turns=20
	var ac_entry:=Vector2i(3,4)
	var ac_gate:=Vector2i(2,4)
	var ac_actor:Dictionary={"uid":60,"pos":Vector2i(4,4),"hp":20,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"sentry","ambush_enabled":true,"personality_enabled":true,"ecology_home":Vector2i(4,4),"pp_primary":12,"pp_secondary":0}
	var ac_peer:Dictionary={"uid":61,"pos":Vector2i(4,3),"hp":20,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ambush_enabled":true,"ambush_post":Vector2i(3,3),"ambush_entry":ac_entry,"ambush_gate":ac_gate,"ambush_plan_turn":19}
	ambush_coord.enemies.append(ac_actor);ambush_coord.enemies.append(ac_peer)
	if ambush_coord.enemy_ambush_claim_score(ac_actor,Vector2i(3,3),ac_entry,ac_gate)!=-1000:failures.append("ambush claim excludes duplicate post")
	checks+=1
	if ambush_coord.enemy_ambush_claim_score(ac_actor,Vector2i(3,5),ac_entry,ac_gate)<=0:failures.append("ambush opposite entry support")
	checks+=1
	ac_peer["sleep_turns"]=2
	if ambush_coord.enemy_ambush_claim_score(ac_actor,Vector2i(3,3),ac_entry,ac_gate)!=0:failures.append("ambush sleeping peer ignored")
	ac_peer.erase("sleep_turns")
	checks+=1
	ambush_coord.turns=25
	if ambush_coord.enemy_ambush_claim_score(ac_actor,Vector2i(3,3),ac_entry,ac_gate)!=0:failures.append("ambush expired peer claim")
	checks+=1
	ambush_coord.turns=20
	var ac_plan:Dictionary=ambush_coord.enemy_ambush_plan(ac_actor)
	if ac_plan.is_empty() or ac_plan.get("post")==Vector2i(3,3) or ac_actor.has("ambush_post"):failures.append("ambush coordinated pure plan")
	checks+=1
	ac_actor["ambush_post"]=ac_actor.pos;ac_actor["ambush_entry"]=ac_entry;ac_actor["ambush_gate"]=ac_gate;ac_actor["ambush_plan_turn"]=14
	if ambush_coord.enemy_ambush_step(ac_actor)!=ac_actor.pos or ac_actor.has("ambush_post") or int(ac_actor.get("ambush_retry",-1))!=23:failures.append("ambush wait expires and retries")
	checks+=1
	ac_actor["pp_primary"]=0;ac_actor["pp_secondary"]=0
	if ambush_coord.enemy_ambush_attack_ready(ac_actor,Vector2i(5,4),ac_entry) or not ambush_coord.enemy_ambush_attack_ready(ac_actor,Vector2i(4,4),ac_entry):failures.append("ambush no imaginary learned attack")
	checks+=1
	ac_actor["ambush_post"]=ac_actor.pos;ac_actor["ambush_entry"]=ac_entry;ac_actor["ambush_gate"]=ac_gate;ac_actor["ambush_plan_turn"]=20
	ambush_coord.player=ac_entry
	if ambush_coord.enemy_pursuit_target(ac_actor,ac_entry)!=ac_entry or ac_actor.has("ambush_plan_turn"):failures.append("ambush direct sight clears coordinated plan")
	checks+=1
	print("KINDRIA_COORDINATED_AMBUSH checks=8")
	# Compare complete plans, including exact first steps and hidden-target
	# independence, with fresh and expired peer claims in both movement modes.
	var ce79_fast:Dictionary={"ambush_peer_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var ce79_ref:Dictionary={"ambush_peer_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var ce79_cases:int=0
	for ce79_axis in Rules.DIR:
		var ce79=Rules.new()
		var ce79_side:=Vector2i(-ce79_axis.y,ce79_axis.x)
		var ce79_entry:=Vector2i(7,7)
		var ce79_gate:Vector2i=ce79_entry-ce79_axis
		var ce79_min:=Vector2i(99,99)
		var ce79_max:=Vector2i(-99,-99)
		for ce79_x in range(5):
			for ce79_y in range(-2,3):
				var ce79_tile:Vector2i=ce79_entry+ce79_axis*ce79_x+ce79_side*ce79_y
				ce79.cells[ce79_tile]=true
				ce79_min=Vector2i(mini(ce79_min.x,ce79_tile.x),mini(ce79_min.y,ce79_tile.y))
				ce79_max=Vector2i(maxi(ce79_max.x,ce79_tile.x),maxi(ce79_max.y,ce79_tile.y))
		ce79.rooms.append(Rect2i(ce79_min,ce79_max-ce79_min+Vector2i.ONE))
		ce79.cells[ce79_gate]=true;ce79.cells[ce79_gate-ce79_axis]=true
		ce79.player=Vector2i(15,15);ce79.cells[ce79.player]=true;ce79.stairs=Vector2i(16,16);ce79.relic=Vector2i(16,15);ce79.turns=20
		var ce79_origin:Vector2i=ce79_entry+ce79_axis
		var ce79_actor:Dictionary={"uid":791,"pos":ce79_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"sentry","ambush_enabled":true,"personality_enabled":true,"ecology_home":ce79_origin,"pp_primary":0,"pp_secondary":0}
		var ce79_peer:Dictionary={"uid":792,"pos":ce79_origin+ce79_side,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ambush_enabled":true,"ambush_post":ce79_entry+ce79_side,"ambush_entry":ce79_entry,"ambush_gate":ce79_gate,"ambush_plan_turn":19}
		ce79.enemies.append(ce79_actor);ce79.enemies.append(ce79_peer)
		var ce79_rng:int=ce79.rng.state
		for ce79_legacy in [false,true]:
			ce79.ai_legacy_cardinal_replay=ce79_legacy
			for ce79_mask in range(16):
				ce79_peer["ambush_plan_turn"]=12 if (ce79_mask & 1)!=0 else 19
				ce79_peer["sleep_turns"]=2 if (ce79_mask & 2)!=0 else 0
				ce79_peer.hp=0 if (ce79_mask & 4)!=0 else 30
				if (ce79_mask & 8)!=0:ce79.traps[ce79_entry-ce79_side]="snare"
				var ce79_actual:Dictionary=ce79.enemy_ambush_plan(ce79_actor,true,ce79_fast)
				var ce79_expected:Dictionary=ce79.enemy_ambush_plan(ce79_actor,false,ce79_ref)
				if ce79_actual!=ce79_expected or ce79_actual.is_empty():failures.append("ambush local context exact plan parity")
				if not ce79_actual.is_empty() and ce79_actual.step!=ce79_origin and not ce79.step_clear(ce79_origin,ce79_actual.step-ce79_origin):failures.append("ambush context legal first step")
				ce79_cases+=1;checks+=1
				ce79.traps.clear()
		if ce79_actor.pos!=ce79_origin or ce79_actor.has("ambush_post") or ce79_actor.pp_primary!=0 or ce79.rng.state!=ce79_rng or not ce79.enemy_actions.is_empty():failures.append("ambush local context purity")
		checks+=1
	if int(ce79_fast.ambush_peer_checks)>=int(ce79_ref.ambush_peer_checks) or int(ce79_fast.occupancy_reads)<=0 or int(ce79_fast.occupancy_scans)!=0 or int(ce79_fast.occupancy_reads)!=int(ce79_ref.occupancy_scans):failures.append("ambush local context work reduction")
	checks+=1
	print("KINDRIA_AMBUSH_CONTEXT cases=%d peers=%d/%d scans=%d/%d"%[ce79_cases,int(ce79_fast.ambush_peer_checks),int(ce79_ref.ambush_peer_checks),int(ce79_fast.occupancy_scans),int(ce79_ref.occupancy_scans)])
	# Bound a committed route by the admissible remaining distance. Compare
	# returned steps AND claim cancellation/retry state against the old BFS.
	var ce80_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"ambush_route_snapshots":0,"ambush_route_edges":0}
	var ce80_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"ambush_route_snapshots":0,"ambush_route_edges":0}
	var ce80_cases:int=0
	var ce80_moves:int=0
	var ce80_holds:int=0
	for ce80_axis in Rules.DIR8:
		var ce80=Rules.new()
		for ce80_y in range(1,14):
			for ce80_x in range(1,14):ce80.cells[Vector2i(ce80_x,ce80_y)]=true
		var ce80_origin:=Vector2i(7,7)
		var ce80_post:Vector2i=ce80_origin+ce80_axis*2
		if ce80_axis.x!=0 and ce80_axis.y!=0:ce80_post=ce80_origin+ce80_axis+Vector2i(ce80_axis.x,0)
		var ce80_entry:Vector2i=ce80_post+Vector2i.DOWN
		ce80.player=Vector2i(15,15);ce80.cells[ce80.player]=true;ce80.stairs=Vector2i(16,16);ce80.relic=Vector2i(16,15);ce80.turns=20
		var ce80_actor:Dictionary={"uid":801,"pos":ce80_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"sentry","ambush_enabled":true,"personality_enabled":true,"ecology_home":ce80_origin,"pp_primary":0,"pp_secondary":0,"ambush_post":ce80_post,"ambush_entry":ce80_entry,"ambush_gate":ce80_entry+Vector2i.DOWN,"ambush_plan_turn":19}
		ce80.enemies.append(ce80_actor)
		var ce80_blocker:Dictionary={"uid":802,"pos":Vector2i(12,12),"hp":20,"max_hp":20}
		ce80.allies.append(ce80_blocker)
		var ce80_rng:int=ce80.rng.state
		for ce80_legacy in [false,true]:
			ce80.ai_legacy_cardinal_replay=ce80_legacy
			for ce80_mask in range(8):
				var ce80_wall:Vector2i=ce80_origin+Vector2i(ce80_axis.x,0) if ce80_axis.x!=0 else ce80_origin+Vector2i(0,ce80_axis.y)
				if (ce80_mask & 1)!=0:ce80.cells.erase(ce80_wall)
				if (ce80_mask & 2)!=0:ce80.traps[ce80_post]="snare"
				ce80_blocker.pos=ce80_origin+ce80_axis if (ce80_mask & 4)!=0 else Vector2i(12,12)
				var ce80_actual_actor:Dictionary=ce80_actor.duplicate(true)
				var ce80_expected_actor:Dictionary=ce80_actor.duplicate(true)
				var ce80_actual:Vector2i=ce80.enemy_ambush_step(ce80_actual_actor,true,ce80_fast)
				var ce80_expected:Vector2i=ce80.enemy_ambush_step(ce80_expected_actor,false,ce80_ref)
				if ce80_actual!=ce80_expected or ce80_actual_actor!=ce80_expected_actor:failures.append("ambush bounded route exact step and claim parity")
				if ce80_actual!=ce80_origin:
					ce80_moves+=1
					if not ce80.step_clear(ce80_origin,ce80_actual-ce80_origin) or not ce80.enemy_ambush_safe_tile(ce80_actual):failures.append("ambush bounded route legal first step")
				else:ce80_holds+=1
				ce80_cases+=1;checks+=1
				ce80.cells[ce80_wall]=true;ce80.traps.clear()
		if ce80_actor.pos!=ce80_origin or ce80_actor.pp_primary!=0 or ce80_actor.ambush_post!=ce80_post or ce80.rng.state!=ce80_rng or not ce80.enemy_actions.is_empty():failures.append("ambush route planner purity")
		checks+=1
	if ce80_moves<=0 or ce80_holds<=0 or int(ce80_fast.ambush_route_edges)>=int(ce80_ref.ambush_route_edges) or int(ce80_fast.occupancy_reads)<=0 or int(ce80_fast.occupancy_scans)!=0:failures.append("ambush bounded route work reduction")
	checks+=1
	print("KINDRIA_AMBUSH_ROUTE cases=%d moves=%d holds=%d edges=%d/%d scans=%d/%d snapshots=%d"%[ce80_cases,ce80_moves,ce80_holds,int(ce80_fast.ambush_route_edges),int(ce80_ref.ambush_route_edges),int(ce80_fast.occupancy_scans),int(ce80_ref.occupancy_scans),int(ce80_fast.ambush_route_snapshots)])
	# A live plan is not permanent ownership. Recheck a real entrance and
	# witnessed competing claims, with stable age/UID arbitration.
	var ce81_cases:int=0
	for ce81_axis in Rules.DIR:
		var ce81=Rules.new()
		var ce81_side:=Vector2i(-ce81_axis.y,ce81_axis.x)
		var ce81_entry:=Vector2i(7,7)
		var ce81_gate:Vector2i=ce81_entry-ce81_axis
		var ce81_post:Vector2i=ce81_entry+ce81_side
		var ce81_origin:Vector2i=ce81_post+ce81_axis
		var ce81_min:=Vector2i(99,99)
		var ce81_max:=Vector2i(-99,-99)
		for ce81_x in range(5):
			for ce81_y in range(-2,3):
				var ce81_tile:Vector2i=ce81_entry+ce81_axis*ce81_x+ce81_side*ce81_y
				ce81.cells[ce81_tile]=true
				ce81_min=Vector2i(mini(ce81_min.x,ce81_tile.x),mini(ce81_min.y,ce81_tile.y))
				ce81_max=Vector2i(maxi(ce81_max.x,ce81_tile.x),maxi(ce81_max.y,ce81_tile.y))
		ce81.rooms.append(Rect2i(ce81_min,ce81_max-ce81_min+Vector2i.ONE))
		ce81.cells[ce81_gate]=true;ce81.cells[ce81_gate-ce81_axis]=true
		ce81.player=Vector2i(15,15);ce81.cells[ce81.player]=true;ce81.stairs=Vector2i(16,16);ce81.relic=Vector2i(16,15);ce81.turns=20
		var ce81_actor:Dictionary={"uid":811,"pos":ce81_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ecology_role":"sentry","ambush_enabled":true,"personality_enabled":true,"ecology_home":ce81_origin,"pp_primary":0,"pp_secondary":0,"ambush_post":ce81_post,"ambush_entry":ce81_entry,"ambush_gate":ce81_gate,"ambush_plan_turn":19}
		var ce81_peer:Dictionary={"uid":810,"pos":ce81_entry+ce81_axis,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"ambush_enabled":true,"ambush_post":ce81_post,"ambush_entry":ce81_entry,"ambush_gate":ce81_gate,"ambush_plan_turn":18}
		ce81.enemies.append(ce81_actor);ce81.enemies.append(ce81_peer)
		var ce81_rng:int=ce81.rng.state
		var ce81_probe:Dictionary=ce81_actor.duplicate(true)
		if ce81.enemy_ambush_step(ce81_probe)!=ce81_origin or ce81_probe.has("ambush_post") or int(ce81_probe.get("ambush_retry",0))!=23:failures.append("ambush older claim cancels duplicate")
		checks+=1
		ce81_peer["ambush_plan_turn"]=19
		if not ce81.enemy_ambush_claim_lost(ce81_actor,ce81_post) or ce81.enemy_ambush_claim_lost(ce81_peer,ce81_post):failures.append("ambush deterministic claim UID arbitration")
		checks+=1
		ce81_peer["ambush_plan_turn"]=20
		ce81_probe=ce81_actor.duplicate(true)
		if ce81.enemy_ambush_step(ce81_probe)!=ce81_post or not ce81_probe.has("ambush_post"):failures.append("ambush retains older valid claim")
		checks+=1
		ce81_peer["ambush_plan_turn"]=18;ce81_peer["sleep_turns"]=2
		if ce81.enemy_ambush_claim_lost(ce81_actor,ce81_post):failures.append("ambush ignores sleeping competing claim")
		checks+=1
		ce81_peer.erase("sleep_turns");ce81_peer["ambush_plan_turn"]=12
		if ce81.enemy_ambush_claim_lost(ce81_actor,ce81_post):failures.append("ambush ignores expired competing claim")
		checks+=1
		ce81.cells.erase(ce81_gate-ce81_axis)
		ce81_probe=ce81_actor.duplicate(true)
		if ce81.enemy_ambush_step(ce81_probe)!=ce81_origin or ce81_probe.has("ambush_post"):failures.append("ambush cancels disconnected corridor")
		checks+=1
		ce81.cells[ce81_gate-ce81_axis]=true;ce81.cells[ce81_gate+ce81_side]=true
		ce81_probe=ce81_actor.duplicate(true)
		if ce81.enemy_ambush_step(ce81_probe)!=ce81_origin or ce81_probe.has("ambush_post"):failures.append("ambush cancels expanded corridor")
		checks+=1
		ce81.cells.erase(ce81_gate+ce81_side)
		ce81_probe=ce81_actor.duplicate(true)
		if ce81.enemy_ambush_step(ce81_probe)!=ce81_post or ce81_actor.pos!=ce81_origin or ce81_actor.pp_primary!=0 or ce81.rng.state!=ce81_rng or not ce81.enemy_actions.is_empty():failures.append("ambush restored gate and planning purity")
		checks+=1
		ce81_cases+=8
	print("KINDRIA_DYNAMIC_AMBUSH checks=%d"%ce81_cases)
	# Reflected diagonal ambush and party pursuit fixtures.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ad:Vector2i=diag
		var a8=Rules.new()
		for yy in range(1,10):
			for xx in range(1,10):a8.cells[Vector2i(xx,yy)]=true
		var a8entry:=Vector2i(5,5)
		var a8post:Vector2i=a8entry+ad
		var a8origin:Vector2i=a8post+ad
		a8.player=Vector2i(1,9);a8.stairs=Vector2i(9,9);a8.relic=Vector2i(9,8);a8.turns=20
		var a8guard:Dictionary={"uid":80,"pos":a8origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"sentry","ecology_home":a8origin,"ambush_enabled":true,"ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"ambush_post":a8post,"ambush_entry":a8entry,"ambush_gate":a8entry-Vector2i(ad.x,0),"ambush_plan_turn":20}
		a8.enemies.append(a8guard)
		if not a8.enemy_ambush_attack_ready(a8guard,a8post,a8entry):failures.append("octant ambush basic diagonal ready "+str(ad))
		checks+=1
		var a8corner:Vector2i=a8post-Vector2i(ad.x,0)
		a8.cells.erase(a8corner)
		if a8.enemy_ambush_attack_ready(a8guard,a8post,a8entry):failures.append("octant ambush corner blocks attack "+str(ad))
		a8.cells[a8corner]=true
		checks+=1
		if a8.enemy_ambush_step(a8guard)!=a8post or a8guard.pos!=a8origin or not a8.enemy_actions.is_empty():failures.append("octant ambush diagonal approach purity "+str(ad))
		checks+=1
		var a8approach_corner:Vector2i=a8origin-Vector2i(ad.x,0)
		a8.cells.erase(a8approach_corner)
		if a8.enemy_ambush_step(a8guard)==a8post:failures.append("octant ambush strict approach corner "+str(ad))
		a8.cells[a8approach_corner]=true
		checks+=1
		a8.player_traps[a8post]="snare"
		if a8.enemy_ambush_step(a8guard)!=a8origin:failures.append("octant ambush rejects hazardous post "+str(ad))
		checks+=1
		var p8=Rules.new()
		for yy in range(1,10):
			for xx in range(1,10):p8.cells[Vector2i(xx,yy)]=true
		p8.player=Vector2i(1,9);p8.charge_phase="vanish";p8.stairs=Vector2i(9,9);p8.relic=Vector2i(9,8)
		var p8actor:Dictionary={"uid":81,"pos":a8origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		p8.enemies.append(p8actor)
		p8.allies.append({"uid":1000,"pos":a8entry,"hp":30,"max_hp":30})
		var p8plan:Dictionary=p8.enemy_party_approach_plan(p8actor)
		if p8plan.get("step",Vector2i.ZERO)!=a8post or int(p8plan.get("gap",0))!=2:failures.append("octant party diagonal shortest approach "+str(ad))
		checks+=1
		p8.traps[a8post]="snare"
		var p8detour:Vector2i=p8.enemy_safe_party_approach(p8actor,a8entry)
		if p8detour==a8post or p8detour==a8origin or not p8.step_clear(a8origin,p8detour-a8origin):failures.append("octant party trap detour "+str(ad))
		p8.traps.clear()
		checks+=1
		if not p8.enemy_target_ally(0) or p8actor.pos!=a8post or p8.enemy_actions.size()!=1 or str(p8.enemy_actions[0].phase)!="move" or p8.allies[0].hp!=30:failures.append("octant party single diagonal move "+str(ad))
		checks+=1
		p8.enemy_actions.clear()
		if not p8.enemy_target_ally(0) or p8actor.pos!=a8post or p8.enemy_actions.size()!=1 or str(p8.enemy_actions[0].phase)!="attack" or p8.allies[0].hp>=30 or p8actor.pp_primary!=0:failures.append("octant party single basic diagonal attack "+str(ad))
		checks+=1
	print("KINDRIA_OCTANT_AMBUSH_PARTY checks=36")

	# Push pressure is individual, bounded and never creates a new ability.
	var adapt_push=Rules.new()
	adapt_push.ai_legacy_cardinal_replay=true # Archived cardinal counterplay.
	for y in range(1,12):
		for x in range(1,12):adapt_push.cells[Vector2i(x,y)]=true
	adapt_push.player=Vector2i(3,5);adapt_push.stairs=Vector2i(11,11);adapt_push.relic=Vector2i(11,10);adapt_push.turns=20
	var ap_actor:Dictionary={"uid":200,"pos":Vector2i(6,5),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	adapt_push.enemies.append(ap_actor)
	adapt_push.enemy_record_push_pressure(ap_actor);adapt_push.enemy_record_push_pressure(ap_actor)
	if adapt_push.enemy_repeated_push(ap_actor) or int(ap_actor.get("push_pressure_count",0))!=1:failures.append("adapt push one sample per turn")
	checks+=1
	adapt_push.turns=21
	adapt_push.enemy_record_push_pressure(ap_actor)
	if not adapt_push.enemy_repeated_push(ap_actor):failures.append("adapt push repeated observation")
	checks+=1
	var ap_step:Vector2i=adapt_push.enemy_push_adaptation_step(ap_actor,adapt_push.player)
	if ap_step==ap_actor.pos or adapt_push.distance(ap_step,ap_actor.pos)!=1 or adapt_push.enemy_push_exposure(ap_actor,ap_step,adapt_push.player)>=adapt_push.enemy_push_exposure(ap_actor,ap_actor.pos,adapt_push.player):failures.append("adapt push lower exposure legal step")
	checks+=1
	if ap_actor.pos!=Vector2i(6,5) or ap_actor.pp_primary!=0 or not adapt_push.enemy_actions.is_empty():failures.append("adapt push planning purity")
	checks+=1
	adapt_push.traps[ap_step]="snare"
	if adapt_push.enemy_push_adaptation_step(ap_actor,adapt_push.player)==ap_step:failures.append("adapt push avoid trap")
	adapt_push.traps.clear()
	checks+=1
	ap_actor["push_adapt_turn"]=21
	if adapt_push.enemy_push_adaptation_step(ap_actor,adapt_push.player)!=ap_actor.pos:failures.append("adapt push retry interval")
	ap_actor.erase("push_adapt_turn")
	checks+=1
	adapt_push.cells.erase(Vector2i(5,5))
	if adapt_push.enemy_push_adaptation_step(ap_actor,adapt_push.player)!=ap_actor.pos:failures.append("adapt push no hidden target")
	adapt_push.cells[Vector2i(5,5)]=true
	checks+=1
	adapt_push.turns=26
	if adapt_push.enemy_repeated_push(ap_actor) or adapt_push.enemy_push_adaptation_step(ap_actor,adapt_push.player)!=ap_actor.pos:failures.append("adapt push expiry")
	checks+=1
	adapt_push.turns=27
	ap_actor["push_immune"]=true
	if adapt_push.push_enemy(0) or int(ap_actor.get("push_pressure_turn",-1))!=21:failures.append("adapt push immune attempt not learned")
	ap_actor.erase("push_immune")
	checks+=1
	print("KINDRIA_ENEMY_ADAPTATION checks=9")
	# Reflected cover and knockback adaptation must use genuine diagonal steps.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var cd8:Vector2i=diag
		var cv8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):cv8.cells[Vector2i(xx,yy)]=true
		var cvorg:=Vector2i(6,6)
		var cvpost:Vector2i=cvorg+cd8
		cv8.player=cvorg+Vector2i(3*cd8.x,0);cv8.stairs=Vector2i(11,11);cv8.relic=Vector2i(11,10);cv8.turns=20;cv8.hp=100;cv8.max_hp=100
		var cvactor:Dictionary={"uid":860,"pos":cvorg,"hp":40,"max_hp":40,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"counter_hit_turn":20,"counter_hit_streak":2,"counter_hit_mode":"ranged"}
		cv8.enemies.append(cvactor)
		cv8.cells.erase(cvorg+Vector2i(2*cd8.x,cd8.y))
		var cv_rng:int=cv8.rng.state
		if cv8.enemy_counter_cover_step(cvactor,cv8.player)!=cvpost:failures.append("octant counter diagonal cover "+str(cd8))
		checks+=1
		if cvactor.pos!=cvorg or cvactor.pp_primary!=0 or cv8.rng.state!=cv_rng or not cv8.enemy_actions.is_empty():failures.append("octant cover planning purity "+str(cd8))
		checks+=1
		cv8.player_traps[cvpost]="snare"
		if cv8.enemy_counter_cover_step(cvactor,cv8.player)==cvpost:failures.append("octant cover rejects trap "+str(cd8))
		cv8.player_traps.clear()
		checks+=1
		var cvcorner:Vector2i=cvorg+Vector2i(0,cd8.y)
		cv8.cells.erase(cvcorner)
		if cv8.enemy_counter_cover_step(cvactor,cv8.player)==cvpost:failures.append("octant cover strict corner "+str(cd8))
		cv8.cells[cvcorner]=true
		checks+=1
		cv8.enemy_turn_actions()
		if cvactor.pos!=cvpost or cv8.enemy_actions.size()!=1 or str(cv8.enemy_actions[0].phase)!="move" or int(cvactor.get("counter_cover_turn",-1))!=21:failures.append("octant cover real single movement "+str(cd8))
		checks+=1
		var pa8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):pa8.cells[Vector2i(xx,yy)]=true
		pa8.player=cvorg+Vector2i(3*cd8.x,0);pa8.stairs=Vector2i(11,11);pa8.relic=Vector2i(11,10);pa8.turns=20;pa8.hp=100;pa8.max_hp=100
		var paactor:Dictionary={"uid":861,"pos":cvorg,"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"push_pressure_count":2,"push_pressure_turn":20}
		pa8.enemies.append(paactor)
		for sd in Rules.DIR8:
			if sd!=cd8:pa8.player_traps[cvorg+sd]="snare"
		if pa8.enemy_push_adaptation_step(paactor,pa8.player)!=cvpost or pa8.enemy_push_exposure(paactor,cvpost,pa8.player)>=pa8.enemy_push_exposure(paactor,cvorg,pa8.player):failures.append("octant push diagonal lower exposure "+str(cd8))
		checks+=1
		pa8.cells.erase(cvcorner)
		if pa8.enemy_push_adaptation_step(paactor,pa8.player)!=cvorg:failures.append("octant push strict corner "+str(cd8))
		pa8.cells[cvcorner]=true
		checks+=1
		pa8.charge_phase="vanish"
		if pa8.enemy_push_adaptation_step(paactor,pa8.player)!=cvorg:failures.append("octant push hidden target "+str(cd8))
		pa8.charge_phase=""
		checks+=1
		paactor["push_adapt_turn"]=20
		if pa8.enemy_push_adaptation_step(paactor,pa8.player)!=cvorg:failures.append("octant push bounded retry "+str(cd8))
		checks+=1
	print("KINDRIA_OCTANT_COUNTERPLAY checks=36")

	# Decision scoring compares usable learned moves without consuming a turn.
	var decision_fixture=Rules.new()
	for y in range(1,10):
		for x in range(1,10):decision_fixture.cells[Vector2i(x,y)]=true
	decision_fixture.player=Vector2i(6,4);decision_fixture.stairs=Vector2i(9,9);decision_fixture.relic=Vector2i(9,8);decision_fixture.turns=20;decision_fixture.hp=30
	var decision_actor:Dictionary={"uid":220,"pos":Vector2i(4,5),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	decision_fixture.enemies.append(decision_actor)
	var decision_position:Dictionary=decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player)
	if decision_position.get("step")!=Vector2i(4,4) or float(decision_position.get("value",0))<=0.0:failures.append("decision opens real primary firing lane")
	checks+=1
	if decision_actor.pos!=Vector2i(4,5) or decision_actor.pp_primary!=12 or not decision_fixture.enemy_actions.is_empty():failures.append("decision pure evaluation")
	checks+=1
	# A visible squadmate can retain its announced ray without target LOS.
	var decision_shooter:Dictionary={"uid":221,"pos":Vector2i(4,3),"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i.DOWN}
	decision_fixture.enemies.append(decision_shooter)
	decision_fixture.cells.erase(Vector2i(5,3))
	if decision_fixture.enemy_line_of_sight(decision_shooter.pos,decision_fixture.player) or not decision_fixture.enemy_squad_lane_peer(decision_actor,decision_shooter,decision_fixture.player) or not decision_fixture.enemy_relief_blocks_lane(decision_shooter,Vector2i(4,4),decision_fixture.player):failures.append("decision retains occluded committed peer")
	checks+=1
	var committed_detour:Dictionary=decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player)
	if not committed_detour.is_empty() and (decision_fixture.enemy_relief_blocks_lane(decision_shooter,committed_detour.step,decision_fixture.player) or not decision_fixture.enemy_ambush_safe_tile(committed_detour.step)):failures.append("decision avoids occluded committed ray")
	checks+=1
	decision_shooter["windup"]=false;decision_shooter.erase("aim")
	var released_post:Dictionary=decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player)
	if decision_fixture.enemy_squad_lane_peer(decision_actor,decision_shooter,decision_fixture.player) or released_post.is_empty() or not decision_fixture.enemy_ambush_safe_tile(released_post.step):failures.append("decision releases uncommitted occluded ray")
	checks+=1
	decision_fixture.cells[Vector2i(5,3)]=true;decision_fixture.enemies.pop_back()
	decision_fixture.traps[Vector2i(4,4)]="snare"
	var trap_detour:Dictionary=decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player)
	if not trap_detour.is_empty() and not decision_fixture.enemy_ambush_safe_tile(trap_detour.step):failures.append("decision excludes trapped post")
	decision_fixture.traps.clear()
	checks+=1
	decision_actor["cooldown"]=2
	if not decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).is_empty():failures.append("decision cooling move unavailable")
	decision_actor.erase("cooldown")
	checks+=1
	decision_actor.species="rootgnawer";decision_actor.pp_primary=0;decision_actor.pp_secondary=12
	if decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).get("step")!=Vector2i(4,4):failures.append("decision considers learned secondary")
	checks+=1
	decision_actor.pp_secondary=0
	if not decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).is_empty():failures.append("decision exhausted kit preserves fallback")
	checks+=1
	decision_actor.pp_secondary=12;decision_actor.pos=Vector2i(4,4)
	if not decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).is_empty():failures.append("decision retains immediate attack")
	checks+=1
	decision_actor.pos=Vector2i(4,5);decision_fixture.shield_kind="protect";decision_fixture.shield_turns=2
	if not decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).is_empty():failures.append("decision respects protected target")
	decision_fixture.shield_turns=0
	checks+=1
	decision_fixture.cells.erase(Vector2i(5,5));decision_fixture.cells.erase(Vector2i(5,4))
	if not decision_fixture.enemy_decision_position_plan(decision_actor,decision_fixture.player).is_empty():failures.append("decision no unseen target")
	checks+=1
	print("KINDRIA_ENEMY_DECISION_ENGINE checks=9")

	# Dense rosters repeat peer eligibility across candidate posts. Retain exact
	# scores and headings while rechecking eligibility after each board change.
	var crowd_decision=Rules.new()
	for cd_y in range(1,10):
		for cd_x in range(1,10):crowd_decision.cells[Vector2i(cd_x,cd_y)]=true
	crowd_decision.player=Vector2i(6,4);crowd_decision.stairs=Vector2i(9,9);crowd_decision.relic=Vector2i(9,8);crowd_decision.turns=20;crowd_decision.hp=30
	var cd_actor:Dictionary={"uid":700,"pos":Vector2i(4,5),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	crowd_decision.enemies.append(cd_actor)
	var cd_shooter:Dictionary={"uid":701,"pos":Vector2i(4,3),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i.DOWN}
	crowd_decision.enemies.append(cd_shooter)
	for cd_y in range(7,10):
		for cd_x in range(1,7):
			crowd_decision.enemies.append({"uid":710+cd_y*10+cd_x,"pos":Vector2i(cd_x,cd_y),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0})
	var cd_fast:Dictionary={"peer_checks":0,"peer_hits":0}
	var cd_ref:Dictionary={"peer_checks":0}
	var cd_rng:int=crowd_decision.rng.state
	var cd_winners:int=0
	for cd_case in range(8):
		cd_shooter["windup"]=cd_case%2==0
		cd_shooter["sleep_turns"]=2 if cd_case==2 else 0
		cd_shooter["hp"]=0 if cd_case==3 else 30
		if cd_case==4:crowd_decision.cells.erase(Vector2i(5,3))
		if cd_case==5:crowd_decision.cells[Vector2i(5,3)]=true
		if cd_case==6:crowd_decision.traps[Vector2i(4,4)]="snare"
		if cd_case==7:crowd_decision.traps.clear()
		var cd_plan:Dictionary=crowd_decision.enemy_decision_position_plan(cd_actor,crowd_decision.player,true,cd_fast)
		var cd_reference:Dictionary=crowd_decision.enemy_decision_position_plan(cd_actor,crowd_decision.player,false,cd_ref)
		if cd_plan!=cd_reference:failures.append("dense decision peer cache exact plan parity")
		if not cd_plan.is_empty():cd_winners+=1
		checks+=1
	if int(cd_fast.peer_checks)>=int(cd_ref.peer_checks) or int(cd_fast.peer_hits)<=0 or cd_winners<=0:failures.append("dense decision peer cache work coverage")
	checks+=1
	if crowd_decision.rng.state!=cd_rng or cd_actor.pos!=Vector2i(4,5) or cd_actor.pp_primary!=12 or not crowd_decision.enemy_actions.is_empty():failures.append("dense decision peer cache purity")
	checks+=1
	print("KINDRIA_DENSE_DECISION_PEERS cases=8 actors=%d winners=%d optimized=%d reference=%d hits=%d"%[crowd_decision.enemies.size(),cd_winners,int(cd_fast.peer_checks),int(cd_ref.peer_checks),int(cd_fast.peer_hits)])
	# Lookahead finds a firing position beyond the immediate neighborhood.
	var foresight_fixture=Rules.new()
	for y in range(1,11):
		for x in range(1,11):foresight_fixture.cells[Vector2i(x,y)]=true
	foresight_fixture.player=Vector2i(7,4);foresight_fixture.stairs=Vector2i(10,10);foresight_fixture.relic=Vector2i(10,9);foresight_fixture.turns=20;foresight_fixture.hp=30
	var foresight_actor:Dictionary={"uid":240,"pos":Vector2i(3,6),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	foresight_fixture.enemies.append(foresight_actor)
	var fs_plan:Dictionary=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player)
	if fs_plan.is_empty() or int(fs_plan.get("depth",0))!=2 or not foresight_fixture.enemy_ambush_safe_tile(fs_plan.get("step",Vector2i.ZERO)) or foresight_fixture.enemy_projected_attack_aim(foresight_actor,fs_plan.get("post",Vector2i.ZERO),foresight_fixture.player,"line",3)==Vector2i.ZERO:failures.append("foresight two step firing post")
	checks+=1
	if int(fs_plan.get("nodes",999))>25 or foresight_actor.pos!=Vector2i(3,6) or foresight_actor.pp_primary!=12 or not foresight_fixture.enemy_actions.is_empty():failures.append("foresight bounded pure planning")
	checks+=1
	# Compare the pruned BFS to its exhaustive bounded reference. Retain
	# same-depth scoring, including when terrain changes which route wins.
	var fs_exhaustive:Dictionary=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,false,false)
	var fs_memo_peer:Dictionary={"uid":241,"pos":Vector2i(2,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"windup":true,"aim":Vector2i.RIGHT}
	foresight_fixture.enemies.append(fs_memo_peer)
	if foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player)!=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,true,false):failures.append("foresight local lane memo parity")
	checks+=1
	fs_memo_peer.erase("windup");fs_memo_peer.erase("aim")
	if foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player)!=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,true,false):failures.append("foresight cancelled lane memo refresh")
	checks+=1
	foresight_fixture.enemies.erase(fs_memo_peer)
	# Fresh occupancy must match live linear scans, including defeated enemies
	# (still present until cleanup) and living versus defeated party members.
	var occ_fs_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"snapshot_builds":0}
	var occ_fs_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0}
	var occ_fs_peer:Dictionary={"uid":242,"pos":Vector2i(3,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":false}
	var occ_fs_ally:Dictionary={"uid":1242,"pos":Vector2i(4,6),"hp":20}
	foresight_fixture.enemies.append(occ_fs_peer)
	foresight_fixture.allies.append(occ_fs_ally)
	var occ_fs_rng:int=foresight_fixture.rng.state
	for occ_fs_case in range(8):
		occ_fs_peer.pos=Vector2i(3,5) if occ_fs_case%2==0 else Vector2i(2,6)
		occ_fs_peer.hp=0 if occ_fs_case in [2,3,6,7] else 30
		occ_fs_ally.hp=0 if occ_fs_case>=4 else 20
		if occ_fs_case==6:foresight_fixture.traps[Vector2i(4,5)]="snare"
		if occ_fs_case==7:foresight_fixture.traps.clear()
		if foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,true,true,true,occ_fs_fast)!=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,true,true,false,occ_fs_ref):failures.append("foresight fresh occupancy exact plan parity")
		checks+=1
		var occ_fs_map:Dictionary=foresight_fixture.navigation_occupancy(false)
		for occ_fs_tile in [Vector2i(3,5),Vector2i(2,6),Vector2i(4,6),Vector2i(4,5)]:
			if foresight_fixture.enemy_ambush_safe_tile(occ_fs_tile,occ_fs_map)!=foresight_fixture.enemy_ambush_safe_tile(occ_fs_tile):failures.append("occupancy snapshot tile parity")
			checks+=1
	if int(occ_fs_fast.occupancy_scans)!=0 or int(occ_fs_fast.occupancy_reads)!=int(occ_fs_ref.occupancy_scans) or int(occ_fs_ref.occupancy_scans)<=int(occ_fs_fast.snapshot_builds):failures.append("foresight occupancy work coverage")
	checks+=1
	if foresight_fixture.rng.state!=occ_fs_rng or foresight_actor.pos!=Vector2i(3,6) or not foresight_fixture.enemy_actions.is_empty():failures.append("foresight occupancy purity")
	checks+=1
	foresight_fixture.enemies.erase(occ_fs_peer);foresight_fixture.allies.erase(occ_fs_ally)
	print("KINDRIA_FORESIGHT_OCCUPANCY scans_reference=%d scans_optimized=%d reads=%d builds=%d"%[int(occ_fs_ref.occupancy_scans),int(occ_fs_fast.occupancy_scans),int(occ_fs_fast.occupancy_reads),int(occ_fs_fast.snapshot_builds)])
	var fs_fast_nodes:int=int(fs_plan.get("nodes",0))
	var fs_full_nodes:int=int(fs_exhaustive.get("nodes",0))
	var fs_fast_choice:Dictionary=fs_plan.duplicate()
	fs_fast_choice.erase("nodes");fs_exhaustive.erase("nodes")
	if fs_fast_choice!=fs_exhaustive or fs_fast_nodes>=fs_full_nodes:failures.append("foresight shortest layer pruning equivalence")
	checks+=1
	var fs_parity:bool=true
	for fs_trap in [Vector2i(3,5),Vector2i(4,6),Vector2i(4,5),Vector2i(5,6)]:
		foresight_fixture.traps[fs_trap]="snare"
		var fs_fast:Dictionary=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player)
		var fs_full:Dictionary=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player,false)
		if int(fs_fast.get("nodes",0))>int(fs_full.get("nodes",0)):fs_parity=false
		fs_fast.erase("nodes");fs_full.erase("nodes")
		if fs_fast!=fs_full:fs_parity=false
		foresight_fixture.traps.erase(fs_trap)
	if not fs_parity:failures.append("foresight shortest layer trap parity")
	checks+=1
	foresight_fixture.traps[Vector2i(3,5)]="snare"
	var fs_detour:Dictionary=foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player)
	if not fs_detour.is_empty() and fs_detour.get("step")==Vector2i(3,5):failures.append("foresight trap invalidates route")
	foresight_fixture.traps.clear()
	checks+=1
	foresight_actor.pos=Vector2i(4,6)
	if not foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player).is_empty():failures.append("foresight defers to immediate position")
	foresight_actor.pos=Vector2i(3,6)
	checks+=1
	foresight_actor.pp_primary=0
	if not foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player).is_empty():failures.append("foresight exhausted kit")
	foresight_actor.pp_primary=12
	checks+=1
	foresight_actor.species="thornbeetle"
	var fs_kits:Array[Dictionary]=foresight_fixture.enemy_foresight_kits(foresight_actor)
	if fs_kits.is_empty() or not bool(fs_kits[0].get("charged",false)):failures.append("foresight learned charge candidate")
	foresight_actor.species="leafwisp"
	checks+=1
	foresight_actor["windup"]=true
	if not foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player).is_empty():failures.append("foresight preserves committed charge")
	foresight_actor.erase("windup")
	checks+=1
	foresight_fixture.charge_phase="vanish"
	if not foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player).is_empty():failures.append("foresight hidden player rejected")
	foresight_fixture.charge_phase=""
	checks+=1
	foresight_actor["cooldown"]=2
	if not foresight_fixture.enemy_foresight_plan(foresight_actor,foresight_fixture.player).is_empty():failures.append("foresight cooling kit rejected")
	checks+=1
	print("KINDRIA_ENEMY_FORESIGHT checks=9")

	# Counterplay supports an actually announced charge, never a guessed attack.
	var cp_fixture=Rules.new()
	cp_fixture.ai_legacy_cardinal_replay=true # Archived cardinal interception cases.
	for y in range(1,11):
		for x in range(1,11):cp_fixture.cells[Vector2i(x,y)]=true
	cp_fixture.player=Vector2i(5,5);cp_fixture.stairs=Vector2i(10,10);cp_fixture.relic=Vector2i(10,9);cp_fixture.turns=20;cp_fixture.hp=30
	var cp_charger:Dictionary={"uid":260,"pos":Vector2i(5,3),"hp":30,"max_hp":30,"kind":2,"species":"thornbeetle","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i.DOWN}
	var cp_guard:Dictionary={"uid":261,"pos":Vector2i(3,5),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	cp_fixture.enemies.append(cp_charger);cp_fixture.enemies.append(cp_guard)
	if not cp_fixture.enemy_counterplay_charge_tiles(cp_guard,cp_fixture.player).is_empty():failures.append("counterplay requires actual announcement")
	checks+=1
	cp_fixture.enemy_actions.append({"uid":260,"phase":"windup"})
	var cp_tiles:Dictionary=cp_fixture.enemy_counterplay_charge_tiles(cp_guard,cp_fixture.player)
	if not cp_tiles.has(cp_fixture.player) or cp_tiles.has(Vector2i(4,5)):failures.append("counterplay fixed real charge footprint")
	checks+=1
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=Vector2i(4,5):failures.append("counterplay legal uncovered escape post")
	checks+=1
	if cp_guard.pos!=Vector2i(3,5) or cp_guard.pp_primary!=0 or cp_charger.pp_primary!=12 or cp_fixture.enemy_actions.size()!=1:failures.append("counterplay pure scoring")
	checks+=1
	cp_fixture.traps[Vector2i(4,5)]="snare"
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay avoids hazard")
	cp_fixture.traps.clear()
	checks+=1
	cp_guard.hp=10
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay wounded actor excluded")
	cp_guard.hp=30
	checks+=1
	cp_charger.aim=Vector2i.UP
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay stale direction not used")
	cp_charger.aim=Vector2i.DOWN
	checks+=1
	cp_fixture.enemies.reverse()
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay only earlier actor")
	cp_fixture.enemies.reverse()
	checks+=1
	cp_guard.pp_primary=12
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay retains immediate attack")
	cp_guard.pp_primary=0
	checks+=1
	cp_fixture.charge_phase="vanish"
	if cp_fixture.enemy_counterplay_escape_step(cp_guard,cp_fixture.player)!=cp_guard.pos:failures.append("counterplay hidden player rejected")
	cp_fixture.charge_phase=""
	checks+=1
	print("KINDRIA_ENEMY_COUNTERPLAY checks=10")
	# All reflected diagonals must respect the committed attack and real door geometry.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var td:Vector2i=diag
		var tc8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):tc8.cells[Vector2i(xx,yy)]=true
		tc8.player=Vector2i(6,6);tc8.stairs=Vector2i(11,11);tc8.relic=Vector2i(11,10);tc8.turns=20;tc8.hp=100;tc8.max_hp=100
		var tcorg:Vector2i=tc8.player+Vector2i(2*td.x,0)
		var tcstep:Vector2i=Vector2i(-td.x,td.y)
		var tcpost:Vector2i=tcorg+tcstep
		var tccharge:Dictionary={"uid":880,"pos":tc8.player-Vector2i(0,2*td.y),"hp":30,"max_hp":30,"kind":2,"species":"thornbeetle","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i(0,td.y)}
		var tcguard:Dictionary={"uid":881,"pos":tcorg,"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		tc8.enemies.append(tccharge);tc8.enemies.append(tcguard)
		for sd in Rules.DIR8:
			if sd!=tcstep:tc8.player_traps[tcorg+sd]="snare"
		if tc8.enemy_counterplay_escape_step(tcguard,tc8.player)!=tcorg:failures.append("octant containment no invented windup "+str(td))
		checks+=1
		tc8.enemy_actions.append({"uid":880,"phase":"windup"})
		var tc_rng:int=tc8.rng.state
		if tc8.enemy_counterplay_escape_step(tcguard,tc8.player)!=tcpost:failures.append("octant containment diagonal escape post "+str(td))
		checks+=1
		if tcguard.pos!=tcorg or tcguard.pp_primary!=0 or tccharge.pp_primary!=12 or tc8.rng.state!=tc_rng or tc8.enemy_actions.size()!=1:failures.append("octant containment evaluation purity "+str(td))
		checks+=1
		var tccorner:Vector2i=tcorg+Vector2i(tcstep.x,0)
		tc8.cells.erase(tccorner)
		if tc8.enemy_counterplay_escape_step(tcguard,tc8.player)!=tcorg:failures.append("octant containment strict corner "+str(td))
		tc8.cells[tccorner]=true
		checks+=1
		tccharge.windup=false
		if tc8.enemy_counterplay_escape_step(tcguard,tc8.player)!=tcorg:failures.append("octant containment cancelled attack "+str(td))
		checks+=1
		var ex8=Rules.new()
		ex8.player=Vector2i(6,6);ex8.stairs=Vector2i(11,11);ex8.relic=Vector2i(11,10);ex8.hp=100;ex8.max_hp=100
		var exgate:Vector2i=ex8.player+Vector2i(td.x,0)
		var exorg:Vector2i=exgate+td
		for ex_cell in [ex8.player,exgate,exorg,exgate+Vector2i(td.x,0),exgate+Vector2i(0,td.y)]:ex8.cells[ex_cell]=true
		ex8.rooms.append(Rect2i(ex8.player,Vector2i.ONE))
		var exactor:Dictionary={"uid":882,"pos":exorg,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		ex8.enemies.append(exactor)
		if ex8.enemy_exit_block_step(exactor,ex8.player)!=exgate:failures.append("octant doorway diagonal interception "+str(td))
		checks+=1
		ex8.player_traps[exgate]="snare"
		if ex8.enemy_exit_block_step(exactor,ex8.player)!=exorg:failures.append("octant doorway hazard "+str(td))
		ex8.player_traps.clear()
		checks+=1
		var excorner:Vector2i=exgate+Vector2i(td.x,0)
		ex8.cells.erase(excorner)
		if ex8.enemy_exit_block_step(exactor,ex8.player)!=exorg:failures.append("octant doorway corner "+str(td))
		ex8.cells[excorner]=true
		checks+=1
		ex8.charge_phase="vanish"
		if ex8.enemy_exit_block_step(exactor,ex8.player)!=exorg:failures.append("octant doorway hidden target "+str(td))
		checks+=1
	print("KINDRIA_OCTANT_TERRITORIAL checks=36")

	# Relative opportunities depend on visible support and realistic accuracy.
	var opp_fixture=Rules.new()
	for y in range(1,11):
		for x in range(1,11):opp_fixture.cells[Vector2i(x,y)]=true
	opp_fixture.player=Vector2i(9,9);opp_fixture.stairs=Vector2i(10,10);opp_fixture.relic=Vector2i(10,9);opp_fixture.turns=20;opp_fixture.hp=30
	var opp_actor:Dictionary={"uid":280,"pos":Vector2i(3,4),"hp":30,"max_hp":30,"kind":0,"species":"eelstrix","ecology_role":"scout","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	var opp_target:Dictionary={"uid":1280,"pos":Vector2i(5,4),"hp":4,"max_hp":30,"species":"reef_pup"}
	var opp_support:Dictionary={"uid":1281,"pos":Vector2i(5,5),"hp":30,"max_hp":30,"species":"reef_pup"}
	opp_fixture.enemies.append(opp_actor);opp_fixture.allies.append(opp_target)
	var opp_isolated:float=opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)
	if opp_isolated!=1.25:failures.append("opportunity isolated visible target")
	checks+=1
	opp_fixture.allies.append(opp_support)
	if opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)>=opp_isolated:failures.append("opportunity visible support reduces exposure")
	checks+=1
	opp_support.hp=0
	if opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)!=opp_isolated:failures.append("opportunity defeated support excluded")
	opp_support.hp=30
	checks+=1
	opp_fixture.cells.erase(Vector2i(4,4))
	if opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)!=0.0:failures.append("opportunity hidden target rejected")
	opp_fixture.cells[Vector2i(4,4)]=true
	checks+=1
	var opp_skill:Array=opp_fixture.signature_skill(opp_actor)
	var opp_value:float=opp_fixture.enemy_party_opportunity_value(opp_actor,opp_target,0,opp_skill,false)
	opp_actor["whiffer_turns"]=2
	var opp_low_accuracy:float=opp_fixture.enemy_party_opportunity_value(opp_actor,opp_target,0,opp_skill,false)
	if opp_value<=0.0 or opp_low_accuracy>opp_value*.051:failures.append("opportunity accuracy weights expected and tactical value")
	opp_actor.erase("whiffer_turns")
	checks+=1
	if opp_actor.pp_primary!=12 or int(opp_target.hp)!=4 or not opp_fixture.enemy_actions.is_empty():failures.append("opportunity pure scoring")
	checks+=1
	opp_actor["personality_enabled"]=false
	if opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)!=0.0:failures.append("opportunity legacy exposure gate")
	opp_actor["personality_enabled"]=true
	checks+=1
	opp_target.hp=0
	if opp_fixture.enemy_party_opportunity_value(opp_actor,opp_target,0,opp_skill,false)!=0.0:failures.append("opportunity defeated target excluded")
	opp_target.hp=4
	checks+=1
	opp_fixture.player=Vector2i(6,4)
	if opp_fixture.enemy_target_exposure(opp_actor,opp_target.pos,1280)!=0.0:failures.append("opportunity player and ally provide support")
	checks+=1
	print("KINDRIA_ENEMY_OPPORTUNITY_ENGINE checks=9")

	# Audit the real dispatch order, not just isolated planner scores.
	var audit_combat=Rules.new()
	for y in range(1,10):
		for x in range(1,10):audit_combat.cells[Vector2i(x,y)]=true
	audit_combat.player=Vector2i(5,4);audit_combat.stairs=Vector2i(9,9);audit_combat.relic=Vector2i(9,8);audit_combat.turns=20;audit_combat.hp=1
	var audit_hunter:Dictionary={"uid":290,"pos":Vector2i(3,4),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","signature":"Briar Pounce","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	var audit_friend:Dictionary={"uid":1290,"pos":Vector2i(3,3),"hp":30,"max_hp":30,"species":"reef_pup"}
	audit_combat.enemies.append(audit_hunter);audit_combat.allies.append(audit_friend)
	if not audit_combat.enemy_risk_has_finisher(audit_hunter):failures.append("combat audit credible lethal primary")
	checks+=1
	audit_combat.charge_phase="vanish"
	if audit_combat.enemy_opportunity_eligible(audit_hunter) or audit_combat.enemy_risk_has_finisher(audit_hunter):failures.append("combat audit hidden target no finisher")
	audit_combat.charge_phase=""
	checks+=1
	audit_combat.cells.erase(Vector2i(4,4))
	if audit_combat.enemy_risk_has_finisher(audit_hunter):failures.append("combat audit wall prevents finisher")
	audit_combat.cells[Vector2i(4,4)]=true
	checks+=1
	audit_combat.hp=0
	if audit_combat.enemy_risk_has_finisher(audit_hunter):failures.append("combat audit defeated player no finisher")
	audit_combat.hp=1
	checks+=1
	audit_combat.enemy_turn_actions()
	if audit_combat.hp!=0 or int(audit_friend.hp)!=30 or audit_hunter.pp_primary!=11 or audit_combat.enemy_actions.size()!=1:failures.append("combat audit lethal attack precedes ally diversion")
	checks+=1
	audit_combat.hp=30;audit_combat.player=Vector2i(4,3)
	var audit_supported:float=audit_combat.enemy_target_exposure(audit_hunter,audit_friend.pos,1290)
	audit_combat.charge_phase="vanish"
	if audit_combat.enemy_target_exposure(audit_hunter,audit_friend.pos,1290)<=audit_supported or audit_combat.enemy_target_exposure(audit_hunter,audit_combat.player,-1)!=0.0:failures.append("combat audit hidden player does not provide known support")
	audit_combat.charge_phase=""
	checks+=1
	audit_friend.pos=Vector2i(5,4);audit_combat.cells.erase(Vector2i(4,4))
	if audit_combat.enemy_party_opportunity_value(audit_hunter,audit_friend,0,audit_combat.signature_skill(audit_hunter),false)!=0.0:failures.append("combat audit hidden ally direct scoring rejected")
	checks+=1
	print("KINDRIA_ENEMY_COMBAT_AUDIT checks=7")

	# Shared live contact must not replace last-known target pursuit.
	var living_fixture=Rules.new()
	for y in range(1,9):
		for x in range(1,9):living_fixture.cells[Vector2i(x,y)]=true
	living_fixture.player=Vector2i(4,4);living_fixture.stairs=Vector2i(8,8);living_fixture.relic=Vector2i(8,7);living_fixture.turns=20
	var living_actor:Dictionary={"uid":300,"pos":Vector2i(3,4),"hp":5,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	living_fixture.enemies.append(living_actor)
	living_fixture.player_stages["attack"]=2
	if not living_fixture.enemy_live_contact(living_actor,living_fixture.player) or living_fixture.enemy_retreat_step(living_actor,living_fixture.player)==living_actor.pos:failures.append("living dungeon visible threat")
	checks+=1
	living_fixture.enemy_pursuit_target(living_actor,living_fixture.player)
	living_fixture.charge_phase="vanish";living_fixture.player=Vector2i(4,5)
	if living_fixture.enemy_live_contact(living_actor,living_fixture.player) or living_fixture.enemy_pursuit_target(living_actor,living_fixture.player)!=Vector2i(4,4):failures.append("living dungeon separates memory and live contact")
	checks+=1
	living_fixture.player=Vector2i(4,4)
	if living_fixture.enemy_retreat_step(living_actor,living_fixture.player)!=living_actor.pos or living_fixture.enemy_cautious_spacing_step(living_actor,living_fixture.player)!=living_actor.pos:failures.append("living dungeon hidden survival tactics rejected")
	checks+=1
	living_fixture.shield_turns=2;living_fixture.shield_kind="protect"
	if living_fixture.enemy_counter_protected(living_actor,living_fixture.player):failures.append("living dungeon hidden shield counter rejected")
	checks+=1
	living_fixture.enemy_record_push_pressure(living_actor);living_fixture.enemy_remember_incoming(living_actor,5,"normal")
	if living_actor.has("push_pressure_turn") or living_actor.has("incoming_turn"):failures.append("living dungeon hidden attack observation rejected")
	checks+=1
	living_fixture.charge_phase="";living_fixture.player_boons["decoy"]=2
	if living_fixture.enemy_live_contact(living_actor,living_fixture.player) or living_fixture.enemy_exit_block_step(living_actor,living_fixture.player)!=living_actor.pos:failures.append("living dungeon decoy contact rejected")
	living_fixture.player_boons.clear()
	checks+=1
	living_fixture.hp=0
	if living_fixture.enemy_live_contact(living_actor,living_fixture.player):failures.append("living dungeon defeated player rejected")
	living_fixture.hp=30
	checks+=1
	living_fixture.enemy_record_push_pressure(living_actor);living_fixture.enemy_remember_incoming(living_actor,5,"normal")
	if living_actor.get("push_pressure_turn")!=20 or living_actor.get("incoming_turn")!=20:failures.append("living dungeon real observation restored")
	checks+=1
	print("KINDRIA_LIVING_DUNGEON checks=8")

	var stall_fixture=Rules.new()
	for y in range(1,9):
		for x in range(1,9):stall_fixture.cells[Vector2i(x,y)]=true
	stall_fixture.player=Vector2i(5,4);stall_fixture.stairs=Vector2i(8,8);stall_fixture.relic=Vector2i(8,7);stall_fixture.turns=20
	var stall_actor:Dictionary={"uid":310,"pos":Vector2i(3,5),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	stall_fixture.enemies.append(stall_actor)
	stall_fixture.enemy_record_stall(stall_actor,stall_fixture.player)
	stall_fixture.enemy_record_stall(stall_actor,stall_fixture.player)
	if stall_actor.get("stall_count")!=1:failures.append("unstall one observation per turn")
	checks+=1
	stall_fixture.turns=21;stall_fixture.enemy_record_stall(stall_actor,stall_fixture.player)
	stall_fixture.turns=22
	var stall_step:Vector2i=stall_fixture.enemy_unstall_step(stall_actor,stall_fixture.player)
	if stall_step==stall_actor.pos or not stall_fixture.enemy_ambush_safe_tile(stall_step):failures.append("unstall useful legal detour")
	checks+=1
	if stall_actor.pos!=Vector2i(3,5) or stall_actor.pp_primary!=12 or not stall_fixture.enemy_actions.is_empty():failures.append("unstall pure planning")
	checks+=1
	stall_actor["unstall_turn"]=21
	if stall_fixture.enemy_unstall_step(stall_actor,stall_fixture.player)!=stall_actor.pos:failures.append("unstall retry gate")
	stall_actor.erase("unstall_turn")
	checks+=1
	stall_fixture.shield_kind="protect";stall_fixture.shield_turns=1
	if stall_fixture.enemy_unstall_step(stall_actor,stall_fixture.player)!=stall_actor.pos:failures.append("unstall intentional protection wait")
	stall_fixture.shield_turns=0
	checks+=1
	stall_fixture.charge_phase="vanish"
	if stall_fixture.enemy_unstall_step(stall_actor,stall_fixture.player)!=stall_actor.pos:failures.append("unstall no hidden pursuit")
	stall_fixture.charge_phase=""
	checks+=1
	stall_fixture.turns=24
	if stall_fixture.enemy_unstall_step(stall_actor,stall_fixture.player)!=stall_actor.pos:failures.append("unstall stale observations rejected")
	checks+=1
	# A stalled actor must discover a legal diagonal recovery when cardinal movement is unsafe.
	for us_diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var us_dir:Vector2i=us_diag
		var us8=Rules.new()
		for us_y in range(1,12):
			for us_x in range(1,12):us8.cells[Vector2i(us_x,us_y)]=true
		us8.player=Vector2i(6,6);us8.stairs=Vector2i(11,11);us8.relic=Vector2i(11,10);us8.turns=22;us8.hp=100;us8.max_hp=100
		var us_origin:Vector2i=us8.player+us_dir*3
		var us_first:Vector2i=us8.player+us_dir*2
		var us_post:Vector2i=us8.player+us_dir
		var us_actor:Dictionary={"uid":899,"pos":us_origin,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":us8.player}
		us8.enemies.append(us_actor)
		for us_d in Rules.DIR8:
			if us_d!=-us_dir:us8.player_traps[us_origin+us_d]="snare"
		var us_rng:int=us8.rng.state
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_first:failures.append("octant unstall diagonal two step route "+str(us_dir))
		checks+=1
		if us_actor.pos!=us_origin or us_actor.pp_primary!=0 or us8.rng.state!=us_rng or not us8.enemy_actions.is_empty():failures.append("octant unstall pure plan "+str(us_dir))
		checks+=1
		us8.player_traps[us_first]="snare"
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall trapped route "+str(us_dir))
		us8.player_traps.erase(us_first)
		checks+=1
		var us_corner:Vector2i=us_origin-Vector2i(us_dir.x,0)
		us8.cells.erase(us_corner)
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall strict corner "+str(us_dir))
		us8.cells[us_corner]=true
		checks+=1
		us_actor["unstall_turn"]=21
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall retry guard "+str(us_dir))
		us_actor.erase("unstall_turn")
		checks+=1
		us8.shield_kind="protect";us8.shield_turns=2
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall respects protect "+str(us_dir))
		us8.shield_kind="";us8.shield_turns=0
		checks+=1
		us8.charge_phase="vanish"
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall hidden target "+str(us_dir))
		us8.charge_phase=""
		checks+=1
		us_actor["stall_turn"]=19
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_origin:failures.append("octant unstall stale observation "+str(us_dir))
		us_actor["stall_turn"]=21
		checks+=1
		us_actor.pos=us_first
		if us8.enemy_unstall_step(us_actor,us8.player,false)!=us_post:failures.append("octant unstall next diagonal attack post "+str(us_dir))
		checks+=1
	print("KINDRIA_OCTANT_UNSTALL checks=36")
	# Compare local tile memoization to the uncached reference, including mutations.
	var opt_checks:int=0
	var opt_hits:int=0
	var opt_ref:int=0
	for opt_dir in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var opt8=Rules.new()
		for opt_y in range(1,14):
			for opt_x in range(1,14):opt8.cells[Vector2i(opt_x,opt_y)]=true
		opt8.player=Vector2i(7,7);opt8.stairs=Vector2i(13,13);opt8.relic=Vector2i(13,12);opt8.turns=22;opt8.hp=100;opt8.max_hp=100
		var opt_origin:Vector2i=opt8.player+opt_dir*3
		var opt_actor:Dictionary={"uid":906,"pos":opt_origin,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":opt8.player}
		opt8.enemies.append(opt_actor)
		for opt_d in Rules.DIR8:opt8.player_traps[opt8.player+opt_d]="snare"
		var opt_rng:int=opt8.rng.state
		for opt_case in range(4):
			if opt_case==1:opt8.player_traps.erase(opt8.player+opt_dir)
			if opt_case==2:opt8.enemies.append({"uid":907,"pos":opt8.player+opt_dir,"hp":30,"kind":0})
			if opt_case==3:
				opt8.enemies.pop_back();opt8.player_traps[opt8.player+opt_dir]="snare"
				opt8.cells.erase(opt_origin-Vector2i(opt_dir.x,0))
			var opt_work:Dictionary={"tile_checks":0,"tile_hits":0}
			var opt_reference:Dictionary={"tile_checks":0,"tile_hits":0}
			var opt_result:Vector2i=opt8.enemy_unstall_step(opt_actor,opt8.player,false,true,opt_work)
			var opt_expected:Vector2i=opt8.enemy_unstall_step(opt_actor,opt8.player,false,false,opt_reference)
			if opt_result!=opt_expected:failures.append("octant recovery memo parity "+str(opt_dir)+":"+str(opt_case))
			checks+=1
			if int(opt_work.tile_checks)>int(opt_reference.tile_checks) or int(opt_work.tile_checks)+int(opt_work.tile_hits)!=int(opt_reference.tile_checks):failures.append("octant recovery memo work parity "+str(opt_dir)+":"+str(opt_case))
			checks+=1
			opt_checks+=int(opt_work.tile_checks);opt_hits+=int(opt_work.tile_hits);opt_ref+=int(opt_reference.tile_checks)
		if opt_actor.pos!=opt_origin or opt_actor.pp_primary!=0 or opt8.rng.state!=opt_rng or not opt8.enemy_actions.is_empty():failures.append("octant recovery memo purity "+str(opt_dir))
		checks+=1
	if opt_hits<=0 or opt_checks>=opt_ref:failures.append("octant recovery memo must eliminate redundant checks")
	checks+=1
	print("KINDRIA_RECOVERY_MEMO checks=37 optimized_tiles=",opt_checks," reference_tiles=",opt_ref," reused=",opt_hits)
	# The recovery snapshot is rebuilt on every call, including moved and dead
	# allies, occupied enemy tiles, walls and traps. Compare the same planner
	# with its original live linear occupancy scans.
	var ce70_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"recovery_snapshot_builds":0}
	var ce70_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"recovery_snapshot_builds":0}
	var ce70_cases:int=0
	var ce71_fast:Dictionary={"recovery_los_checks":0,"recovery_los_hits":0}
	var ce71_ref:Dictionary={"recovery_los_checks":0,"recovery_los_hits":0}
	for ce70_dir in Rules.DIR8:
		var ce70=Rules.new()
		for ce70_y in range(1,14):
			for ce70_x in range(1,14):ce70.cells[Vector2i(ce70_x,ce70_y)]=true
		ce70.player=Vector2i(7,7);ce70.stairs=Vector2i(13,13);ce70.relic=Vector2i(13,12);ce70.turns=22;ce70.hp=100;ce70.max_hp=100
		var ce70_origin:Vector2i=ce70.player+ce70_dir*2
		var ce70_actor:Dictionary={"uid":700,"pos":ce70_origin,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":ce70.player}
		var ce70_peer:Dictionary={"uid":701,"pos":ce70.player+ce70_dir,"hp":30,"kind":0,"species":"rootgnawer","pp_primary":0,"pp_secondary":0}
		var ce70_ally:Dictionary={"uid":702,"pos":ce70.player+Vector2i(0,1),"hp":20}
		ce70.enemies.append(ce70_actor);ce70.enemies.append(ce70_peer);ce70.allies.append(ce70_ally)
		var ce70_rng:int=ce70.rng.state
		for ce70_legacy in [false,true]:
			ce70.ai_legacy_cardinal_replay=ce70_legacy
			for ce70_mode in range(6):
				ce70_ally.hp=0 if ce70_mode==1 else 20
				ce70_ally.pos=ce70.player+Vector2i(1,0) if ce70_mode==2 else ce70.player+Vector2i(0,1)
				ce70_peer.pos=ce70.player+Vector2i(-1,0) if ce70_mode==3 else ce70.player+ce70_dir
				if ce70_mode==4:ce70.traps[ce70.player+Vector2i(1,1)]="snare"
				if ce70_mode==5:ce70.cells.erase(ce70.player+Vector2i(1,0))
				var ce70_actual:Vector2i=ce70.enemy_unstall_step(ce70_actor,ce70.player,false,true,ce70_fast,true)
				var ce71_actual:Vector2i=ce70.enemy_unstall_step(ce70_actor,ce70.player,false,true,ce71_fast,true,true)
				var ce71_expected:Vector2i=ce70.enemy_unstall_step(ce70_actor,ce70.player,false,true,ce71_ref,true,false)
				if ce71_actual!=ce71_expected or ce71_actual!=ce70_actual:failures.append("recovery fixed target visibility exact parity")
				checks+=1
				var ce70_expected:Vector2i=ce70.enemy_unstall_step(ce70_actor,ce70.player,false,true,ce70_ref,false)
				if ce70_actual!=ce70_expected:failures.append("recovery fresh occupancy exact step parity")
				if ce70_actual!=ce70_origin and not ce70.step_clear(ce70_origin,ce70_actual-ce70_origin):failures.append("recovery fresh occupancy legal edge")
				ce70_cases+=1;checks+=1
				ce70.traps.clear();ce70.cells[ce70.player+Vector2i(1,0)]=true
		if ce70_actor.pos!=ce70_origin or ce70_actor.pp_primary!=0 or ce70.rng.state!=ce70_rng or not ce70.enemy_actions.is_empty():failures.append("recovery snapshot purity")
		checks+=1
	if int(ce70_fast.occupancy_reads)<=0 or int(ce70_fast.occupancy_scans)!=0 or int(ce70_fast.occupancy_reads)!=int(ce70_ref.occupancy_scans) or int(ce70_fast.recovery_snapshot_builds)<=0:failures.append("recovery occupancy scan elimination")
	checks+=1
	print("KINDRIA_RECOVERY_OCCUPANCY cases=%d reads=%d scans=%d/%d snapshots=%d"%[ce70_cases,int(ce70_fast.occupancy_reads),int(ce70_fast.occupancy_scans),int(ce70_ref.occupancy_scans),int(ce70_fast.recovery_snapshot_builds)])
	if int(ce71_fast.recovery_los_hits)<=0 or int(ce71_fast.recovery_los_checks)>=int(ce71_ref.recovery_los_checks) or int(ce71_fast.recovery_los_checks)+int(ce71_fast.recovery_los_hits)!=int(ce71_ref.recovery_los_checks):failures.append("recovery visibility work parity")
	checks+=1
	# Both positive and negative visibility must be local to a single search.
	var ce71_wall=Rules.new()
	for ce71_x in range(1,5):ce71_wall.cells[Vector2i(ce71_x,1)]=true
	var ce71_visible:Dictionary={}
	var ce71_a:=Vector2i(1,1)
	var ce71_b:=Vector2i(4,1)
	if not ce71_wall.enemy_recovery_visible(ce71_a,ce71_b,ce71_visible):failures.append("recovery visibility open corridor")
	checks+=1
	ce71_wall.cells.erase(Vector2i(2,1))
	if ce71_wall.enemy_recovery_visible(ce71_a,ce71_b,{}):failures.append("recovery visibility wall refresh")
	checks+=1
	ce71_wall.cells[Vector2i(2,1)]=true
	if not ce71_wall.enemy_recovery_visible(ce71_a,ce71_b,{}):failures.append("recovery visibility reopened corridor")
	checks+=1
	print("KINDRIA_RECOVERY_VISIBILITY cases=%d checks=%d/%d hits=%d"%[ce70_cases,int(ce71_fast.recovery_los_checks),int(ce71_ref.recovery_los_checks),int(ce71_fast.recovery_los_hits)])
	# Three-step detour around a friendly frontline; no learned move is available.
	var detour_fixture=Rules.new()
	detour_fixture.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(2,7):
		for x in range(1,7):detour_fixture.cells[Vector2i(x,y)]=true
	detour_fixture.player=Vector2i(4,4);detour_fixture.stairs=Vector2i(6,6);detour_fixture.relic=Vector2i(6,5);detour_fixture.turns=22
	var detour_actor:Dictionary={"uid":311,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":Vector2i(4,4)}
	detour_fixture.enemies.append(detour_actor)
	detour_fixture.enemies.append({"uid":312,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"rootgnawer","pp_primary":0,"pp_secondary":0})
	detour_fixture.enemies.append({"uid":313,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"rootgnawer","pp_primary":0,"pp_secondary":0})
	# One recent stall is enough only for a concrete visible opening.
	detour_actor["stall_count"]=1
	if not detour_fixture.enemy_open_frontline_detour(detour_actor,detour_fixture.player) or detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=Vector2i(2,5):failures.append("early detour uses open crowded frontline")
	checks+=1
	detour_actor["unstall_turn"]=21
	if detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("early detour respects cooldown")
	checks+=1
	detour_actor.erase("unstall_turn")
	var held_peer:Dictionary=detour_fixture.enemies.pop_back()
	if detour_fixture.enemy_open_frontline_detour(detour_actor,detour_fixture.player) or detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("early detour needs crowded frontline")
	checks+=1
	detour_fixture.enemies.append(held_peer)
	detour_fixture.shield_kind="protect";detour_fixture.shield_turns=1
	if detour_fixture.enemy_open_frontline_detour(detour_actor,detour_fixture.player) or detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("early detour respects protect")
	checks+=1
	detour_fixture.shield_kind="";detour_fixture.shield_turns=0
	detour_actor["stall_count"]=2
	var detour_result:Vector2i=detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)
	if detour_result!=Vector2i(2,5):failures.append("unstall extended friendly frontline detour")
	checks+=1
	if detour_actor.pos!=Vector2i(2,4) or detour_actor.pp_primary!=0 or not detour_fixture.enemy_actions.is_empty():failures.append("unstall extended plan purity")
	checks+=1
	detour_fixture.traps[Vector2i(2,5)]="snare"
	detour_fixture.traps[Vector2i(2,3)]="snare"
	detour_fixture.traps[Vector2i(1,4)]="snare"
	if detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("unstall extended no safe exits")
	checks+=1
	# A visible frontline opening requires a four-step detour, not another idle turn.
	detour_fixture.traps.clear()
	detour_actor.pos=Vector2i(1,4);detour_actor["stall_count"]=1
	detour_fixture.traps[Vector2i(1,3)]="snare"
	detour_fixture.traps[Vector2i(2,4)]="snare"
	var four_step:Vector2i=detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)
	if four_step!=Vector2i(1,5):failures.append("early detour four step visible opening")
	checks+=1
	if detour_actor.pos!=Vector2i(1,4) or detour_actor.pp_primary!=0 or not detour_fixture.enemy_actions.is_empty():failures.append("early four step detour remains pure")
	checks+=1
	detour_fixture.traps[Vector2i(2,5)]="snare"
	if detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("early four step detour rejects unsafe longer route")
	checks+=1
	detour_fixture.traps.erase(Vector2i(2,5))
	detour_fixture.charge_phase="vanish"
	if detour_fixture.enemy_unstall_step(detour_actor,detour_fixture.player)!=detour_actor.pos:failures.append("early four step detour rejects hidden player")
	checks+=1
	detour_fixture.charge_phase=""
	# A reserve is justified only by a complete, live friendly frontline.
	var ring_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):ring_fixture.cells[Vector2i(x,y)]=true
	ring_fixture.player=Vector2i(4,4);ring_fixture.stairs=Vector2i(7,7);ring_fixture.relic=Vector2i(7,6);ring_fixture.turns=22
	var ring_actor:Dictionary={"uid":330,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	ring_fixture.enemies.append(ring_actor)
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		ring_fixture.enemies.append({"uid":330+ring_fixture.enemies.size(),"pos":ring_fixture.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	if ring_fixture.enemy_encircled_frontline(ring_actor,ring_fixture.player):failures.append("four cardinal guards leave diagonal openings")
	checks+=1
	for d in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		ring_fixture.enemies.append({"uid":330+ring_fixture.enemies.size(),"pos":ring_fixture.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	if not ring_fixture.enemy_encircled_frontline(ring_actor,ring_fixture.player):failures.append("reserve complete live frontline")
	checks+=1
	ring_fixture.enemies[1]["sleep_turns"]=2
	if ring_fixture.enemy_encircled_frontline(ring_actor,ring_fixture.player):failures.append("reserve sleeping peer cannot justify hold")
	checks+=1
	ring_fixture.enemies[1].erase("sleep_turns")
	ring_actor["reserve_hold_turn"]=21;ring_actor["reserve_hold_target"]=ring_fixture.player;ring_actor["unstall_turn"]=21
	ring_fixture.enemies.remove_at(1)
	if ring_fixture.enemy_encircled_frontline(ring_actor,ring_fixture.player) or ring_fixture.enemy_unstall_step(ring_actor,ring_fixture.player)!=Vector2i(3,4):failures.append("reserve immediately exploits opening")
	checks+=1
	if ring_actor.pos!=Vector2i(2,4) or ring_actor.pp_primary!=0 or not ring_fixture.enemy_actions.is_empty():failures.append("reserve reentry planning purity")
	checks+=1
	ring_fixture.turns=24
	if ring_fixture.enemy_unstall_step(ring_actor,ring_fixture.player)!=ring_actor.pos:failures.append("reserve stale reentry rejected")
	checks+=1
	# Real dispatch, not a synthetic call to the reserve planner.
	ring_fixture.turns=30;ring_fixture.hp=10000;ring_fixture.max_hp=10000;ring_fixture.belly_tenths=1000
	ring_actor.erase("reserve_hold_turn");ring_actor.erase("reserve_hold_target");ring_actor.erase("unstall_turn")
	ring_actor["pp_support"]=0;ring_actor["pp_control"]=0
	ring_fixture.enemies.insert(1,{"uid":331,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0})
	for peer in ring_fixture.enemies:
		peer["pp_support"]=0;peer["pp_control"]=0
	ring_fixture.enemy_turn_actions()
	if int(ring_actor.get("reserve_hold_turn",-1))!=ring_fixture.turns or int(ring_actor.get("stall_count",0))!=1 or ring_actor.pos!=Vector2i(2,4):failures.append("reserve records verified first blocked turn")
	checks+=1
	# A shielded turn must not become new evidence of blocked pursuit.
	ring_fixture.shield_kind="protect";ring_fixture.shield_turns=1
	var first_hold:int=ring_fixture.turns
	ring_fixture.enemy_turn_actions()
	if int(ring_actor.get("reserve_hold_turn",-1))!=first_hold or int(ring_actor.get("stall_turn",-1))!=first_hold:failures.append("reserve protect wait does not refresh pursuit evidence")
	checks+=1
	ring_fixture.shield_kind="";ring_fixture.shield_turns=0
	ring_fixture.enemy_turn_actions()
	if int(ring_actor.get("reserve_hold_turn",-1))!=ring_fixture.turns or ring_actor.pos!=Vector2i(2,4):failures.append("reserve live dispatcher holds closed ring")
	checks+=1
	ring_fixture.enemies.remove_at(1)
	var previous_turn:int=ring_fixture.turns
	ring_fixture.enemy_turn_actions()
	var reserve_actions:int=0
	for action in ring_fixture.enemy_actions:
		if int(action.get("uid",-1))==330:reserve_actions+=1
	if ring_actor.pos!=Vector2i(3,4) or reserve_actions!=1 or ring_fixture.turns!=previous_turn+1:failures.append("reserve live dispatcher reenters on next turn")
	checks+=1
	if ring_actor.has("reserve_hold_turn") or ring_actor.pp_primary!=0:failures.append("reserve live dispatcher clears hold without spending PP")
	checks+=1
	# A wall-assisted frontline has fewer walkable cardinal entrances.
	var wall_ring=Rules.new()
	for y in range(1,8):
		for x in range(1,8):wall_ring.cells[Vector2i(x,y)]=true
	wall_ring.player=Vector2i(1,4);wall_ring.stairs=Vector2i(7,7);wall_ring.relic=Vector2i(7,6);wall_ring.turns=22
	var wall_reserve:Dictionary={"uid":340,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	wall_ring.enemies.append(wall_reserve)
	for d in [Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,-1),Vector2i(1,1)]:
		wall_ring.enemies.append({"uid":340+wall_ring.enemies.size(),"pos":wall_ring.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	if not wall_ring.enemy_encircled_frontline(wall_reserve,wall_ring.player):failures.append("reserve wall assisted frontline")
	checks+=1
	wall_ring.enemies.remove_at(1)
	wall_ring.traps[Vector2i(2,4)]="snare"
	if wall_ring.enemy_encircled_frontline(wall_reserve,wall_ring.player):failures.append("reserve trap not a wall")
	checks+=1
	wall_ring.traps.clear()
	wall_reserve["reserve_hold_turn"]=21;wall_reserve["reserve_hold_target"]=wall_ring.player
	if wall_ring.enemy_unstall_step(wall_reserve,wall_ring.player)!=Vector2i(2,4):failures.append("reserve wall frontline opening")
	checks+=1
	wall_ring.enemies.remove_at(2)
	wall_ring.cells.erase(Vector2i(1,5))
	wall_ring.cells.erase(Vector2i(2,4))
	if wall_ring.enemy_encircled_frontline(wall_reserve,wall_ring.player):failures.append("reserve wall alone insufficient")
	checks+=1
	# A blocked player route does not make a visible opposing ally irrelevant.
	var party_recovery=Rules.new()
	party_recovery.ai_legacy_cardinal_replay=true # Archived exact cardinal expectations.
	for y in range(1,8):
		for x in range(1,8):party_recovery.cells[Vector2i(x,y)]=true
	party_recovery.player=Vector2i(4,4);party_recovery.stairs=Vector2i(7,7);party_recovery.relic=Vector2i(7,6);party_recovery.turns=22
	var party_reserve:Dictionary={"uid":350,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":Vector2i(4,4)}
	party_recovery.enemies.append(party_reserve)
	party_recovery.allies.append({"uid":1000,"pos":Vector2i(2,1),"hp":30,"max_hp":30})
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=Vector2i(2,3):failures.append("party recovery visible ally shortest post")
	checks+=1
	if party_reserve.pos!=Vector2i(2,4) or party_reserve.pp_primary!=0 or not party_recovery.enemy_actions.is_empty():failures.append("party recovery pure planning")
	checks+=1
	party_recovery.cells.erase(Vector2i(2,3))
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party recovery no hidden ally pursuit")
	checks+=1
	party_recovery.cells[Vector2i(2,3)]=true
	party_recovery.allies[0].hp=0
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party recovery ignores defeated ally")
	checks+=1
	party_recovery.allies[0].hp=30
	for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:party_recovery.traps[party_reserve.pos+d]="snare"
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party recovery avoids trapped exits")
	checks+=1
	party_recovery.traps.clear()
	party_reserve["boss_tactical"]=true
	if party_recovery.enemy_party_pursuit_allowed(party_reserve,false) or party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party recovery preserves boss tactics")
	checks+=1
	party_reserve.erase("boss_tactical")
	if party_recovery.enemy_party_pursuit_allowed(party_reserve,true):failures.append("party recovery preserves finishing priority")
	checks+=1
	if not party_recovery.enemy_party_pursuit_allowed(party_reserve,false) or party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=Vector2i(2,3):failures.append("party recovery shared ordinary eligibility")
	checks+=1
	party_recovery.allies.clear()
	if party_recovery.enemy_party_pursuit_allowed(party_reserve,false) or party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party recovery no opposing allies")
	checks+=1
	# Compare the indexed basic-attack posts with the original per-node
	# target loop. Keep cardinal recovery semantics and the FIFO node cap.
	var ce73_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"party_post_build_checks":0,"party_post_lookups":0,"party_snapshot_builds":0}
	var ce73_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"party_target_checks":0}
	var ce73_cases:int=0
	var ce73_moves:int=0
	for ce73_axis in Rules.DIR:
		var ce73=Rules.new()
		for ce73_y in range(1,14):
			for ce73_x in range(1,14):ce73.cells[Vector2i(ce73_x,ce73_y)]=true
		ce73.player=Vector2i(7,7);ce73.stairs=Vector2i(13,13);ce73.relic=Vector2i(13,12);ce73.turns=22
		var ce73_side:=Vector2i(-ce73_axis.y,ce73_axis.x)
		var ce73_origin:Vector2i=ce73.player+ce73_axis*2
		var ce73_actor:Dictionary={"uid":731,"pos":ce73_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":ce73.player}
		var ce73_ally:Dictionary={"uid":732,"pos":ce73_origin+ce73_side*3,"hp":30,"max_hp":30}
		var ce73_other:Dictionary={"uid":733,"pos":ce73.player+ce73_side,"hp":30,"max_hp":30}
		ce73.enemies.append(ce73_actor);ce73.allies.append(ce73_ally);ce73.allies.append(ce73_other)
		var ce73_rng:int=ce73.rng.state
		for ce73_stalls in [1,2]:
			ce73_actor["stall_count"]=ce73_stalls
			for ce73_mask in range(16):
				ce73_ally.hp=0 if (ce73_mask & 1)!=0 else 30
				ce73_other.hp=0 if (ce73_mask & 2)!=0 else 30
				if (ce73_mask & 4)!=0:ce73.traps[ce73_origin+ce73_side]="snare"
				if (ce73_mask & 8)!=0:ce73.cells.erase(ce73_origin+ce73_side*2)
				var ce73_actual:Vector2i=ce73.enemy_unstall_party_step(ce73_actor,ce73.player,true,ce73_fast)
				var ce73_expected:Vector2i=ce73.enemy_unstall_party_step(ce73_actor,ce73.player,false,ce73_ref)
				if ce73_actual!=ce73_expected:failures.append("party indexed attack post exact parity")
				if ce73_actual!=ce73_origin:
					ce73_moves+=1
					if not ce73.step_clear(ce73_origin,ce73_actual-ce73_origin) or not ce73.enemy_ambush_safe_tile(ce73_actual):failures.append("party indexed attack post legal step")
				ce73_cases+=1;checks+=1
				ce73.traps.clear();ce73.cells[ce73_origin+ce73_side*2]=true
		if ce73_actor.pos!=ce73_origin or ce73_actor.pp_primary!=0 or ce73.rng.state!=ce73_rng or not ce73.enemy_actions.is_empty():failures.append("party indexed attack post purity")
		checks+=1
	if ce73_moves<=0 or int(ce73_fast.occupancy_reads)<=0 or int(ce73_fast.occupancy_scans)!=0 or int(ce73_fast.occupancy_reads)!=int(ce73_ref.occupancy_scans):failures.append("party recovery occupancy work")
	checks+=1
	if int(ce73_fast.party_post_build_checks)<=0 or int(ce73_fast.party_post_lookups)<=0 or int(ce73_ref.party_target_checks)<=0:failures.append("party recovery indexed post coverage")
	checks+=1
	print("KINDRIA_PARTY_RECOVERY_CONTEXT cases=%d moves=%d scans=%d/%d snapshots=%d post_build=%d lookups=%d reference_targets=%d"%[ce73_cases,ce73_moves,int(ce73_fast.occupancy_scans),int(ce73_ref.occupancy_scans),int(ce73_fast.party_snapshot_builds),int(ce73_fast.party_post_build_checks),int(ce73_fast.party_post_lookups),int(ce73_ref.party_target_checks)])
	# Early party recovery requires a visible opposing frontline guard.
	party_reserve["stall_count"]=1
	party_recovery.allies.append({"uid":1001,"pos":Vector2i(4,3),"hp":30,"max_hp":30})
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=Vector2i(2,3):failures.append("party early visible frontline guard")
	checks+=1
	party_recovery.allies[0].pos=Vector2i(2,1)
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party early rejects unrelated ally")
	checks+=1
	party_recovery.allies[0].pos=Vector2i(4,3)
	party_recovery.cells.erase(Vector2i(3,3))
	if not party_recovery.enemy_live_contact(party_reserve,party_recovery.player) or party_recovery.enemy_line_of_sight(party_reserve.pos,party_recovery.allies[0].pos) or party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party early rejects unseen guard while player stays visible")
	checks+=1
	party_recovery.cells[Vector2i(3,3)]=true
	party_recovery.shield_kind="protect";party_recovery.shield_turns=1
	if party_recovery.enemy_unstall_party_step(party_reserve,party_recovery.player)!=party_reserve.pos:failures.append("party early preserves protect hold")
	checks+=1
	party_recovery.shield_kind="";party_recovery.shield_turns=0
	if party_reserve.pos!=Vector2i(2,4) or party_reserve.pp_primary!=0 or not party_recovery.enemy_actions.is_empty():failures.append("party early recovery planning purity")
	checks+=1
	party_recovery.allies.clear()
	# A cardinally trapped actor can still use a legal diagonal to reach a
	# visible opposing ally. The normal dispatcher must execute that strike.
	var ce74_cases:int=0
	for ce74_dir in [Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ce74=Rules.new()
		for ce74_y in range(1,14):
			for ce74_x in range(1,14):ce74.cells[Vector2i(ce74_x,ce74_y)]=true
		var ce74_origin:=Vector2i(7,7)
		var ce74_post:Vector2i=ce74_origin+ce74_dir
		ce74.player=ce74_origin-ce74_dir*2;ce74.stairs=Vector2i(13,13);ce74.relic=Vector2i(13,12);ce74.turns=22;ce74.hp=100;ce74.max_hp=100
		var ce74_actor:Dictionary={"uid":741,"pos":ce74_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":2,"stall_turn":21,"stall_target":ce74.player}
		var ce74_ally:Dictionary={"uid":742,"pos":ce74_origin+ce74_dir*2,"hp":30,"max_hp":30}
		ce74.enemies.append(ce74_actor);ce74.allies.append(ce74_ally)
		for ce74_d in Rules.DIR8:
			if ce74_d!=ce74_dir:ce74.traps[ce74_origin+ce74_d]="snare"
		var ce74_rng:int=ce74.rng.state
		if ce74.enemy_unstall_party_step(ce74_actor,ce74.player)!=ce74_post:failures.append("party diagonal only safe recovery")
		checks+=1
		if ce74.enemy_unstall_party_step(ce74_actor,ce74.player,false)!=ce74_post:failures.append("party diagonal indexed reference parity")
		checks+=1
		ce74.ai_legacy_cardinal_replay=true
		if ce74.enemy_unstall_party_step(ce74_actor,ce74.player)!=ce74_origin:failures.append("party recovery preserves legacy cardinal")
		checks+=1
		ce74.ai_legacy_cardinal_replay=false
		var ce74_corner:Vector2i=ce74_origin+Vector2i(ce74_dir.x,0)
		ce74.cells.erase(ce74_corner)
		if ce74.enemy_unstall_party_step(ce74_actor,ce74.player)!=ce74_origin:failures.append("party recovery rejects blocked diagonal corner")
		checks+=1
		ce74.cells[ce74_corner]=true
		if ce74_actor.pos!=ce74_origin or ce74_actor.pp_primary!=0 or ce74.rng.state!=ce74_rng or not ce74.enemy_actions.is_empty():failures.append("party diagonal planner purity")
		checks+=1
		# Apply the planned movement as a separate turn before attacking.
		ce74_actor.pos=ce74_post;ce74.turns+=1
		var ce74_plan:Dictionary=ce74.enemy_party_approach_plan(ce74_actor)
		if ce74_plan.get("gap",0)!=1 or ce74_plan.get("step")!=ce74_post:failures.append("party diagonal real dispatcher target")
		checks+=1
		if not ce74.enemy_target_ally(0) or int(ce74_ally.hp)>=30 or ce74.enemy_actions.size()!=1 or ce74_actor.pp_primary!=0 or ce74_actor.pos!=ce74_post:failures.append("party diagonal real basic strike")
		checks+=1
		ce74_cases+=7
	print("KINDRIA_PARTY_DIAGONAL_RECOVERY checks=%d"%ce74_cases)
	# Compare memoized geometry against the underlying pure queries.
	var memo_peers:Array[Dictionary]=[]
	for other in ring_fixture.enemies:
		if ring_fixture.enemy_squad_partner(ring_actor,other):memo_peers.append(other)
	var memo_lanes:Dictionary={}
	var memo_attacks:Dictionary={}
	for y in range(2,6):
		for x in range(2,6):
			var q:=Vector2i(x,y)
			var blocked:bool=false
			for other in memo_peers:
				if ring_fixture.enemy_relief_blocks_lane(other,q,ring_fixture.player):blocked=true;break
			var expected:bool=ring_fixture.distance(q,ring_fixture.player)<=ring_fixture.enemy_awareness(ring_actor) and ring_fixture.enemy_line_of_sight(q,ring_fixture.player) and ring_fixture.enemy_strategy_attack_tile(ring_actor,q,ring_fixture.player)
			if ring_fixture.enemy_recovery_lane_blocked(memo_peers,q,ring_fixture.player,memo_lanes)!=blocked or ring_fixture.enemy_recovery_lane_blocked(memo_peers,q,ring_fixture.player,memo_lanes)!=blocked:failures.append("recovery memo lane equivalence")
			checks+=1
			if ring_fixture.enemy_recovery_attack_tile(ring_actor,q,ring_fixture.player,memo_attacks)!=expected or ring_fixture.enemy_recovery_attack_tile(ring_actor,q,ring_fixture.player,memo_attacks)!=expected:failures.append("recovery memo attack equivalence")
			checks+=1
	if memo_lanes.size()!=16 or memo_attacks.size()!=16:failures.append("recovery memo one entry per tile")
	checks+=1
	# A sleeping peer obstructs movement but does not qualify as an active reserve guard.
	var congestion=Rules.new()
	for y in range(1,8):
		for x in range(1,8):congestion.cells[Vector2i(x,y)]=true
	congestion.player=Vector2i(4,4);congestion.stairs=Vector2i(7,7);congestion.relic=Vector2i(7,6);congestion.turns=22
	var waiting:Dictionary={"uid":360,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	congestion.enemies.append(waiting)
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		congestion.enemies.append({"uid":360+congestion.enemies.size(),"pos":congestion.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	congestion.enemies[1]["sleep_turns"]=2
	if not congestion.enemy_occupied_frontline(waiting,congestion.player) or congestion.enemy_encircled_frontline(waiting,congestion.player):failures.append("physical congestion distinct from active ring")
	checks+=1
	waiting["congestion_hold_turn"]=21;waiting["congestion_hold_target"]=congestion.player;waiting["unstall_turn"]=21
	congestion.enemies.remove_at(1)
	if congestion.enemy_occupied_frontline(waiting,congestion.player) or congestion.enemy_unstall_step(waiting,congestion.player)!=Vector2i(3,4):failures.append("physical congestion vacancy immediate recovery")
	checks+=1
	if waiting.pos!=Vector2i(2,4) or waiting.pp_primary!=0 or not congestion.enemy_actions.is_empty():failures.append("physical congestion planning purity")
	checks+=1
	congestion.turns=24
	if congestion.enemy_unstall_step(waiting,congestion.player)!=waiting.pos:failures.append("physical congestion stale hold")
	checks+=1
	# A recently observed escape invalidates the old reserve formation.
	var escape_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):escape_fixture.cells[Vector2i(x,y)]=true
	escape_fixture.player=Vector2i(4,5);escape_fixture.stairs=Vector2i(7,7);escape_fixture.relic=Vector2i(7,6);escape_fixture.turns=22
	var escape_actor:Dictionary={"uid":370,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"reserve_hold_turn":21,"reserve_hold_target":Vector2i(4,4),"unstall_turn":21}
	escape_fixture.enemies.append(escape_actor)
	var escape_step:Vector2i=escape_fixture.enemy_unstall_step(escape_actor,escape_fixture.player)
	if escape_step==escape_actor.pos or not escape_fixture.enemy_ambush_safe_tile(escape_step):failures.append("reserve observed escape reentry")
	checks+=1
	escape_actor.erase("reserve_hold_turn");escape_actor.erase("reserve_hold_target")
	escape_actor["congestion_hold_turn"]=21;escape_actor["congestion_hold_target"]=Vector2i(4,4)
	if escape_fixture.enemy_unstall_step(escape_actor,escape_fixture.player)!=escape_step:failures.append("congestion observed escape reentry")
	checks+=1
	escape_fixture.charge_phase="vanish"
	if escape_fixture.enemy_unstall_step(escape_actor,escape_fixture.player)!=escape_actor.pos:failures.append("reserve escape no hidden tracking")
	checks+=1
	escape_fixture.charge_phase=""
	escape_fixture.turns=24
	if escape_fixture.enemy_unstall_step(escape_actor,escape_fixture.player)!=escape_actor.pos:failures.append("reserve escape expired observation")
	checks+=1
	escape_fixture.turns=22;escape_actor["congestion_hold_target"]=Vector2i(7,7)
	if escape_fixture.enemy_unstall_step(escape_actor,escape_fixture.player)!=escape_actor.pos:failures.append("reserve distant escape no stale shortcut")
	checks+=1
	# Expiration is independent of the next selected action.
	escape_fixture.turns=22
	escape_actor["reserve_hold_turn"]=20;escape_actor["reserve_hold_target"]=Vector2i(4,4)
	escape_actor["congestion_hold_turn"]=19;escape_actor["congestion_hold_target"]=Vector2i(4,4)
	escape_fixture.enemy_expire_frontline_holds(escape_actor)
	if not escape_actor.has("reserve_hold_turn") or escape_actor.has("congestion_hold_turn") or escape_actor.has("congestion_hold_target"):failures.append("frontline holds independent expiry")
	checks+=1
	escape_fixture.turns=23
	escape_actor["sleep_turns"]=2
	escape_fixture.enemy_expire_frontline_holds(escape_actor)
	if escape_actor.has("reserve_hold_turn") or escape_actor.has("reserve_hold_target"):failures.append("frontline holds expire during sleep")
	checks+=1
	escape_actor["reserve_hold_turn"]=24;escape_actor["reserve_hold_target"]=Vector2i(4,4)
	escape_fixture.enemy_expire_frontline_holds(escape_actor)
	if escape_actor.has("reserve_hold_turn") or escape_actor.has("reserve_hold_target"):failures.append("frontline future timestamp rejected")
	checks+=1
	# Any completed action consumes stale formation evidence, including
	# branches that bypass the standard pursuit movement dispatcher.
	escape_fixture.turns=22
	escape_actor.erase("sleep_turns")
	escape_actor["reserve_hold_turn"]=21;escape_actor["reserve_hold_target"]=Vector2i(4,4)
	escape_actor["congestion_hold_turn"]=21;escape_actor["congestion_hold_target"]=Vector2i(4,4)
	var untouched:Dictionary={"uid":371,"pos":Vector2i(6,4),"hp":30,"reserve_hold_turn":21,"reserve_hold_target":Vector2i(4,4)}
	escape_fixture.enemies.append(untouched)
	escape_fixture.enemy_actions.append({"uid":370,"phase":"attack","from":escape_actor.pos,"to":escape_fixture.player})
	escape_fixture.enemy_clear_acted_frontline_holds()
	if escape_actor.has("reserve_hold_turn") or escape_actor.has("congestion_hold_turn") or escape_actor.has("reserve_hold_target") or escape_actor.has("congestion_hold_target"):failures.append("frontline action consumes hold state")
	checks+=1
	if not untouched.has("reserve_hold_turn"):failures.append("frontline action preserves other reserve")
	checks+=1
	escape_fixture.enemy_actions.clear()
	escape_actor["reserve_hold_turn"]=21;escape_actor["reserve_hold_target"]=Vector2i(4,4)
	escape_fixture.enemy_actions.append({"uid":370,"phase":"move","from":escape_actor.pos,"to":Vector2i(3,4)})
	escape_fixture.enemy_clear_acted_frontline_holds()
	if escape_actor.has("reserve_hold_turn") or escape_actor.has("reserve_hold_target"):failures.append("frontline movement consumes hold")
	checks+=1
	if escape_actor.pos!=Vector2i(2,4) or escape_actor.pp_primary!=0 or escape_fixture.enemy_actions.size()!=1:failures.append("frontline cleanup does not execute actions")
	checks+=1
	# Immediate adjacent opportunities must not wait for the long recovery timer.
	var immediate=Rules.new()
	immediate.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(1,8):
		for x in range(1,8):immediate.cells[Vector2i(x,y)]=true
	immediate.player=Vector2i(4,4);immediate.stairs=Vector2i(7,7);immediate.relic=Vector2i(7,6);immediate.turns=22
	var near_actor:Dictionary={"uid":380,"pos":Vector2i(3,5),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"unstall_turn":21}
	immediate.enemies.append(near_actor)
	immediate.traps[Vector2i(3,4)]="snare"
	if immediate.enemy_immediate_recovery_step(near_actor,immediate.player)!=Vector2i(4,5):failures.append("immediate recovery exploits safe adjacent post")
	checks+=1
	if near_actor.pos!=Vector2i(3,5) or near_actor.pp_primary!=0 or not immediate.enemy_actions.is_empty():failures.append("immediate recovery pure planning")
	checks+=1
	immediate.enemies.append({"uid":381,"pos":Vector2i(4,5),"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true})
	if immediate.enemy_immediate_recovery_step(near_actor,immediate.player)!=near_actor.pos:failures.append("immediate recovery respects occupied and trapped posts")
	checks+=1
	immediate.enemies.remove_at(1)
	immediate.shield_kind="protect";immediate.shield_turns=1
	if immediate.enemy_immediate_recovery_step(near_actor,immediate.player)!=near_actor.pos:failures.append("immediate recovery respects protection")
	checks+=1
	immediate.shield_kind="";immediate.shield_turns=0;immediate.charge_phase="vanish"
	if immediate.enemy_immediate_recovery_step(near_actor,immediate.player)!=near_actor.pos:failures.append("immediate recovery no hidden target")
	checks+=1
	# Distinguish committed movement from a proposed or cancelled route.
	immediate.turns=30
	near_actor["unstall_turn"]=21
	immediate.enemy_commit_recovery(near_actor,near_actor.pos,near_actor.pos,"detour")
	if int(near_actor.unstall_turn)!=21 or near_actor.has("recovery_turn"):failures.append("cancelled recovery does not consume cooldown")
	checks+=1
	immediate.enemy_commit_recovery(near_actor,near_actor.pos,Vector2i(4,5),"immediate")
	if int(near_actor.unstall_turn)!=21 or int(near_actor.recovery_turn)!=30 or near_actor.recovery_mode!="immediate":failures.append("immediate recovery preserves detour cooldown")
	checks+=1
	immediate.turns=31
	immediate.enemy_commit_recovery(near_actor,near_actor.pos,Vector2i(4,5),"detour")
	if int(near_actor.unstall_turn)!=31 or near_actor.recovery_mode!="detour":failures.append("committed detour consumes cooldown")
	checks+=1
	immediate.turns=32
	immediate.enemy_commit_recovery(near_actor,near_actor.pos,Vector2i(4,5),"party")
	if int(near_actor.unstall_turn)!=32 or near_actor.recovery_mode!="party":failures.append("committed party recovery consumes cooldown")
	checks+=1
	# A recently witnessed casualty may invalidate the long detour cooldown.
	var loss_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):loss_fixture.cells[Vector2i(x,y)]=true
	loss_fixture.player=Vector2i(4,4);loss_fixture.stairs=Vector2i(7,7);loss_fixture.relic=Vector2i(7,6);loss_fixture.turns=22
	var loss_actor:Dictionary={"uid":390,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":1,"stall_turn":21,"stall_target":Vector2i(4,4),"unstall_turn":20}
	loss_fixture.enemies.append(loss_actor)
	var fallen_peer:Dictionary={"uid":391,"pos":Vector2i(3,4),"hp":0,"kind":0,"species":"rootgnawer"}
	loss_fixture.enemies.append(fallen_peer)
	if loss_fixture.enemy_unstall_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("loss recovery no unwitnessed shortcut")
	checks+=1
	loss_fixture.enemy_record_witnessed_loss(fallen_peer)
	loss_fixture.enemies.remove_at(1)
	if int(loss_actor.get("squad_loss_turn",-1))!=22 or loss_fixture.enemy_unstall_step(loss_actor,loss_fixture.player)!=Vector2i(3,4):failures.append("loss recovery exploits witnessed vacancy")
	checks+=1
	loss_fixture.enemy_commit_recovery(loss_actor,loss_actor.pos,Vector2i(3,4),"detour")
	if loss_fixture.enemy_unstall_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("loss recovery once per committed detour")
	checks+=1
	loss_actor["unstall_turn"]=20;loss_fixture.turns=24;loss_actor["stall_turn"]=23
	if loss_fixture.enemy_unstall_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("loss recovery stale casualty rejected")
	checks+=1
	loss_fixture.turns=22;loss_actor["stall_turn"]=21;loss_fixture.charge_phase="vanish"
	if loss_fixture.enemy_unstall_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("loss recovery no hidden target")
	checks+=1
	# A witnessed vacancy is useful only if the actual tile remains safe.
	loss_fixture.turns=22;loss_fixture.charge_phase=""
	if loss_actor.get("squad_loss_tile",Vector2i.ZERO)!=Vector2i(3,4) or loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=Vector2i(3,4):failures.append("witnessed vacancy selects concrete post")
	checks+=1
	loss_fixture.traps[Vector2i(3,4)]="snare"
	if loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("witnessed vacancy rejects trap")
	checks+=1
	loss_fixture.traps.clear()
	loss_fixture.enemies.append({"uid":392,"pos":Vector2i(3,4),"hp":30,"kind":0})
	if loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("witnessed vacancy rejects reoccupied post")
	checks+=1
	loss_fixture.enemies.remove_at(1)
	loss_fixture.turns=24
	if loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("witnessed vacancy expires")
	checks+=1
	# Same-turn losses cannot erase a safe immediate replacement post.
	loss_fixture.turns=25
	loss_fixture.enemy_record_witnessed_loss(fallen_peer)
	var distant_loss:Dictionary={"uid":393,"pos":Vector2i(2,3),"hp":0,"kind":0,"species":"rootgnawer"}
	loss_fixture.enemy_record_witnessed_loss(distant_loss)
	if loss_actor.get("squad_loss_tile",Vector2i.ZERO)!=Vector2i(3,4) or loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=Vector2i(3,4):failures.append("simultaneous losses preserve useful opening")
	checks+=1
	loss_fixture.traps[Vector2i(3,4)]="snare"
	loss_fixture.enemy_record_witnessed_loss(distant_loss)
	if loss_actor.get("squad_loss_tile",Vector2i.ZERO)!=distant_loss.pos or loss_fixture.enemy_witnessed_vacancy_step(loss_actor,loss_fixture.player)!=loss_actor.pos:failures.append("simultaneous losses do not preserve unsafe post")
	checks+=1
	loss_fixture.traps.clear()
	loss_fixture.turns=26
	loss_fixture.enemy_record_witnessed_loss(fallen_peer)
	loss_fixture.turns=27
	loss_fixture.enemy_record_witnessed_loss(distant_loss)
	if loss_actor.get("squad_loss_tile",Vector2i.ZERO)!=distant_loss.pos:failures.append("later loss replaces prior turn record")
	checks+=1
	# Exercise end-of-turn removal and next-turn replacement through the live dispatcher.
	var live_vacancy=Rules.new()
	live_vacancy.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for vacancy_cell in [Vector2i(1,5),Vector2i(1,6),Vector2i(2,6),Vector2i(1,7),Vector2i(2,7),Vector2i(3,7),Vector2i(9,8),Vector2i(9,9)]:live_vacancy.cells[vacancy_cell]=true
	live_vacancy.player=Vector2i(1,6);live_vacancy.stairs=Vector2i(9,9);live_vacancy.relic=Vector2i(9,8)
	live_vacancy.hp=10000;live_vacancy.max_hp=10000;live_vacancy.belly_tenths=1000
	var replacement:Dictionary={"uid":400,"pos":Vector2i(2,7),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0}
	live_vacancy.enemies.append(replacement)
	live_vacancy.enemies.append({"uid":401,"pos":Vector2i(2,6),"hp":30,"kind":0,"species":"rootgnawer","sleep_turns":10,"ecology_search_enabled":true})
	# Reverse removal order: the useful post is removed before the distant loss.
	live_vacancy.enemies.append({"uid":403,"pos":Vector2i(3,7),"hp":0,"kind":0,"species":"rootgnawer"})
	live_vacancy.enemies.append({"uid":402,"pos":Vector2i(1,7),"hp":0,"kind":0,"species":"rootgnawer"})
	live_vacancy.enemy_turn_actions()
	if replacement.pos!=Vector2i(2,7) or live_vacancy.enemy_at(Vector2i(1,7))>=0 or int(replacement.get("squad_loss_turn",-1))!=live_vacancy.turns:failures.append("live vacancy recorded after actor decision")
	checks+=1
	if replacement.get("squad_loss_tile",Vector2i.ZERO)!=Vector2i(1,7) or live_vacancy.enemy_at(Vector2i(3,7))>=0:failures.append("live simultaneous losses preserve frontline post")
	checks+=1
	var vacancy_tick:int=live_vacancy.turns
	live_vacancy.enemy_turn_actions()
	var replacement_moves:int=0
	for action in live_vacancy.enemy_actions:
		if int(action.get("uid",-1))==400 and str(action.get("phase",""))=="move":replacement_moves+=1
	if replacement.pos!=Vector2i(1,7) or replacement_moves!=1 or int(replacement.get("recovery_turn",-1))!=vacancy_tick+1:failures.append("live vacancy next turn priority replacement")
	checks+=1
	var replacement_actions:int=0
	for action in live_vacancy.enemy_actions:
		if int(action.get("uid",-1))==400:replacement_actions+=1
	if replacement_actions!=1 or live_vacancy.turns!=vacancy_tick+1 or replacement.pp_primary!=0 or replacement.pp_secondary!=0:failures.append("live vacancy one action no PP cost")
	checks+=1
	live_vacancy.enemy_turn_actions()
	var replacement_attacks:int=0
	for action in live_vacancy.enemy_actions:
		if int(action.get("uid",-1))==400 and str(action.get("phase",""))=="attack":replacement_attacks+=1
	if replacement_attacks!=1:failures.append("live vacancy attack on following turn")
	checks+=1
	# A firing lane can complete a frontline without a physical occupant.
	var lane_fixture=Rules.new()
	lane_fixture.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(1,9):
		for x in range(1,9):lane_fixture.cells[Vector2i(x,y)]=true
	lane_fixture.player=Vector2i(4,4);lane_fixture.stairs=Vector2i(8,8);lane_fixture.relic=Vector2i(8,7);lane_fixture.turns=22
	var lane_actor:Dictionary={"uid":410,"pos":Vector2i(5,5),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	var lane_ranged:Dictionary={"uid":411,"pos":Vector2i(6,4),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	lane_fixture.enemies.append(lane_actor);lane_fixture.enemies.append(lane_ranged)
	for d in [Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		lane_fixture.enemies.append({"uid":410+lane_fixture.enemies.size(),"pos":lane_fixture.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	if not lane_fixture.enemy_firing_lane_frontline(lane_actor,lane_fixture.player):failures.append("lane hold verifies available friendly ray")
	checks+=1
	lane_actor["lane_hold_turn"]=21;lane_actor["lane_hold_target"]=lane_fixture.player;lane_actor["unstall_turn"]=21
	if lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane hold preserves active firing position")
	checks+=1
	# A ready move is not executable on a slow-skipped phase.
	lane_ranged["slow_turns"]=2
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_firing_lane_frontline(lane_actor,lane_fixture.player):failures.append("lane released on skipped slow phase")
	checks+=1
	if lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=Vector2i(5,4):failures.append("lane recovery exploits skipped slow phase")
	checks+=1
	lane_ranged["slow_turns"]=3
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane preserved on executable slow phase")
	checks+=1
	lane_ranged.erase("slow_turns")
	if lane_actor.pos!=Vector2i(5,5) or lane_ranged.pp_primary!=12 or not lane_fixture.enemy_actions.is_empty():failures.append("slow lane recovery planning purity")
	checks+=1
	# A completed ordinary action cannot reserve a second shot in this phase.
	lane_fixture.enemy_phase_spent[411]=true
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=Vector2i(5,4):failures.append("lane spent action releases ordinary firing post")
	checks+=1
	lane_ranged["windup"]=true;lane_ranged["aim"]=Vector2i.LEFT
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane spent action preserves telegraphed windup")
	checks+=1
	lane_ranged.erase("windup");lane_ranged.erase("aim")
	lane_fixture.enemy_phase_spent.clear()
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_actor.pos!=Vector2i(5,5) or lane_ranged.pp_primary!=12 or not lane_fixture.enemy_actions.is_empty():failures.append("lane phase reset preserves pending attack and planning purity")
	checks+=1
	# Accuracy-impaired ordinary shots must not monopolize a frontline post.
	lane_ranged["whiffer_turns"]=3
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_firing_lane_frontline(lane_actor,lane_fixture.player):failures.append("lane releases impaired ordinary attack")
	checks+=1
	if lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=Vector2i(5,4):failures.append("lane recovery uses impaired ordinary attack opening")
	checks+=1
	lane_ranged["windup"]=true;lane_ranged["aim"]=Vector2i.LEFT
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane preserves impaired committed telegraph")
	checks+=1
	lane_ranged.erase("windup");lane_ranged.erase("aim");lane_ranged.erase("whiffer_turns")
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player) or lane_actor.pos!=Vector2i(5,5) or lane_ranged.pp_primary!=12 or not lane_fixture.enemy_actions.is_empty():failures.append("lane restores ordinary reservation and planning purity")
	checks+=1
	# Incapacitated actors cannot monopolize a useful attack post.
	for status in ["sleep_turns","nightmare_turns","paused_turns","wrapped_turns","infatuated_turns","confusion_turns","decoy_turns"]:
		lane_ranged[status]=2
		if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane rejects incapacitated owner "+status)
		lane_ranged.erase(status)
	checks+=1
	for status in ["freeze","paralysis"]:
		lane_ranged["major_status"]=status
		if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane rejects disabled owner "+status)
	lane_ranged.erase("major_status")
	checks+=1
	lane_ranged["hp"]=0
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane rejects defeated owner")
	lane_ranged["hp"]=30
	checks+=1
	lane_ranged["windup"]=true;lane_ranged["aim"]=Vector2i.LEFT;lane_ranged["sleep_turns"]=2
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane rejects sleeping committed owner")
	lane_ranged.erase("sleep_turns")
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane restores capable committed owner")
	lane_ranged.erase("windup");lane_ranged.erase("aim")
	checks+=1
	# Ordinary firing reservations cannot be based on a concealed player.
	for hidden_phase in ["underground","airborne","vanish"]:
		lane_fixture.charge_phase=hidden_phase
		if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane rejects hidden ordinary target "+hidden_phase)
	checks+=1
	lane_ranged["windup"]=true;lane_ranged["aim"]=Vector2i.LEFT
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane preserves announced geometry during concealment")
	checks+=1
	# Hidden displacement must neither erase nor redirect an announced line.
	var old_lane_player:Vector2i=lane_fixture.player
	for hidden_position in [Vector2i(6,2),Vector2i(8,4),Vector2i(7,7)]:
		lane_fixture.player=hidden_position
		if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane committed ray survives hidden displacement")
	checks+=1
	lane_fixture.player=Vector2i(6,2)
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(6,3),lane_fixture.player):failures.append("lane committed ray does not redirect to concealed target")
	checks+=1
	lane_ranged["aim"]=Vector2i.ZERO
	if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane invalid committed heading cannot reserve tiles")
	checks+=1
	lane_ranged["aim"]=Vector2i.LEFT;lane_fixture.player=old_lane_player
	if lane_actor.pos!=Vector2i(5,5) or lane_ranged.pp_primary!=12 or not lane_fixture.enemy_actions.is_empty():failures.append("lane hidden displacement planning purity")
	checks+=1
	lane_ranged.erase("windup");lane_ranged.erase("aim");lane_fixture.charge_phase=""
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane restores reservation after visible return")
	checks+=1
	# A speculative firing lane needs effective damage; an already announced
	# shot still owns its original footprint regardless of target defenses.
	var lane_saved_hp:int=lane_fixture.hp
	for lane_defense in ["protect","endure"]:
		lane_fixture.shield_kind=lane_defense;lane_fixture.shield_turns=2
		lane_fixture.hp=1 if lane_defense=="endure" else lane_saved_hp
		if lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane releases zero damage ordinary shot "+lane_defense)
		checks+=1
		lane_ranged["windup"]=true;lane_ranged["aim"]=Vector2i.LEFT
		if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane preserves committed shot against defense "+lane_defense)
		checks+=1
		lane_ranged.erase("windup");lane_ranged.erase("aim")
	lane_fixture.shield_kind="";lane_fixture.shield_turns=0;lane_fixture.hp=lane_saved_hp
	if not lane_fixture.enemy_relief_blocks_lane(lane_ranged,Vector2i(5,4),lane_fixture.player):failures.append("lane restores effective ordinary shot")
	checks+=1
	if lane_actor.pos!=Vector2i(5,5) or lane_ranged.pp_primary!=12 or not lane_fixture.enemy_actions.is_empty():failures.append("lane defense planning purity")
	checks+=1
	lane_ranged["cooldown"]=1
	if lane_fixture.enemy_firing_lane_frontline(lane_actor,lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=Vector2i(5,4):failures.append("lane hold reenters after ray cooldown")
	checks+=1
	lane_fixture.turns=24;lane_fixture.enemy_expire_frontline_holds(lane_actor)
	if lane_actor.has("lane_hold_turn") or lane_actor.has("lane_hold_target"):failures.append("lane hold expires")
	checks+=1
	lane_ranged["cooldown"]=0;lane_ranged["pp_primary"]=0
	if lane_fixture.enemy_firing_lane_frontline(lane_actor,lane_fixture.player):failures.append("lane hold rejects exhausted ray")
	checks+=1
	# When the original formation breaks, a recent hold is not a stale order.
	lane_fixture.turns=25;lane_actor["lane_hold_turn"]=24;lane_actor["lane_hold_target"]=lane_fixture.player;lane_actor["unstall_turn"]=24
	while lane_fixture.enemies.size()>2:lane_fixture.enemies.pop_back()
	if lane_fixture.enemy_open_frontline_detour(lane_actor,lane_fixture.player) or not lane_fixture.enemy_released_firing_post(lane_actor,lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)==lane_actor.pos:failures.append("lane reentry after formation breaks")
	checks+=1
	lane_fixture.player=Vector2i(4,3)
	if lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)==lane_actor.pos:failures.append("lane reentry follows visible nearby escape")
	checks+=1
	lane_actor["lane_hold_target"]=Vector2i(1,1)
	if lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane reentry rejects distant stale target")
	checks+=1
	lane_actor["lane_hold_target"]=Vector2i(4,4)
	lane_fixture.charge_phase="vanish"
	if lane_fixture.enemy_released_firing_post(lane_actor,lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane reentry rejects hidden escape")
	checks+=1
	lane_fixture.charge_phase=""
	lane_fixture.shield_kind="protect";lane_fixture.shield_turns=1
	if lane_fixture.enemy_released_firing_post(lane_actor,lane_fixture.player) or lane_fixture.enemy_unstall_step(lane_actor,lane_fixture.player)!=lane_actor.pos:failures.append("lane reentry respects protect")
	checks+=1
	# Protection is time to prepare a legal flank, not a free attack.
	var protect_flank=Rules.new()
	protect_flank.ai_legacy_cardinal_replay=true # Archived cardinal positioning.
	for y in range(1,8):
		for x in range(1,8):protect_flank.cells[Vector2i(x,y)]=true
	protect_flank.player=Vector2i(4,4);protect_flank.stairs=Vector2i(7,7);protect_flank.relic=Vector2i(7,6)
	protect_flank.hp=10000;protect_flank.max_hp=10000;protect_flank.belly_tenths=1000
	protect_flank.shield_kind="protect";protect_flank.shield_turns=2
	var flank_actor:Dictionary={"uid":420,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0}
	protect_flank.enemies.append(flank_actor)
	protect_flank.enemies.append({"uid":421,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"rootgnawer","sleep_turns":8})
	var flank_step:Vector2i=protect_flank.enemy_counter_protected_step(flank_actor,protect_flank.player)
	if flank_step not in [Vector2i(2,3),Vector2i(2,5)] or not protect_flank.enemy_actions.is_empty() or flank_actor.pos!=Vector2i(2,4):failures.append("protect prepares safe lateral flank purely")
	checks+=1
	protect_flank.traps[Vector2i(2,3)]="snare";protect_flank.traps[Vector2i(2,5)]="snare"
	if protect_flank.enemy_counter_protected_step(flank_actor,protect_flank.player)!=flank_actor.pos:failures.append("protect flank rejects trapped routes")
	checks+=1
	protect_flank.traps.clear()
	protect_flank.charge_phase="vanish"
	if protect_flank.enemy_counter_protected_step(flank_actor,protect_flank.player)!=flank_actor.pos:failures.append("protect flank rejects hidden target")
	checks+=1
	protect_flank.charge_phase=""
	protect_flank.enemy_turn_actions()
	var flank_moves:int=0
	for action in protect_flank.enemy_actions:
		if int(action.get("uid",-1))==420 and str(action.phase)=="move":flank_moves+=1
	if flank_moves!=1 or flank_actor.pos!=flank_step or flank_actor.pp_primary!=0 or flank_actor.pp_secondary!=0 or protect_flank.hp!=10000:failures.append("protect flank dispatch consumes exactly one movement")
	checks+=1
	if not protect_flank.enemy_phase_spent.is_empty():failures.append("lane dispatch bookkeeping clears after real enemy phase")
	checks+=1
	# Protection and shield counterplay must support each reflected diagonal.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var pd:Vector2i=diag
		var pr8=Rules.new()
		for yy in range(1,11):
			for xx in range(1,11):pr8.cells[Vector2i(xx,yy)]=true
		pr8.player=Vector2i(5,5);pr8.stairs=Vector2i(10,10);pr8.relic=Vector2i(10,9);pr8.hp=100;pr8.max_hp=100
		var wound8:Vector2i=pr8.player-pd*3
		var screen8:Vector2i=wound8+pd
		var guard8origin:Vector2i=screen8+Vector2i(-pd.x,pd.y)
		var guard8:Dictionary={"uid":800,"pos":guard8origin,"hp":30,"max_hp":30,"kind":2,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":10}
		var friend8:Dictionary={"uid":801,"pos":wound8,"hp":5,"max_hp":30,"kind":1,"species":"leafwisp"}
		pr8.enemies.append(guard8);pr8.enemies.append(friend8)
		var pr_rng:int=pr8.rng.state
		if pr8.enemy_protector_step(guard8,pr8.player)!=screen8:failures.append("octant protector diagonal lane "+str(pd))
		checks+=1
		if guard8.pos!=guard8origin or guard8.pp_primary!=12 or pr8.rng.state!=pr_rng or not pr8.enemy_actions.is_empty():failures.append("octant protector no free action "+str(pd))
		checks+=1
		var prcorner:Vector2i=guard8origin+Vector2i(pd.x,0)
		pr8.cells.erase(prcorner)
		if pr8.enemy_protector_step(guard8,pr8.player)!=guard8origin:failures.append("octant protector strict corner "+str(pd))
		pr8.cells[prcorner]=true
		checks+=1
		pr8.player_traps[screen8]="snare"
		if pr8.enemy_protector_step(guard8,pr8.player)!=guard8origin:failures.append("octant protector hazardous screen "+str(pd))
		pr8.player_traps.clear()
		checks+=1
		pr8.charge_phase="vanish"
		if pr8.enemy_protector_step(guard8,pr8.player)!=guard8origin:failures.append("octant protector hidden player "+str(pd))
		pr8.charge_phase=""
		checks+=1
		pr8.enemies.append({"uid":802,"pos":screen8+pd,"hp":20,"max_hp":30,"kind":0})
		if pr8.enemy_protector_step(guard8,pr8.player)!=guard8origin:failures.append("octant protector existing screen "+str(pd))
		checks+=1
		var sh8=Rules.new()
		for yy in range(1,11):
			for xx in range(1,11):sh8.cells[Vector2i(xx,yy)]=true
		sh8.player=Vector2i(5,5);sh8.stairs=Vector2i(10,10);sh8.relic=Vector2i(10,9);sh8.hp=100;sh8.max_hp=100
		sh8.shield_kind="protect";sh8.shield_turns=2
		var shorigin:Vector2i=sh8.player-pd*2
		var shpost:Vector2i=shorigin+pd
		var shactor:Dictionary={"uid":803,"pos":shorigin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		sh8.enemies.append(shactor)
		for sd in Rules.DIR8:
			if sd!=pd:sh8.player_traps[shorigin+sd]="snare"
		if sh8.enemy_counter_protected_step(shactor,sh8.player)!=shpost or shactor.pos!=shorigin or not sh8.enemy_actions.is_empty():failures.append("octant protect legal diagonal flank "+str(pd))
		checks+=1
		sh8.player_traps[shpost]="snare"
		if sh8.enemy_counter_protected_step(shactor,sh8.player)!=shorigin:failures.append("octant protect trapped flank rejected "+str(pd))
		sh8.player_traps.erase(shpost)
		checks+=1
		sh8.cells.erase(shorigin+Vector2i(pd.x,0))
		if sh8.enemy_counter_protected_step(shactor,sh8.player)!=shorigin:failures.append("octant protect strict corner "+str(pd))
		checks+=1
	print("KINDRIA_OCTANT_DEFENSE checks=36")
	# Ordinary party targeting must use a safe alternative around a trapped lane.
	var party_detour=Rules.new()
	party_detour.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(1,8):
		for x in range(1,8):party_detour.cells[Vector2i(x,y)]=true
	party_detour.player=Vector2i(6,6);party_detour.stairs=Vector2i(7,7);party_detour.relic=Vector2i(7,6)
	var party_hunter:Dictionary={"uid":430,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	party_detour.enemies.append(party_hunter)
	party_detour.allies.append({"uid":1000,"pos":Vector2i(4,4),"hp":30,"max_hp":30})
	if party_detour.enemy_safe_party_approach(party_hunter,Vector2i(4,4))!=Vector2i(3,4):failures.append("party direct safe shortest approach")
	checks+=1
	party_detour.traps[Vector2i(3,4)]="snare"
	var party_step:Vector2i=party_detour.enemy_safe_party_approach(party_hunter,Vector2i(4,4))
	if party_step not in [Vector2i(2,3),Vector2i(2,5)] or party_hunter.pos!=Vector2i(2,4) or not party_detour.enemy_actions.is_empty():failures.append("party trapped direct lane safe detour")
	checks+=1
	party_detour.traps[Vector2i(2,3)]="snare";party_detour.traps[Vector2i(2,5)]="snare";party_detour.traps[Vector2i(1,4)]="snare"
	if party_detour.enemy_safe_party_approach(party_hunter,Vector2i(4,4))!=party_hunter.pos:failures.append("party no legal detour")
	checks+=1
	party_detour.traps.clear();party_detour.traps[Vector2i(3,4)]="snare"
	party_detour.cells.erase(Vector2i(3,4))
	if party_detour.enemy_safe_party_approach(party_hunter,Vector2i(4,4))!=party_hunter.pos:failures.append("party detour rejects hidden ally")
	checks+=1
	party_detour.cells[Vector2i(3,4)]=true
	party_hunter["stuck_turns"]=1
	if party_detour.enemy_safe_party_approach(party_hunter,Vector2i(4,4))!=party_hunter.pos:failures.append("party detour respects immobilization")
	checks+=1
	party_hunter.erase("stuck_turns")
	if not party_detour.enemy_target_ally(0) or party_hunter.pos!=party_step or party_detour.enemy_actions.size()!=1 or str(party_detour.enemy_actions[0].phase)!="move" or party_hunter.pp_primary!=0 or party_detour.allies[0].hp!=30:failures.append("party ordinary dispatch commits one safe movement")
	checks+=1
	# The closest visible ally may be unreachable while another is accessible.
	var party_choice=Rules.new()
	party_choice.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(1,8):
		for x in range(1,8):party_choice.cells[Vector2i(x,y)]=true
	party_choice.player=Vector2i(6,6);party_choice.stairs=Vector2i(7,7);party_choice.relic=Vector2i(7,6)
	var choice_hunter:Dictionary={"uid":440,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	party_choice.enemies.append(choice_hunter)
	party_choice.allies.append({"uid":1000,"pos":Vector2i(4,4),"hp":30,"max_hp":30})
	party_choice.allies.append({"uid":1001,"pos":Vector2i(2,1),"hp":30,"max_hp":30})
	var first_choice:Dictionary=party_choice.enemy_party_approach_plan(choice_hunter)
	if int(first_choice.get("index",-1))!=0 or first_choice.get("step",Vector2i.ZERO)!=Vector2i(3,4):failures.append("party choice nearest reachable target")
	checks+=1
	for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:party_choice.traps[Vector2i(4,4)+d]="snare"
	var second_choice:Dictionary=party_choice.enemy_party_approach_plan(choice_hunter)
	if int(second_choice.get("index",-1))!=1 or second_choice.get("step",Vector2i.ZERO)!=Vector2i(2,3) or choice_hunter.pos!=Vector2i(2,4) or not party_choice.enemy_actions.is_empty():failures.append("party choice bypasses inaccessible nearest target")
	checks+=1
	party_choice.allies[1].hp=0
	if not party_choice.enemy_party_approach_plan(choice_hunter).is_empty():failures.append("party choice rejects defeated alternative")
	checks+=1
	party_choice.allies[1].hp=30
	party_choice.cells.erase(Vector2i(2,3))
	if not party_choice.enemy_party_approach_plan(choice_hunter).is_empty():failures.append("party choice rejects concealed alternative")
	checks+=1
	party_choice.cells[Vector2i(2,3)]=true
	if not party_choice.enemy_target_ally(0) or choice_hunter.pos!=Vector2i(2,3) or party_choice.enemy_actions.size()!=1 or choice_hunter.pp_primary!=0:failures.append("party choice dispatch commits alternate legal movement")
	checks+=1
	# Pursuit of an opposing ally should not block a visible friendly firing lane.
	var party_lane=Rules.new()
	party_lane.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(1,9):
		for x in range(1,9):party_lane.cells[Vector2i(x,y)]=true
	party_lane.player=Vector2i(4,4);party_lane.stairs=Vector2i(8,8);party_lane.relic=Vector2i(8,7)
	var party_flanker:Dictionary={"uid":450,"pos":Vector2i(5,5),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	var party_shooter:Dictionary={"uid":451,"pos":Vector2i(6,4),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	party_lane.enemies.append(party_flanker);party_lane.enemies.append(party_shooter)
	party_lane.allies.append({"uid":1000,"pos":Vector2i(5,3),"hp":30,"max_hp":30})
	var around_lane:Vector2i=party_lane.enemy_safe_party_approach(party_flanker,Vector2i(5,3))
	if around_lane==party_flanker.pos or around_lane==Vector2i(5,4) or not party_lane.enemy_actions.is_empty():failures.append("party pursuit preserves friendly ray with alternate route")
	checks+=1
	party_shooter["cooldown"]=1
	if party_lane.enemy_safe_party_approach(party_flanker,Vector2i(5,3))!=Vector2i(5,4):failures.append("party pursuit released ray becomes usable")
	checks+=1
	party_shooter["cooldown"]=0
	party_lane.charge_phase="vanish"
	if party_lane.enemy_safe_party_approach(party_flanker,Vector2i(5,3))!=Vector2i(5,4):failures.append("party pursuit does not coordinate around hidden player")
	checks+=1
	party_lane.charge_phase=""
	party_shooter["pp_primary"]=0
	party_shooter["pack_post"]=Vector2i(5,4);party_shooter["pack_target"]=party_lane.player;party_shooter["pack_turn"]=party_lane.turns
	if party_lane.enemy_safe_party_approach(party_flanker,Vector2i(5,3))==Vector2i(5,4):failures.append("party pursuit honors recent visible reservation")
	checks+=1
	party_lane.turns+=2
	if party_lane.enemy_safe_party_approach(party_flanker,Vector2i(5,3))!=Vector2i(5,4):failures.append("party pursuit ignores expired reservation")
	checks+=1
	# Concealed player distance must not veto pursuit of a visible opponent.
	var blind_party=Rules.new()
	blind_party.ai_legacy_cardinal_replay=true # Preserve archived cardinal expectations.
	for y in range(1,9):
		for x in range(1,9):blind_party.cells[Vector2i(x,y)]=true
	blind_party.player=Vector2i(7,7);blind_party.stairs=Vector2i(8,8);blind_party.relic=Vector2i(8,7)
	var blind_hunter:Dictionary={"uid":460,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	blind_party.enemies.append(blind_hunter)
	blind_party.allies.append({"uid":1000,"pos":Vector2i(5,4),"hp":30,"max_hp":30})
	blind_party.charge_phase="vanish"
	var hidden_far:Dictionary=blind_party.enemy_party_approach_plan(blind_hunter)
	blind_party.player=Vector2i(2,3)
	var hidden_near:Dictionary=blind_party.enemy_party_approach_plan(blind_hunter)
	if hidden_far.is_empty() or hidden_near!=hidden_far or hidden_near.get("step",Vector2i.ZERO)!=Vector2i(3,4):failures.append("party choice independent of concealed player distance")
	checks+=1
	blind_party.charge_phase=""
	if not blind_party.enemy_party_approach_plan(blind_hunter).is_empty():failures.append("party choice preserves visible closer player priority")
	checks+=1
	blind_party.player=Vector2i(2,2);blind_party.cells.erase(Vector2i(2,3))
	if blind_party.enemy_live_contact(blind_hunter,blind_party.player) or blind_party.enemy_party_approach_plan(blind_hunter)!=hidden_far:failures.append("party choice independent of occluded player distance")
	checks+=1
	blind_party.allies[0].hp=0
	if not blind_party.enemy_party_approach_plan(blind_hunter).is_empty():failures.append("party concealed pursuit excludes defeated ally")
	checks+=1
	blind_party.allies[0].hp=30
	if not blind_party.enemy_target_ally(0) or blind_hunter.pos!=Vector2i(3,4) or blind_party.enemy_actions.size()!=1 or blind_hunter.pp_primary!=0:failures.append("party concealed player live dispatch pursues visible ally")
	checks+=1
	# Concealed player coordinates must not veto an area attack on visible allies.
	var blind_area=Rules.new()
	for y in range(1,8):
		for x in range(1,8):blind_area.cells[Vector2i(x,y)]=true
	blind_area.player=Vector2i(6,6);blind_area.stairs=Vector2i(7,7);blind_area.relic=Vector2i(7,6)
	var blind_caster:Dictionary={"uid":470,"pos":Vector2i(3,3),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	blind_area.enemies.append(blind_caster)
	blind_area.allies.append({"uid":1000,"pos":Vector2i(3,4),"hp":30,"max_hp":30,"species":"reef_pup","moves":[],"pp":{},"stages":{},"status":{}})
	blind_area.charge_phase="vanish"
	var area_far:Dictionary=blind_area.enemy_party_attack_plan(blind_caster)
	blind_area.player=Vector2i(4,3)
	var area_near:Dictionary=blind_area.enemy_party_attack_plan(blind_caster)
	if area_far.is_empty() or area_near!=area_far:failures.append("party area selection independent of concealed player footprint")
	checks+=1
	if blind_area.enemy_has_party_area_attack(blind_caster) or not blind_area.enemy_party_pursuit_allowed(blind_caster,false):failures.append("party area priority ignores concealed player")
	checks+=1
	blind_area.charge_phase=""
	if not blind_area.enemy_has_party_area_attack(blind_caster) or blind_area.enemy_party_pursuit_allowed(blind_caster,false):failures.append("party area priority preserves visible combined attack")
	checks+=1
	blind_area.charge_phase="vanish"
	var blind_hp:int=blind_area.hp
	if not blind_area.enemy_target_ally(0) or blind_caster.pp_primary!=11 or blind_area.enemy_actions.size()!=1 or blind_area.allies[0].hp>=30 or blind_area.hp!=blind_hp:failures.append("party area dispatch spends one cast on visible ally")
	checks+=1
	# Tactical utility is never itself proof of a lethal attack.
	var party_ko=Rules.new()
	for y in range(1,8):
		for x in range(1,8):party_ko.cells[Vector2i(x,y)]=true
	party_ko.player=Vector2i(4,3);party_ko.stairs=Vector2i(7,7);party_ko.relic=Vector2i(7,6)
	var ko_actor:Dictionary={"uid":480,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	party_ko.enemies.append(ko_actor)
	var ko_skill:Array=party_ko.signature_skill(ko_actor)
	party_ko.hp=1
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)<=0.0 or party_ko.enemy_party_player_ko_bonus(ko_actor,[],false,true)<=0.0:failures.append("party comparison rewards credible immediate KO")
	checks+=1
	party_ko.hp=party_ko.enemy_opportunity_damage(ko_actor,ko_skill,false)+1
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)!=0.0:failures.append("party comparison rejects nonlethal utility")
	checks+=1
	party_ko.hp=1
	party_ko.shield_kind="endure";party_ko.shield_turns=1
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)!=0.0 or party_ko.enemy_party_player_ko_bonus(ko_actor,[],false,true)!=0.0:failures.append("party comparison respects endure")
	checks+=1
	party_ko.shield_kind="";party_ko.shield_turns=0
	var delayed_ko:Array=ko_skill.duplicate();delayed_ko[1]=true
	if party_ko.enemy_party_player_ko_bonus(ko_actor,delayed_ko,false)!=0.0:failures.append("party comparison rejects delayed lethal claim")
	checks+=1
	ko_actor["cooldown"]=1
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)!=0.0:failures.append("party comparison respects cooldown")
	checks+=1
	ko_actor["cooldown"]=0;ko_actor["whiffer_turns"]=2
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)!=0.0:failures.append("party comparison rejects unreliable lethal claim")
	checks+=1
	ko_actor.erase("whiffer_turns")
	party_ko.charge_phase="vanish"
	if party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)!=0.0 or ko_actor.pp_primary!=12 or not party_ko.enemy_actions.is_empty() or party_ko.hp!=1:failures.append("party comparison concealment and purity")
	checks+=1
	# Shared base must match actual damage while planning stays side-effect free.
	var parity=Rules.new()
	for y in range(1,8):
		for x in range(1,8):parity.cells[Vector2i(x,y)]=true
	parity.player=Vector2i(4,3);parity.stairs=Vector2i(7,7);parity.relic=Vector2i(7,6)
	parity.hp=1000;parity.max_hp=1000;parity.belly_tenths=1000
	var parity_actor:Dictionary={"uid":490,"pos":Vector2i(3,3),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"pp_control":0,"pp_support":0,"stages":{"accuracy":10,"attack":2},"held_item":"force_band"}
	parity.enemies.append(parity_actor)
	parity.marked_damage=2;parity.held_item="ward_band"
	var parity_skill:Array=parity.signature_skill(parity_actor)
	var before_rng:int=parity.rng.state
	var before_type:float=parity.last_type_multiplier
	var predicted:int=parity.enemy_opportunity_damage(parity_actor,parity_skill,false)
	if predicted<=0 or parity.marked_damage!=2 or parity.rng.state!=before_rng or parity.last_type_multiplier!=before_type or parity_actor.pp_primary!=12:failures.append("shared enemy damage planning purity")
	checks+=1
	parity.enemy_turn_actions()
	var resolved:int=parity.critical_damage(predicted,true) if parity.last_enemy_critical else predicted
	if parity.hp!=1000-resolved or parity_actor.pp_primary!=11 or parity.enemy_actions.size()!=1 or int(parity.enemy_actions[0].get("damage",-1))!=resolved:failures.append("shared enemy damage real primary parity")
	checks+=1
	parity.marked_damage=0;parity_actor.pp_primary=0;parity_actor["cooldown"]=0
	var basic_prediction:int=parity.enemy_opportunity_damage(parity_actor,[],false,true)
	var basic_hp:int=parity.hp
	parity.enemy_turn_actions()
	var basic_resolved:int=parity.critical_damage(basic_prediction,true) if parity.last_enemy_critical else basic_prediction
	if parity.hp!=basic_hp-basic_resolved or parity.enemy_actions.size()!=1 or str(parity.enemy_actions[0].get("move",""))!="Quick strike":failures.append("shared enemy damage real basic parity")
	checks+=1
	parity.trained_profile={"types":["ground"],"level":24,"nature":0,"ev":[0,0,0,0,0,0]}
	var trained_base:Dictionary=parity.enemy_player_damage_base(parity_actor,parity_skill,false,false,0)
	if parity.enemy_opportunity_damage(parity_actor,parity_skill,false)!=int(trained_base.damage) or float(trained_base.effectiveness)<=0.0:failures.append("shared enemy damage trained estimate parity")
	checks+=1
	parity.shield_kind="reflect";parity.shield_turns=1
	if parity.enemy_opportunity_damage(parity_actor,[],false,true)!=parity.shield_damage(int(parity.enemy_player_damage_base(parity_actor,[],false,true,0).damage),"physical"):failures.append("shared enemy damage shield parity")
	checks+=1
	# The party comparison must count a credible KO premium only once.
	party_ko.charge_phase="";party_ko.hp=1
	var raw_choice:float=party_ko.enemy_attack_score(ko_actor,ko_skill,false,false)
	var normal_choice:float=party_ko.enemy_attack_score(ko_actor,ko_skill,false)
	var ko_choice:float=party_ko.enemy_party_player_ko_bonus(ko_actor,ko_skill,false)
	if ko_choice<=0.0 or not is_equal_approx(normal_choice-raw_choice,party_ko.enemy_opportunity_bonus(ko_actor,ko_skill,false)):failures.append("party score retains generic opportunity by default")
	checks+=1
	if not is_equal_approx(party_ko.enemy_party_player_attack_value(ko_actor,ko_skill,false),raw_choice+ko_choice):failures.append("party score counts KO once")
	checks+=1
	ko_actor["cooldown"]=1
	if not is_equal_approx(party_ko.enemy_party_player_attack_value(ko_actor,ko_skill,false),party_ko.enemy_attack_score(ko_actor,ko_skill,false,false)):failures.append("party score excludes unavailable KO premium")
	checks+=1
	ko_actor["cooldown"]=0;party_ko.shield_kind="endure";party_ko.shield_turns=1
	if not is_equal_approx(party_ko.enemy_party_player_attack_value(ko_actor,ko_skill,false),party_ko.enemy_attack_score(ko_actor,ko_skill,false,false)):failures.append("party score excludes protected KO premium")
	checks+=1
	# Overlapping area headings reuse per-ally scores only within a pure plan.
	var score_memo=Rules.new()
	for y in range(1,9):
		for x in range(1,9):score_memo.cells[Vector2i(x,y)]=true
	score_memo.player=Vector2i(7,7);score_memo.stairs=Vector2i(8,8);score_memo.relic=Vector2i(8,7)
	var memo_caster:Dictionary={"uid":500,"pos":Vector2i(3,3),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":3,"stages":{"accuracy":10}}
	score_memo.enemies.append(memo_caster)
	score_memo.allies.append({"uid":1000,"pos":Vector2i(3,2),"hp":20,"max_hp":20,"species":"reef_pup"})
	score_memo.allies.append({"uid":1001,"pos":Vector2i(4,3),"hp":20,"max_hp":20,"species":"reef_pup"})
	var memo_rng:int=score_memo.rng.state
	var memo_plan:Dictionary=score_memo.enemy_party_attack_plan(memo_caster)
	if memo_plan.get("targets",[]).size()!=2 or memo_plan!=score_memo.enemy_party_attack_plan(memo_caster,false):failures.append("party memo overlapping area parity")
	checks+=1
	memo_caster.pp_primary=1
	if score_memo.enemy_party_attack_plan(memo_caster)!=score_memo.enemy_party_attack_plan(memo_caster,false):failures.append("party memo low PP parity")
	checks+=1
	score_memo.allies[0].hp=0
	var one_memo:Dictionary=score_memo.enemy_party_attack_plan(memo_caster)
	if one_memo!=score_memo.enemy_party_attack_plan(memo_caster,false) or 0 in one_memo.get("targets",[]):failures.append("party memo defeated target invalidation")
	checks+=1
	score_memo.allies[0].hp=2;score_memo.player=Vector2i(3,4);score_memo.charge_phase="vanish"
	if score_memo.enemy_party_attack_plan(memo_caster)!=score_memo.enemy_party_attack_plan(memo_caster,false) or score_memo.rng.state!=memo_rng or not score_memo.enemy_actions.is_empty() or memo_caster.pp_primary!=1:failures.append("party memo concealment and planning purity")
	checks+=1
	# Symmetric headings must match the exhaustive planner, including the
	# chosen heading and footprint, while directional kits still scan all four.
	score_memo.charge_phase="";score_memo.player=Vector2i(3,4);memo_caster.pp_primary=12
	if score_memo.enemy_party_attack_plan(memo_caster)!=score_memo.enemy_party_attack_plan(memo_caster,false):failures.append("symmetric player threshold parity")
	checks+=1
	score_memo.player=Vector2i(7,7);score_memo.cells.erase(Vector2i(3,2))
	if score_memo.enemy_party_attack_plan(memo_caster)!=score_memo.enemy_party_attack_plan(memo_caster,false):failures.append("symmetric blocked tile parity")
	checks+=1
	score_memo.cells[Vector2i(3,2)]=true
	memo_caster.species="sylphowl"
	if score_memo.enemy_party_attack_plan(memo_caster)!=score_memo.enemy_party_attack_plan(memo_caster,false):failures.append("directional fan exhaustive parity")
	checks+=1
	var symmetric_ok:bool=true
	for pattern in ["radius","cross","room"]:
		var first:Dictionary=score_memo.compute_attack_footprint(memo_caster.pos,Vector2i.UP,pattern,2)
		for heading in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
			if score_memo.compute_attack_footprint(memo_caster.pos,heading,pattern,2)!=first:symmetric_ok=false
	if not symmetric_ok:failures.append("heading invariant footprint parity")
	checks+=1
	# A radial footprint may bend around a wall without legal direct perception.
	var recovery_sight=Rules.new()
	for y in range(1,8):
		for x in range(1,8):recovery_sight.cells[Vector2i(x,y)]=true
	recovery_sight.player=Vector2i(4,4)
	var sight_actor:Dictionary={"uid":610,"pos":Vector2i(4,5),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	recovery_sight.enemies.append(sight_actor)
	var sight_post:=Vector2i(3,3)
	recovery_sight.cells.erase(Vector2i(3,4))
	var sight_memo:Dictionary={}
	if not recovery_sight.enemy_strategy_attack_tile(sight_actor,sight_post,recovery_sight.player) or recovery_sight.enemy_line_of_sight(sight_post,recovery_sight.player):failures.append("recovery curved footprint fixture")
	checks+=1
	if recovery_sight.enemy_recovery_attack_tile(sight_actor,sight_post,recovery_sight.player,sight_memo) or bool(sight_memo.get(sight_post,true)):failures.append("recovery rejects obscured destination")
	checks+=1
	recovery_sight.cells[Vector2i(3,4)]=true
	var fresh_sight:Dictionary={}
	if not recovery_sight.enemy_recovery_attack_tile(sight_actor,sight_post,recovery_sight.player,fresh_sight):failures.append("recovery accepts newly visible destination")
	checks+=1
	if sight_actor.pos!=Vector2i(4,5) or sight_actor.pp_primary!=12 or not recovery_sight.enemy_actions.is_empty():failures.append("recovery projected perception planning purity")
	checks+=1
	# Projected symmetric pruning must preserve the chosen heading with live
	# self-vacancy, peer obstruction and unreachable targets.
	var projection_equal:bool=true
	var projection_origin:Vector2i=sight_actor.pos
	for pattern in ["radius","cross","room","fan","line"]:
		for post in [Vector2i(3,3),Vector2i(4,6),Vector2i(2,2)]:
			for reach in [1,2,3]:
				if recovery_sight.enemy_projected_attack_aim(sight_actor,post,recovery_sight.player,pattern,reach)!=recovery_sight.enemy_projected_attack_aim(sight_actor,post,recovery_sight.player,pattern,reach,false):projection_equal=false
	if not projection_equal:failures.append("projected symmetric exhaustive heading parity")
	checks+=1
	recovery_sight.enemies.append({"uid":611,"pos":Vector2i(4,5),"hp":30})
	sight_actor.pos=Vector2i(5,5)
	var obstructed_equal:bool=true
	for pattern in ["radius","cross","fan","line"]:
		if recovery_sight.enemy_projected_attack_aim(sight_actor,Vector2i(4,6),recovery_sight.player,pattern,3)!=recovery_sight.enemy_projected_attack_aim(sight_actor,Vector2i(4,6),recovery_sight.player,pattern,3,false):obstructed_equal=false
	if not obstructed_equal:failures.append("projected symmetric peer obstruction parity")
	checks+=1
	# Cardinal ray pruning must preserve exact headings, including the old
	# actor tile, blocked rays, diagonals and front's fixed one-tile reach.
	var ray_work_fast:Dictionary={"footprints":0}
	var ray_work_full:Dictionary={"footprints":0}
	for ray_board in range(2):
		for ray_y in range(1,8):
			for ray_x in range(1,8):
				var ray_post:=Vector2i(ray_x,ray_y)
				for ray_pattern in ["line","front"]:
					for ray_reach in [0,1,2,3]:
						if recovery_sight.enemy_projected_attack_aim(sight_actor,ray_post,recovery_sight.player,ray_pattern,ray_reach,true,ray_work_fast)!=recovery_sight.enemy_projected_attack_aim(sight_actor,ray_post,recovery_sight.player,ray_pattern,ray_reach,false,ray_work_full):failures.append("projected cardinal ray exhaustive parity")
						checks+=1
		if ray_board==0:recovery_sight.enemies.back()["hp"]=0
		else:recovery_sight.enemies.back()["hp"]=30
	if int(ray_work_fast.footprints)>=int(ray_work_full.footprints):failures.append("projected cardinal rays reduce footprint work")
	checks+=1
	print("KINDRIA_CARDINAL_RAY_WORK optimized=%d reference=%d"%[int(ray_work_fast.footprints),int(ray_work_full.footprints)])
	var branch_work_fast:Dictionary={"footprints":0}
	var branch_work_full:Dictionary={"footprints":0}
	for branch_board in range(2):
		for branch_y in range(1,8):
			for branch_x in range(1,8):
				var branch_post:=Vector2i(branch_x,branch_y)
				for branch_pattern in ["fan","corner","corner_front"]:
					for branch_reach in [0,1,2,3]:
						if recovery_sight.enemy_projected_attack_aim(sight_actor,branch_post,recovery_sight.player,branch_pattern,branch_reach,true,branch_work_fast)!=recovery_sight.enemy_projected_attack_aim(sight_actor,branch_post,recovery_sight.player,branch_pattern,branch_reach,false,branch_work_full):failures.append("projected branching heading exhaustive parity")
						checks+=1
		if branch_board==0:recovery_sight.enemies.back()["hp"]=0
		else:recovery_sight.enemies.back()["hp"]=30
	if int(branch_work_fast.footprints)>=int(branch_work_full.footprints):failures.append("projected branching headings reduce footprint work")
	checks+=1
	print("KINDRIA_BRANCH_RAY_WORK optimized=%d reference=%d"%[int(branch_work_fast.footprints),int(branch_work_full.footprints)])
	# Projected diagonal branches must preserve the exact original heading,
	# including zero reach, corner-front's loose corner rule and old vacancy.
	var diag_branch=Rules.new()
	for db_y in range(1,8):
		for db_x in range(1,8):diag_branch.cells[Vector2i(db_x,db_y)]=true
	var db_actor:Dictionary={"uid":990,"pos":Vector2i(4,4),"hp":30}
	diag_branch.enemies.append(db_actor)
	var db_fast:Dictionary={"full":0,"targeted":0}
	var db_ref:Dictionary={"full":0}
	var db_cases:int=0
	var db_rng:int=diag_branch.rng.state
	for db_board in range(3):
		if db_board==1:
			diag_branch.cells.erase(Vector2i(4,3))
			diag_branch.cells.erase(Vector2i(2,4))
			diag_branch.enemies.append({"uid":991,"pos":Vector2i(5,5),"hp":30})
		elif db_board==2:
			diag_branch.cells[Vector2i(4,3)]=true
			diag_branch.cells.erase(Vector2i(3,4))
			diag_branch.enemies.back()["hp"]=0
		for db_post in [Vector2i(3,3),Vector2i(5,3),Vector2i(3,5),Vector2i(5,5)]:
			for db_y in range(1,8):
				for db_x in range(1,8):
					for db_pattern in ["fan","corner","corner_front"]:
						for db_reach in [0,1,2,3]:
							var db_target:=Vector2i(db_x,db_y)
							if diag_branch.enemy_projected_attack_aim(db_actor,db_post,db_target,db_pattern,db_reach,true,db_fast)!=diag_branch.enemy_projected_attack_aim(db_actor,db_post,db_target,db_pattern,db_reach,false,db_ref):failures.append("projected diagonal branch exact heading parity")
							db_cases+=1;checks+=1
	if int(db_fast.full)!=0 or int(db_fast.targeted)<=0 or int(db_ref.full)<=0:failures.append("projected diagonal branch eliminates full footprints")
	checks+=1
	if diag_branch.rng.state!=db_rng or db_actor.pos!=Vector2i(4,4) or not diag_branch.enemy_actions.is_empty():failures.append("projected diagonal branch purity")
	checks+=1
	print("KINDRIA_PROJECTED_DIAGONAL_BRANCH cases=%d full_optimized=%d full_reference=%d targeted=%d"%[db_cases,int(db_fast.full),int(db_ref.full),int(db_fast.targeted)])
	# Live straight attacks have exactly one possible direction, including
	# diagonal corner obstruction, legacy replays and front's fixed reach.
	var unique_ray_fixture=Rules.new()
	for ur_y in range(1,8):
		for ur_x in range(1,8):unique_ray_fixture.cells[Vector2i(ur_x,ur_y)]=true
	var ur_origin:=Vector2i(4,4)
	var ur_peer:Dictionary={"uid":995,"pos":Vector2i(5,5),"hp":30}
	var ur_fast:Dictionary={"footprints":0,"targeted":0}
	var ur_ref:Dictionary={"footprints":0}
	var ur_cases:int=0
	var ur_rng:int=unique_ray_fixture.rng.state
	for ur_board in range(3):
		if ur_board==1:
			unique_ray_fixture.cells.erase(Vector2i(5,4))
			unique_ray_fixture.enemies.append(ur_peer)
		elif ur_board==2:
			unique_ray_fixture.cells[Vector2i(5,4)]=true
			unique_ray_fixture.cells.erase(Vector2i(4,3))
			ur_peer.hp=0
			ur_peer.pos=Vector2i(3,4)
		for ur_legacy in [false,true]:
			unique_ray_fixture.ai_legacy_cardinal_replay=ur_legacy
			for ur_y in range(1,8):
				for ur_x in range(1,8):
					var ur_target:=Vector2i(ur_x,ur_y)
					for ur_pattern in ["line","front"]:
						for ur_reach in [0,1,2,3]:
							if unique_ray_fixture.attack_aim(ur_origin,ur_target,ur_pattern,ur_reach,true,ur_fast)!=unique_ray_fixture.attack_aim(ur_origin,ur_target,ur_pattern,ur_reach,false,ur_ref):failures.append("unique live ray exact heading parity")
							ur_cases+=1;checks+=1
	if int(ur_fast.footprints)>=int(ur_ref.footprints) or int(ur_fast.targeted)!=int(ur_fast.footprints):failures.append("unique live ray work coverage")
	checks+=1
	if unique_ray_fixture.rng.state!=ur_rng or not unique_ray_fixture.enemy_actions.is_empty():failures.append("unique live ray purity")
	checks+=1
	print("KINDRIA_UNIQUE_LIVE_RAY cases=%d optimized=%d reference=%d"%[ur_cases,int(ur_fast.footprints),int(ur_ref.footprints)])
	# Live aiming uses a different preferred-heading order from projected aiming.
	# Compare exact directions, not merely hit/miss, across blocked and open boards.
	var live_aim=Rules.new()
	for live_y in range(1,8):
		for live_x in range(1,8):live_aim.cells[Vector2i(live_x,live_y)]=true
	live_aim.rooms.append(Rect2i(1,1,7,7))
	var live_target:=Vector2i(4,4)
	var live_fast:Dictionary={"footprints":0,"targeted":0}
	var live_full:Dictionary={"footprints":0}
	for live_board in range(3):
		if live_board==1:
			live_aim.cells.erase(Vector2i(3,4))
			live_aim.cells.erase(Vector2i(4,3))
			live_aim.enemies.append({"uid":901,"pos":Vector2i(5,4),"hp":30})
		if live_board==2:
			live_aim.enemies[0]["hp"]=0
			live_aim.ai_begin_turn_cache()
			live_aim.ai_begin_actor_cache()
		for live_y in range(1,8):
			for live_x in range(1,8):
				var live_origin:=Vector2i(live_x,live_y)
				for live_pattern in ["line","front","fan","corner","corner_front","radius","cross","room","floor","self"]:
					for live_reach in [0,1,2,3]:
						var live_actual:Vector2i=live_aim.attack_aim(live_origin,live_target,live_pattern,live_reach,true,live_fast)
						var live_expected:Vector2i=live_aim.attack_aim(live_origin,live_target,live_pattern,live_reach,false,live_full)
						if live_actual!=live_expected:failures.append("live aim exact heading parity")
						checks+=1
	live_aim.ai_end_turn_cache()
	if int(live_fast.footprints)>=int(live_full.footprints):failures.append("live aim reduces footprint evaluations")
	checks+=1
	print("KINDRIA_LIVE_AIM_WORK optimized=%d reference=%d"%[int(live_fast.footprints),int(live_full.footprints)])
	if int(live_fast.targeted)<=0:failures.append("live aim target-only path exercised")
	checks+=1
	print("KINDRIA_TARGET_ONLY_WORK targeted=%d"%int(live_fast.targeted))
	# Exhaustively compare the target-only predicate with full footprint membership,
	# including every heading, blocked cells, dead peers and hypothetical vacancy.
	var targeted_checks:int=0
	var targeted_board=Rules.new()
	for target_y in range(1,8):
		for target_x in range(1,8):targeted_board.cells[Vector2i(target_x,target_y)]=true
	targeted_board.cells.erase(Vector2i(3,4))
	targeted_board.cells.erase(Vector2i(5,5))
	targeted_board.enemies.append({"uid":902,"pos":Vector2i(4,3),"hp":30})
	targeted_board.enemies.append({"uid":903,"pos":Vector2i(5,4),"hp":0})
	for targeted_origin in [Vector2i(4,4),Vector2i(3,3),Vector2i(5,5)]:
		for targeted_heading in Rules.DIR:
			for targeted_pattern in ["line","front","fan","corner","corner_front"]:
				for targeted_reach in [0,1,2,3,6]:
					for targeted_vacancy in [Vector2i(-99999,-99999),Vector2i(4,3),Vector2i(5,4)]:
						var targeted_reference:Dictionary=targeted_board.compute_attack_footprint(targeted_origin,targeted_heading,targeted_pattern,targeted_reach,false,targeted_vacancy)
						for target_y in range(1,8):
							for target_x in range(1,8):
								var target_tile:=Vector2i(target_x,target_y)
								if targeted_board.attack_cardinal_contains(targeted_origin,target_tile,targeted_heading,targeted_pattern,targeted_reach,targeted_vacancy)!=targeted_reference.has(target_tile):failures.append("target-only footprint membership parity")
								targeted_checks+=1
	checks+=targeted_checks
	print("KINDRIA_TARGET_ONLY_GEOMETRY checks=%d"%targeted_checks)
	# Overlapping rooms preserve first-room semantics; blocked radial bends
	# must accept either legal route, but never pass through a peer.
	targeted_board.rooms.append(Rect2i(2,2,4,4))
	targeted_board.rooms.append(Rect2i(4,4,4,4))
	var symmetric_target_checks:int=0
	for symmetric_origin in [Vector2i(4,4),Vector2i(5,5),Vector2i(1,1),Vector2i(7,7)]:
		for symmetric_pattern in ["radius","cross","room"]:
			for symmetric_reach in [0,1,2,3,6]:
				for symmetric_vacancy in [Vector2i(-99999,-99999),Vector2i(4,3),Vector2i(5,4)]:
					var symmetric_reference:Dictionary=targeted_board.compute_attack_footprint(symmetric_origin,Vector2i.UP,symmetric_pattern,symmetric_reach,false,symmetric_vacancy)
					for symmetric_y in range(1,8):
						for symmetric_x in range(1,8):
							var symmetric_tile:=Vector2i(symmetric_x,symmetric_y)
							if targeted_board.attack_symmetric_contains(symmetric_origin,symmetric_tile,symmetric_pattern,symmetric_reach,symmetric_vacancy)!=symmetric_reference.has(symmetric_tile):failures.append("symmetric target-only membership parity")
							symmetric_target_checks+=1
	checks+=symmetric_target_checks
	print("KINDRIA_SYMMETRIC_TARGET_ONLY checks=%d"%symmetric_target_checks)
	# Fixed headings include all eight directions, and must not silently rotate.
	var fixed_target_checks:int=0
	for fixed_board in range(2):
		if fixed_board==1:
			targeted_board.cells[Vector2i(3,4)]=true
			targeted_board.cells.erase(Vector2i(4,5))
		for fixed_origin in [Vector2i(4,4),Vector2i(3,3),Vector2i(5,5)]:
			for fixed_direction in Rules.DIR8:
				for fixed_pattern in ["line","front","fan","corner","corner_front","radius","cross","room"]:
					for fixed_reach in [0,1,2,3,6]:
						var fixed_reference:Dictionary=targeted_board.compute_attack_footprint(fixed_origin,fixed_direction,fixed_pattern,fixed_reach)
						for fixed_y in range(1,8):
							for fixed_x in range(1,8):
								var fixed_tile:=Vector2i(fixed_x,fixed_y)
								if targeted_board.attack_fixed_contains(fixed_origin,fixed_tile,fixed_direction,fixed_pattern,fixed_reach)!=fixed_reference.has(fixed_tile):failures.append("fixed heading eight-way membership parity")
								fixed_target_checks+=1
	checks+=fixed_target_checks
	print("KINDRIA_FIXED_HEADING_GEOMETRY checks=%d"%fixed_target_checks)
	# Scoring must preserve exact heading ties, visible living ally counts,
	# and the large-party fallback while leaving actor state unchanged.
	var area_opt=Rules.new()
	for area_y in range(1,8):
		for area_x in range(1,8):area_opt.cells[Vector2i(area_x,area_y)]=true
	area_opt.rooms.append(Rect2i(1,1,7,7))
	var area_opt_actor:Dictionary={"uid":910,"pos":Vector2i(4,4),"hp":30,"ecology_search_enabled":true}
	area_opt.enemies.append(area_opt_actor)
	area_opt.allies.append({"uid":911,"pos":Vector2i(3,3),"hp":20})
	area_opt.allies.append({"uid":912,"pos":Vector2i(5,3),"hp":20})
	area_opt.allies.append({"uid":913,"pos":Vector2i(4,6),"hp":20})
	var area_opt_fast:Dictionary={"full":0,"targeted":0}
	var area_opt_full:Dictionary={"full":0,"targeted":0}
	var area_opt_rng:int=area_opt.rng.state
	for area_board in range(4):
		if area_board==1:
			area_opt.cells.erase(Vector2i(3,4))
			area_opt.enemies.append({"uid":914,"pos":Vector2i(4,3),"hp":20})
			area_opt.allies[1]["hp"]=0
		if area_board==2:
			area_opt.allies.append({"uid":915,"pos":Vector2i(6,4),"hp":20})
		if area_board==3:
			area_opt.allies.clear()
		for area_y in range(1,8):
			for area_x in range(1,8):
				area_opt.player=Vector2i(area_x,area_y)
				for area_pattern in ["fan","corner","corner_front","radius","cross","room","line"]:
					for area_reach in [0,1,2,3,6]:
						var area_fast_aim:Vector2i=area_opt.enemy_area_aim(area_opt_actor,area_pattern,area_reach,true,area_opt_fast)
						var area_full_aim:Vector2i=area_opt.enemy_area_aim(area_opt_actor,area_pattern,area_reach,false,area_opt_full)
						if area_fast_aim!=area_full_aim:failures.append("area optimization exact heading parity")
						checks+=1
						for area_heading in Rules.DIR8:
							if area_opt.enemy_area_bonus(area_opt_actor,area_pattern,area_reach,area_heading,true,area_opt_fast)!=area_opt.enemy_area_bonus(area_opt_actor,area_pattern,area_reach,area_heading,false,area_opt_full):failures.append("area optimization exact bonus parity")
							checks+=1
	if area_opt.rng.state!=area_opt_rng or not area_opt.enemy_actions.is_empty() or area_opt_actor.pos!=Vector2i(4,4):failures.append("area optimization planning purity")
	checks+=1
	if int(area_opt_fast.full)>=int(area_opt_full.full) or int(area_opt_fast.targeted)<=0:failures.append("area optimization reduces footprint queries")
	checks+=1
	print("KINDRIA_AREA_SCORING_WORK optimized=%d reference=%d targeted=%d"%[int(area_opt_fast.full),int(area_opt_full.full),int(area_opt_fast.targeted)])
	# Compare full plans including the winning impact metadata, target ordering,
	# score and tie resolution. Keep the large-party footprint fallback.
	var plan_opt=Rules.new()
	for plan_y in range(1,9):
		for plan_x in range(1,9):plan_opt.cells[Vector2i(plan_x,plan_y)]=true
	plan_opt.rooms.append(Rect2i(1,1,8,8))
	var plan_actor:Dictionary={"uid":950,"pos":Vector2i(4,4),"hp":30,"kind":1,"species":"sporeling","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":3,"stages":{"accuracy":10}}
	plan_opt.enemies.append(plan_actor)
	plan_opt.allies.append({"uid":951,"pos":Vector2i(3,4),"hp":2,"max_hp":20,"species":"reef_pup"})
	plan_opt.allies.append({"uid":952,"pos":Vector2i(4,3),"hp":3,"max_hp":20,"species":"reef_pup"})
	plan_opt.allies.append({"uid":953,"pos":Vector2i(5,5),"hp":20,"max_hp":20,"species":"reef_pup"})
	var plan_fast_work:Dictionary={"full":0,"targeted":0}
	var plan_ref_work:Dictionary={"full":0,"targeted":0}
	var plan_rng:int=plan_opt.rng.state
	var plan_winners:int=0
	var plan_cases:int=0
	for plan_board in range(4):
		if plan_board==1:
			plan_opt.cells.erase(Vector2i(5,4))
			plan_opt.enemies.append({"uid":954,"pos":Vector2i(4,5),"hp":20})
			plan_opt.allies[1]["hp"]=0
		if plan_board==2:
			plan_opt.allies.append({"uid":955,"pos":Vector2i(2,4),"hp":5,"max_hp":20,"species":"reef_pup"})
		if plan_board==3:
			plan_opt.allies.pop_back()
			plan_actor.pp_primary=1
			plan_opt.charge_phase="vanish"
		for plan_species in ["sporeling","sylphowl","bramble_pup","leafwisp","thornbeetle","reef_pup","anemoneye"]:
			plan_actor.species=plan_species
			for plan_y in range(1,9):
				for plan_x in range(1,9):
					plan_opt.player=Vector2i(plan_x,plan_y)
					var deferred:Dictionary=plan_opt.enemy_party_attack_plan(plan_actor,true,true,plan_fast_work)
					var exhaustive:Dictionary=plan_opt.enemy_party_attack_plan(plan_actor,false,false,plan_ref_work)
					if deferred!=exhaustive:failures.append("deferred party plan exact metadata parity")
					if not deferred.is_empty():plan_winners+=1
					plan_cases+=1
					checks+=1
	if plan_opt.rng.state!=plan_rng or not plan_opt.enemy_actions.is_empty() or plan_actor.pos!=Vector2i(4,4):failures.append("deferred party plan purity")
	checks+=1
	if plan_winners<=0 or int(plan_fast_work.full)>=int(plan_ref_work.full) or int(plan_fast_work.targeted)<=0:failures.append("deferred party plan work coverage")
	checks+=1
	print("KINDRIA_DEFERRED_PARTY_WORK cases=%d winners=%d optimized=%d reference=%d targeted=%d"%[plan_cases,plan_winners,int(plan_fast_work.full),int(plan_ref_work.full),int(plan_fast_work.targeted)])
	# Eight-direction aim is required, not merely diagonal footprint support.
	var octant_fixture=Rules.new()
	for octant_y in range(1,8):
		for octant_x in range(1,8):octant_fixture.cells[Vector2i(octant_x,octant_y)]=true
	var octant_origin:=Vector2i(4,4)
	var octant_actor:Dictionary={"uid":960,"pos":Vector2i(1,1),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12}
	octant_fixture.enemies.append(octant_actor)
	var octant_rng:int=octant_fixture.rng.state
	for octant_heading in Rules.DIR8:
		for octant_pattern in ["line","front"]:
			var octant_target:Vector2i=octant_origin+octant_heading
			if octant_fixture.attack_aim(octant_origin,octant_target,octant_pattern,1)!=octant_heading:failures.append("eight direction live attack selection")
			checks+=1
			if octant_fixture.enemy_projected_attack_aim(octant_actor,octant_origin,octant_target,octant_pattern,1)!=octant_heading:failures.append("eight direction projected attack selection")
			checks+=1
	for octant_heading in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var octant_target:Vector2i=octant_origin+octant_heading*2
		if octant_fixture.attack_aim(octant_origin,octant_target,"line",2)!=octant_heading:failures.append("diagonal long range attack")
		checks+=1
		var side_tile:Vector2i=octant_origin+Vector2i(octant_heading.x,0)
		octant_fixture.cells.erase(side_tile)
		if octant_fixture.attack_aim(octant_origin,octant_target,"line",2)!=Vector2i.ZERO:failures.append("diagonal attack cannot cut blocked corner")
		checks+=1
		octant_fixture.cells[side_tile]=true
	if octant_fixture.rng.state!=octant_rng or not octant_fixture.enemy_actions.is_empty() or octant_actor.pos!=Vector2i(1,1):failures.append("eight direction planning purity")
	checks+=1
	print("KINDRIA_EIGHT_DIRECTION_SELECTION checks=41")
	octant_actor.pos=Vector2i(2,2)
	octant_fixture.player=Vector2i(5,5)
	if not octant_fixture.enemy_relief_blocks_lane(octant_actor,Vector2i(3,3),octant_fixture.player) or octant_fixture.enemy_relief_blocks_lane(octant_actor,Vector2i(3,2),octant_fixture.player):failures.append("diagonal friendly lane exact segment")
	checks+=1
	octant_fixture.cells.erase(Vector2i(3,2))
	if octant_fixture.enemy_relief_blocks_lane(octant_actor,Vector2i(3,3),octant_fixture.player):failures.append("blocked diagonal lane releases reservation")
	checks+=1
	if recovery_sight.enemy_projected_attack_aim(sight_actor,Vector2i(1,1),recovery_sight.player,"radius",1)!=Vector2i.ZERO:failures.append("projected symmetric unreachable target")
	checks+=1
	recovery_sight.enemies.pop_back();sight_actor.pos=projection_origin
	if sight_actor.pp_primary!=12 or not recovery_sight.enemy_actions.is_empty():failures.append("projected symmetric planning purity")
	checks+=1
	# All attack-position scorers must account for the moving actor's vacancy.
	var projection_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):projection_fixture.cells[Vector2i(x,y)]=true
	projection_fixture.player=Vector2i(4,4)
	var projection_actor:Dictionary={"uid":620,"pos":Vector2i(4,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	projection_fixture.enemies.append(projection_actor)
	var projected_post:=Vector2i(4,6)
	var projected_kits:Array[Dictionary]=[{"pattern":"line","reach":3,"value":5.0}]
	if projection_fixture.attack_aim(projected_post,projection_fixture.player,"line",3)!=Vector2i.ZERO or projection_fixture.enemy_projected_attack_aim(projection_actor,projected_post,projection_fixture.player,"line",3)==Vector2i.ZERO:failures.append("projected self vacancy fixture")
	checks+=1
	if projection_fixture.enemy_decision_attack_value(projection_actor,projected_post,projection_fixture.player)<=0.0 or projection_fixture.enemy_foresight_post_value(projection_actor,projected_kits,projected_post,projection_fixture.player)!=5.0:failures.append("projected decision and foresight agree")
	checks+=1
	projection_actor.pos=Vector2i(5,5)
	projection_fixture.enemies.append({"uid":621,"pos":Vector2i(4,5),"hp":30,"kind":0})
	if projection_fixture.enemy_decision_attack_value(projection_actor,projected_post,projection_fixture.player)>0.0 or projection_fixture.enemy_foresight_post_value(projection_actor,projected_kits,projected_post,projection_fixture.player)>0.0:failures.append("projected scorers retain other actor obstruction")
	checks+=1
	if projection_actor.pos!=Vector2i(5,5) or projection_actor.pp_primary!=12 or projection_fixture.enemies.size()!=2 or not projection_fixture.enemy_actions.is_empty():failures.append("projected scorer purity")
	checks+=1
	# Projected defenses must use the future firing position, not the current one.
	projection_fixture.enemies.pop_back();projection_actor.pos=Vector2i(4,5)
	var projection_rng:int=projection_fixture.rng.state
	var projection_skill:Array=projection_fixture.signature_skill(projection_actor)
	projection_fixture.player_boons["mirror_veil"]=2
	if projection_fixture.enemy_opportunity_damage(projection_actor,projection_skill,false)!=0 or projection_fixture.enemy_opportunity_damage_at(projection_actor,projection_skill,false,false,projected_post)<=0:failures.append("projected mirror uses firing distance")
	checks+=1
	if projection_fixture.enemy_decision_attack_value(projection_actor,projected_post,projection_fixture.player)<=0.0:failures.append("projected ranged escape from mirror")
	checks+=1
	projection_fixture.player_boons.clear();projection_actor.species="rootgnawer"
	projection_fixture.player_boons["magnet"]=3
	if projection_fixture.enemy_opportunity_damage_at(projection_actor,projection_fixture.signature_skill(projection_actor),false,false,projection_actor.pos)!=0:failures.append("projected magnet blocks ground")
	checks+=1
	projection_fixture.gravity_active=true
	if projection_fixture.enemy_opportunity_damage_at(projection_actor,projection_fixture.signature_skill(projection_actor),false,false,projection_actor.pos)<=0:failures.append("projected gravity restores ground")
	checks+=1
	projection_fixture.gravity_active=false;projection_fixture.player_boons.clear();projection_actor.species="leafwisp"
	if projection_actor.pos!=Vector2i(4,5) or projection_actor.pp_primary!=12 or projection_fixture.rng.state!=projection_rng or not projection_fixture.enemy_actions.is_empty():failures.append("projected defense forecast purity")
	checks+=1
	# Multi-step foresight must use the same projected defense rules.
	projection_fixture.player_boons["mirror_veil"]=2
	var projected_real_kits:Array[Dictionary]=projection_fixture.enemy_foresight_kits(projection_actor)
	if projected_real_kits.is_empty() or projection_fixture.enemy_foresight_post_value(projection_actor,projected_real_kits,projection_actor.pos,projection_fixture.player)!=0.0:failures.append("foresight reflected current post")
	checks+=1
	if projection_fixture.enemy_foresight_post_value(projection_actor,projected_real_kits,projected_post,projection_fixture.player)<=0.0:failures.append("foresight ranged post bypasses mirror")
	checks+=1
	projection_fixture.player_boons.clear();projection_fixture.shield_kind="protect";projection_fixture.shield_turns=2
	if projection_fixture.enemy_foresight_post_value(projection_actor,projected_real_kits,projected_post,projection_fixture.player)!=0.0:failures.append("foresight protected post excluded")
	checks+=1
	projection_fixture.shield_kind="";projection_fixture.shield_turns=0
	if projection_fixture.enemy_foresight_post_value(projection_actor,projected_real_kits,projected_post,projection_fixture.player)<=0.0 or projection_actor.pos!=Vector2i(4,5) or projection_actor.pp_primary!=12 or projection_fixture.rng.state!=projection_rng or not projection_fixture.enemy_actions.is_empty():failures.append("foresight defense restoration purity")
	checks+=1
	# Global immunities must be excluded before the bounded route search.
	projection_actor.species="eelstrix";projection_actor["personality_enabled"]=true
	projection_fixture.trained_profile={"types":["ground"],"level":24,"nature":0,"ev":[0,0,0,0,0,0]}
	# Explorers mode converts elemental immunity into half effectiveness.
	var resistant_kits:Array[Dictionary]=projection_fixture.enemy_foresight_kits(projection_actor)
	if resistant_kits.is_empty() or not is_equal_approx(Rules.type_multiplier("electric",["ground"]),.5):failures.append("foresight explorers resistance retains kit")
	checks+=1
	projection_fixture.trained_profile["types"]=["water"]
	var effective_kits:Array[Dictionary]=projection_fixture.enemy_foresight_kits(projection_actor)
	if effective_kits.is_empty() or resistant_kits.is_empty() or float(effective_kits[0].value)<=float(resistant_kits[0].value):failures.append("foresight effective type improves kit value")
	checks+=1
	projection_fixture.player_boons["mirror_veil"]=2
	if projection_fixture.enemy_foresight_kits(projection_actor).is_empty():failures.append("foresight local mirror retains ranged kit")
	checks+=1
	projection_fixture.player_boons.clear()
	projection_fixture.shield_kind="protect";projection_fixture.shield_turns=2
	if not projection_fixture.enemy_foresight_kits(projection_actor).is_empty():failures.append("foresight global protect removes kit")
	checks+=1
	projection_fixture.shield_kind="endure";projection_fixture.shield_turns=2
	var projection_saved_hp:int=projection_fixture.hp
	projection_fixture.hp=1
	if not projection_fixture.enemy_foresight_kits(projection_actor).is_empty():failures.append("foresight zero damage endure removes kit")
	checks+=1
	projection_fixture.hp=projection_saved_hp
	projection_fixture.shield_kind="";projection_fixture.shield_turns=0
	projection_fixture.trained_profile.clear();projection_actor.species="leafwisp";projection_actor.erase("personality_enabled")
	if projection_actor.pos!=Vector2i(4,5) or projection_actor.pp_primary!=12 or projection_fixture.rng.state!=projection_rng or not projection_fixture.enemy_actions.is_empty():failures.append("foresight global pruning purity")
	checks+=1
	# Freshly validated route kits must match full damage evaluation at every post.
	var projection_parity:bool=true
	for defense in ["none","mirror_veil","protect","magnet"]:
		projection_fixture.player_boons.clear();projection_fixture.shield_kind="";projection_fixture.shield_turns=0
		if defense=="protect":projection_fixture.shield_kind="protect";projection_fixture.shield_turns=2
		elif defense!="none":projection_fixture.player_boons[defense]=2
		var fresh_kits:Array[Dictionary]=projection_fixture.enemy_foresight_kits(projection_actor)
		for y in range(1,8):
			for x in range(1,8):
				var post:=Vector2i(x,y)
				if projection_fixture.enemy_foresight_post_value(projection_actor,fresh_kits,post,projection_fixture.player,true)!=projection_fixture.enemy_foresight_post_value(projection_actor,fresh_kits,post,projection_fixture.player):projection_parity=false
	if not projection_parity:failures.append("foresight fresh kit fast path parity")
	checks+=1
	# Compare all post values against exhaustive evaluation in both kit orders.
	var foresight_work_fast:Dictionary={"aim_checks":0}
	var foresight_work_full:Dictionary={"aim_checks":0}
	var foresight_test_kits:Array[Dictionary]=[{"pattern":"line","reach":3,"value":5.0},{"pattern":"line","reach":3,"value":2.0},{"pattern":"radius","reach":2,"value":4.0}]
	projection_fixture.player_boons.clear();projection_fixture.shield_kind="";projection_fixture.shield_turns=0
	for foresight_order in range(2):
		for fy in range(1,8):
			for fx in range(1,8):
				var test_post:=Vector2i(fx,fy)
				if projection_fixture.enemy_foresight_post_value(projection_actor,foresight_test_kits,test_post,projection_fixture.player,false,true,foresight_work_fast)!=projection_fixture.enemy_foresight_post_value(projection_actor,foresight_test_kits,test_post,projection_fixture.player,false,false,foresight_work_full):failures.append("foresight dominated kit parity")
				checks+=1
		foresight_test_kits.reverse()
	if int(foresight_work_fast.aim_checks)>=int(foresight_work_full.aim_checks):failures.append("foresight dominated kits reduce aim checks")
	checks+=1
	print("KINDRIA_FORESIGHT_KIT_WORK optimized=%d reference=%d"%[int(foresight_work_fast.aim_checks),int(foresight_work_full.aim_checks)])
	projection_fixture.player_boons.clear();projection_fixture.shield_kind="";projection_fixture.shield_turns=0
	var old_kits:Array[Dictionary]=projection_fixture.enemy_foresight_kits(projection_actor)
	projection_fixture.shield_kind="protect";projection_fixture.shield_turns=2
	if projection_fixture.enemy_foresight_post_value(projection_actor,old_kits,projected_post,projection_fixture.player)!=0.0:failures.append("foresight external stale kits revalidated")
	checks+=1
	projection_fixture.shield_kind="";projection_fixture.shield_turns=0
	if projection_actor.pos!=Vector2i(4,5) or projection_actor.pp_primary!=12 or projection_fixture.rng.state!=projection_rng or not projection_fixture.enemy_actions.is_empty():failures.append("foresight fast path purity")
	checks+=1
	# A rear actor may prepare a staging tile, but never claim the live ray.
	var stage_fixture=Rules.new()
	stage_fixture.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(1,9):
		for x in range(1,9):stage_fixture.cells[Vector2i(x,y)]=true
	stage_fixture.player=Vector2i(4,4);stage_fixture.stairs=Vector2i(8,8);stage_fixture.relic=Vector2i(8,7);stage_fixture.turns=22
	var stage_actor:Dictionary={"uid":701,"pos":Vector2i(6,6),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":1,"stall_turn":21,"stall_target":Vector2i(4,4)}
	var stage_ranged:Dictionary={"uid":702,"pos":Vector2i(6,4),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	stage_fixture.enemies.append(stage_actor);stage_fixture.enemies.append(stage_ranged)
	for d in [Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		stage_fixture.enemies.append({"uid":710+stage_fixture.enemies.size(),"pos":stage_fixture.player+d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
	var stage_step:Vector2i=stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)
	if stage_step not in [Vector2i(5,6),Vector2i(6,5)] or stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player)!=stage_step:failures.append("lane staging fallback moves toward reserved post")
	checks+=1
	if stage_actor.pos!=Vector2i(6,6) or stage_ranged.pp_primary!=12 or not stage_fixture.enemy_actions.is_empty():failures.append("lane staging planning purity")
	checks+=1
	stage_actor.pos=stage_step
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_step:failures.append("lane staging stops instead of orbiting")
	checks+=1
	stage_actor.pos=Vector2i(6,6)
	stage_fixture.traps[Vector2i(5,6)]="snare";stage_fixture.traps[Vector2i(6,5)]="snare"
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_actor.pos:failures.append("lane staging rejects unsafe steps")
	checks+=1
	stage_fixture.traps.clear();stage_ranged["cooldown"]=1
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_actor.pos:failures.append("lane staging requires active firing reservation")
	checks+=1
	# The staging tile can look closer while all intermediate access is blocked.
	stage_ranged["cooldown"]=0
	stage_fixture.traps[Vector2i(5,5)]="snare"
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_actor.pos:failures.append("lane staging rejects trapped intermediate access")
	checks+=1
	stage_fixture.traps.clear()
	stage_fixture.enemies.append({"uid":799,"pos":Vector2i(5,5),"hp":30,"kind":0,"species":"rootgnawer","pp_primary":0,"pp_secondary":0})
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_actor.pos:failures.append("lane staging rejects occupied intermediate access")
	checks+=1
	stage_fixture.enemies.pop_back()
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player) not in [Vector2i(5,6),Vector2i(6,5)]:failures.append("lane staging rechecks newly available intermediate access")
	checks+=1
	# Preserve exact staging choices with fresh occupancy and fixed-target LOS.
	# Rotate the known working fixture, then vary blockers and firing readiness.
	var ce72_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"stage_snapshot_builds":0,"recovery_los_checks":0,"recovery_los_hits":0}
	var ce72_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"stage_snapshot_builds":0,"recovery_los_checks":0,"recovery_los_hits":0}
	var ce72_cases:int=0
	var ce72_moves:int=0
	for ce72_axis in Rules.DIR:
		var ce72=Rules.new()
		for ce72_y in range(1,9):
			for ce72_x in range(1,9):ce72.cells[Vector2i(ce72_x,ce72_y)]=true
		ce72.player=Vector2i(4,4);ce72.stairs=Vector2i(8,8);ce72.relic=Vector2i(8,7);ce72.turns=22
		var ce72_side:=Vector2i(-ce72_axis.y,ce72_axis.x)
		var ce72_origin:Vector2i=ce72.player+ce72_axis*2+ce72_side*2
		var ce72_actor:Dictionary={"uid":721,"pos":ce72_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"stall_count":1,"stall_turn":21,"stall_target":ce72.player}
		var ce72_ranged:Dictionary={"uid":722,"pos":ce72.player+ce72_axis*2,"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
		ce72.enemies.append(ce72_actor);ce72.enemies.append(ce72_ranged)
		for ce72_d in [-ce72_axis,ce72_side,-ce72_side]:
			ce72.enemies.append({"uid":730+ce72.enemies.size(),"pos":ce72.player+ce72_d,"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0})
		var ce72_access:Vector2i=ce72.player+ce72_axis+ce72_side
		var ce72_ally:Dictionary={"uid":729,"pos":ce72_access,"hp":0}
		ce72.allies.append(ce72_ally)
		var ce72_rng:int=ce72.rng.state
		for ce72_legacy in [true,false]:
			ce72.ai_legacy_cardinal_replay=ce72_legacy
			for ce72_mask in range(16):
				ce72_ranged["cooldown"]=1 if (ce72_mask & 1)!=0 else 0
				ce72_ally.hp=20 if (ce72_mask & 2)!=0 else 0
				if (ce72_mask & 4)!=0:ce72.traps[ce72_access]="snare"
				if (ce72_mask & 8)!=0:ce72.cells.erase(ce72_access)
				var ce72_actual:Vector2i=ce72.enemy_firing_lane_stage_step(ce72_actor,ce72.player,true,ce72_fast,true)
				var ce72_expected:Vector2i=ce72.enemy_firing_lane_stage_step(ce72_actor,ce72.player,true,ce72_ref,false)
				if ce72_actual!=ce72_expected:failures.append("staging local context exact parity")
				if ce72_actual!=ce72_origin:
					ce72_moves+=1
					if not ce72.step_clear(ce72_origin,ce72_actual-ce72_origin) or not ce72.enemy_ambush_safe_tile(ce72_actual):failures.append("staging local context legal move")
				ce72_cases+=1;checks+=1
				ce72.traps.clear();ce72.cells[ce72_access]=true
		if ce72_actor.pos!=ce72_origin or ce72_ranged.pp_primary!=12 or ce72.rng.state!=ce72_rng or not ce72.enemy_actions.is_empty():failures.append("staging local context purity")
		checks+=1
	if ce72_moves<=0 or int(ce72_fast.occupancy_reads)<=0 or int(ce72_fast.occupancy_scans)!=0 or int(ce72_fast.occupancy_reads)!=int(ce72_ref.occupancy_scans) or int(ce72_fast.stage_snapshot_builds)<=0:failures.append("staging local context occupancy work")
	checks+=1
	if int(ce72_fast.recovery_los_checks)+int(ce72_fast.recovery_los_hits)!=int(ce72_ref.recovery_los_checks):failures.append("staging local context visibility work")
	checks+=1
	print("KINDRIA_STAGING_CONTEXT cases=%d moves=%d scans=%d/%d snapshots=%d los=%d/%d hits=%d"%[ce72_cases,ce72_moves,int(ce72_fast.occupancy_scans),int(ce72_ref.occupancy_scans),int(ce72_fast.stage_snapshot_builds),int(ce72_fast.recovery_los_checks),int(ce72_ref.recovery_los_checks),int(ce72_fast.recovery_los_hits)])
	# Staging must not start the long detour cooldown or mask attack routes.
	var stage_next:Vector2i=stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)!=stage_actor.pos or stage_next==stage_actor.pos:failures.append("staging separated from direct attack recovery")
	checks+=1
	stage_actor["unstall_turn"]=17
	stage_fixture.enemy_commit_recovery(stage_actor,stage_actor.pos,stage_actor.pos,"stage")
	if stage_actor.has("stage_turn"):failures.append("cancelled staging does not commit")
	checks+=1
	stage_fixture.enemy_commit_recovery(stage_actor,stage_actor.pos,stage_next,"stage")
	if int(stage_actor.unstall_turn)!=17 or int(stage_actor.stage_turn)!=22 or stage_actor.recovery_mode!="stage":failures.append("staging preserves detour cooldown")
	checks+=1
	# A commit describes the destination; apply the real movement before
	# checking the guard bound to that position.
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_next:failures.append("staging guard does not suppress replanning from displaced origin")
	checks+=1
	stage_actor.pos=stage_next
	if stage_fixture.enemy_firing_lane_stage_step(stage_actor,stage_fixture.player)!=stage_actor.pos:failures.append("staging retry guard prevents repeated preparation at committed destination")
	checks+=1
	stage_fixture.turns=23;stage_ranged["cooldown"]=1
	# A staging movement does not record a stall. Preserve the actual previous
	# timestamp instead of manufacturing consecutive stall evidence.
	if int(stage_actor.stall_turn)!=21 or stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)==stage_actor.pos:failures.append("staging reentry after committed move without another stall")
	checks+=1
	stage_actor["unstall_turn"]=22
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)==stage_actor.pos:failures.append("staging reentry overrides stale detour cooldown after release")
	checks+=1
	stage_ranged["cooldown"]=0
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)!=stage_actor.pos:failures.append("staging reentry preserves still active ray")
	checks+=1
	stage_ranged["cooldown"]=1;stage_fixture.shield_kind="protect";stage_fixture.shield_turns=1
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)!=stage_actor.pos:failures.append("staging reentry respects protect")
	checks+=1
	stage_fixture.shield_kind="";stage_fixture.shield_turns=0;stage_fixture.turns=25
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)!=stage_actor.pos:failures.append("staging reentry expires")
	checks+=1
	# Staging is evidence about a specific committed position, not a permanent permission.
	stage_fixture.turns=23
	stage_actor.pos=Vector2i(6,6)
	if stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)!=stage_actor.pos:failures.append("staging reentry rejects displaced actor")
	checks+=1
	stage_actor.pos=stage_next
	if stage_actor.get("stage_position",Vector2i.ZERO)!=stage_next or stage_fixture.enemy_unstall_step(stage_actor,stage_fixture.player,false)==stage_actor.pos:failures.append("staging reentry accepts committed position")
	checks+=1
	stage_fixture.enemy_actions.append({"uid":701,"phase":"move","from":stage_actor.pos,"to":Vector2i(6,6)})
	stage_fixture.enemy_clear_acted_frontline_holds()
	if stage_actor.has("stage_turn") or stage_actor.has("stage_target") or stage_actor.has("stage_position"):failures.append("ordinary action clears superseded staging memory")
	checks+=1
	stage_fixture.enemy_actions.clear()
	stage_fixture.enemy_commit_recovery(stage_actor,stage_actor.pos,Vector2i(6,6),"stage")
	stage_actor.pos=Vector2i(6,6)
	stage_fixture.enemy_actions.append({"uid":701,"phase":"move","from":stage_next,"to":stage_actor.pos})
	stage_fixture.enemy_clear_acted_frontline_holds()
	if stage_actor.get("stage_position",Vector2i.ZERO)!=stage_actor.pos:failures.append("phase cleanup preserves freshly committed staging")
	checks+=1
	stage_fixture.enemy_commit_recovery(stage_actor,stage_actor.pos,stage_next,"detour")
	if stage_actor.has("stage_position") or int(stage_actor.unstall_turn)!=stage_fixture.turns:failures.append("successful detour consumes staging memory")
	checks+=1
	# Expiry must work even when the creature takes no action.
	stage_actor["stage_turn"]=stage_fixture.turns
	stage_actor["stage_target"]=stage_fixture.player
	stage_actor["stage_position"]=stage_actor.pos
	stage_fixture.enemy_expire_frontline_holds(stage_actor)
	if not stage_actor.has("stage_position"):failures.append("staging expiry preserves fresh evidence")
	checks+=1
	stage_fixture.turns+=3
	stage_fixture.enemy_expire_frontline_holds(stage_actor)
	if stage_actor.has("stage_turn") or stage_actor.has("stage_target") or stage_actor.has("stage_position"):failures.append("staging expiry clears stale evidence")
	checks+=1
	stage_actor["stage_turn"]=stage_fixture.turns
	stage_actor["stage_target"]=stage_fixture.player
	stage_actor["stage_position"]=stage_next
	stage_fixture.enemy_expire_frontline_holds(stage_actor)
	if stage_actor.has("stage_position"):failures.append("staging expiry clears displaced evidence")
	checks+=1
	stage_actor["stage_target"]=stage_fixture.player
	stage_fixture.enemy_expire_frontline_holds(stage_actor)
	if stage_actor.has("stage_target"):failures.append("staging expiry clears incomplete evidence")
	checks+=1
	stage_actor["stage_turn"]=stage_fixture.turns
	stage_actor["stage_position"]=stage_actor.pos
	stage_fixture.enemy_expire_frontline_holds(stage_actor)
	if stage_actor.has("stage_position") or stage_actor.has("stage_turn"):failures.append("staging expiry rejects missing target even with valid age and position")
	checks+=1
	print("KINDRIA_ANTI_STALL checks=247")
	# A direct witness may report a tile, but a listener cannot relay it.
	var comm=Rules.new()
	for x in range(1,4):comm.cells[Vector2i(x,3)]=true
	for y in range(1,4):comm.cells[Vector2i(1,y)]=true
	for y in range(3,6):comm.cells[Vector2i(3,y)]=true
	comm.cells[Vector2i(8,8)]=true
	comm.player=Vector2i(3,5);comm.stairs=Vector2i(9,9);comm.relic=Vector2i(9,8)
	var listener:Dictionary={"uid":0,"pos":Vector2i(1,3),"hp":20,"max_hp":20,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var witness:Dictionary={"uid":1,"pos":Vector2i(3,3),"hp":20,"max_hp":20,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var remote:Dictionary={"uid":2,"pos":Vector2i(1,1),"hp":20,"max_hp":20,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	comm.enemies.append(listener);comm.enemies.append(witness);comm.enemies.append(remote)
	comm.turns=10
	comm.enemy_share_alerts(comm.player)
	if listener.get("alert_tile")!=comm.player or listener.get("alert_source")!=1 or listener.get("alert_until")!=12 or witness.has("alert_tile"):failures.append("communication first-hand local report")
	checks+=1
	if remote.has("alert_tile"):failures.append("communication no relay or wall crossing")
	checks+=1
	comm.player=Vector2i(8,8)
	comm.turns=11;comm.enemy_share_alerts(comm.player)
	if comm.enemy_pursuit_target(listener,comm.player)!=Vector2i(3,5) or listener.get("alert_until")!=12:failures.append("communication stale report not refreshed")
	checks+=1
	listener["last_seen_player"]=Vector2i(2,3);listener["last_seen_turn"]=11;listener["last_seen_until"]=15
	if comm.enemy_pursuit_target(listener,comm.player)!=Vector2i(2,3):failures.append("communication firsthand memory precedence")
	checks+=1
	listener.erase("last_seen_player");listener.erase("last_seen_turn");listener.erase("last_seen_until")
	comm.turns=13
	if comm.enemy_alert_target(listener)!=listener.pos or listener.has("alert_tile"):failures.append("communication report expiry")
	checks+=1
	comm.player=Vector2i(3,5)
	witness["sleep_turns"]=2
	comm.enemy_share_alerts(comm.player)
	if listener.has("alert_tile"):failures.append("communication sleeping witness")
	witness.erase("sleep_turns")
	checks+=1
	listener["confusion_turns"]=2
	comm.enemy_share_alerts(comm.player)
	if listener.has("alert_tile"):failures.append("communication confused listener")
	listener.erase("confusion_turns")
	checks+=1
	comm.charge_phase="vanish"
	comm.enemy_share_alerts(comm.player)
	if listener.has("alert_tile"):failures.append("communication hidden charge")
	comm.charge_phase=""
	checks+=1
	comm.enemy_share_alerts(comm.player)
	comm.player_boons["decoy"]=2
	comm.enemy_share_alerts(comm.player)
	if listener.has("alert_tile"):failures.append("communication decoy invalidates reports")
	comm.player_boons.clear()
	checks+=1
	comm.enemy_turn_actions()
	var listener_moves:int=0
	for action in comm.enemy_actions:
		if int(action.get("uid",-1))==0 and action.get("phase","")=="move":listener_moves+=1
	if listener.pos!=Vector2i(2,3) or listener_moves!=1 or listener.pp_primary!=0:failures.append("communication real single investigation movement")
	checks+=1
	print("KINDRIA_ENEMY_COMMUNICATION checks=10")
	# Temperament influences ordinary choices, not actual damage or PP.
	var personality=Rules.new()
	for y in range(1,9):
		for x in range(1,9):personality.cells[Vector2i(x,y)]=true
	personality.player=Vector2i(4,4);personality.stairs=Vector2i(8,8);personality.relic=Vector2i(8,7)
	var cautious:Dictionary={"uid":0,"pos":Vector2i(3,4),"hp":20,"max_hp":20,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	personality.enemies.append(cautious)
	if personality.enemy_combat_personality(cautious)!="cautious" or personality.enemy_combat_personality({"species":"rootgnawer"})!="territorial" or personality.enemy_combat_personality({"species":"bramble_pup"})!="hunter" or personality.enemy_combat_personality({"species":"mossmite"})!="defender" or personality.enemy_combat_personality({"species":"eelstrix"})!="opportunist":failures.append("personality mapping")
	checks+=1
	if personality.enemy_cautious_spacing_step(cautious,personality.player)!=cautious.pos:failures.append("personality no spacing without threat")
	checks+=1
	personality.player_stages["attack"]=2
	var spacing:Vector2i=personality.enemy_cautious_spacing_step(cautious,personality.player)
	if spacing!=Vector2i(2,4) or cautious.pos!=Vector2i(3,4) or cautious.pp_primary!=12:failures.append("personality cautious spacing purity")
	checks+=1
	personality.traps[spacing]="snare"
	if personality.enemy_cautious_spacing_step(cautious,personality.player)==spacing:failures.append("personality hazard avoidance")
	personality.traps.clear()
	checks+=1
	cautious["spacing_count"]=2
	if personality.enemy_cautious_spacing_step(cautious,personality.player)!=cautious.pos:failures.append("personality spacing cap")
	cautious.erase("spacing_count")
	checks+=1
	cautious["windup"]=true
	if personality.enemy_cautious_spacing_step(cautious,personality.player)!=cautious.pos:failures.append("personality preserves charged attack")
	cautious.erase("windup")
	checks+=1
	personality.enemy_turn_actions()
	if cautious.pos!=spacing or cautious.pp_primary!=12 or cautious.get("spacing_count",0)!=1 or personality.enemy_actions.size()!=1 or personality.enemy_actions[0].get("phase","")!="move":failures.append("personality actual movement budget")
	checks+=1
	var hunter:Dictionary={"species":"bramble_pup","ecology_role":"hunter","personality_enabled":true}
	if personality.enemy_memory_duration(hunter)!=5 or personality.enemy_memory_duration({"species":"bramble_pup","ecology_role":"hunter"})!=4:failures.append("personality hunter memory")
	checks+=1
	var opportunist:Dictionary={"species":"eelstrix","personality_enabled":true}
	var opportunist_skill:Array=personality.signature_skill(opportunist)
	if personality.enemy_personality_bonus(opportunist,opportunist_skill,1.0)<=0.0 or personality.enemy_personality_bonus(opportunist,opportunist_skill,0.0)!=0.0 or personality.enemy_personality_control_bonus(opportunist)<=0.0:failures.append("personality useful effect only")
	checks+=1
	var territorial:Dictionary={"uid":1,"pos":Vector2i(2,2),"hp":20,"kind":0,"species":"rootgnawer","ecology_home":Vector2i(4,2),"personality_enabled":true}
	personality.enemies.clear();personality.enemies.append(territorial)
	if personality.enemy_territorial_idle_step(territorial)!=Vector2i(3,2):failures.append("personality territorial home return")
	checks+=1
	territorial["monster_house"]=true
	if personality.enemy_territorial_idle_step(territorial)!=territorial.pos:failures.append("personality house territory exception")
	checks+=1
	print("KINDRIA_COMBAT_PERSONALITY checks=11")
	# Actual resolved outcomes inform future preferences, not damage formulas.
	var combat_memory=Rules.new()
	for y in range(1,8):
		for x in range(1,8):combat_memory.cells[Vector2i(x,y)]=true
	combat_memory.player=Vector2i(4,4);combat_memory.stairs=Vector2i(7,7);combat_memory.relic=Vector2i(7,6)
	var memory_actor:Dictionary={"uid":0,"pos":Vector2i(3,4),"hp":40,"max_hp":40,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":10}
	combat_memory.enemies.append(memory_actor)
	combat_memory.turns=20
	var memory_skill:Array=combat_memory.signature_skill(memory_actor)
	var original_score:float=combat_memory.enemy_attack_score(memory_actor,memory_skill,false)
	combat_memory.enemy_remember_result(memory_actor,-1,"primary",.5,false,false)
	if combat_memory.enemy_attack_score(memory_actor,memory_skill,false)>=original_score or combat_memory.enemy_observed_attack_weight(memory_actor,-1,"secondary")!=1.0:failures.append("combat memory slot-specific resistance")
	checks+=1
	combat_memory.enemy_remember_result(memory_actor,-1,"primary",0.0,true,false)
	combat_memory.enemy_remember_result(memory_actor,-1,"primary",0.0,false,true)
	if combat_memory.enemy_observed_attack_weight(memory_actor,-1,"primary")!=.85:failures.append("combat memory ignores miss and protection")
	checks+=1
	combat_memory.enemy_remember_result(memory_actor,1000,"primary",2.0,false,false)
	if combat_memory.enemy_observed_attack_weight(memory_actor,1000,"primary")<=1.0 or combat_memory.enemy_observed_attack_weight(memory_actor,-1,"primary")!=.85:failures.append("combat memory target isolation")
	checks+=1
	combat_memory.turns=27
	if combat_memory.enemy_observed_attack_weight(memory_actor,-1,"primary")!=1.0:failures.append("combat memory expiry")
	checks+=1
	for target_uid in range(1010,1022):
		combat_memory.turns+=1
		combat_memory.enemy_remember_result(memory_actor,target_uid,"primary",.5,false,false)
	if memory_actor.combat_observations.size()!=Rules.ENEMY_MEMORY_CAP or memory_actor.combat_observations.has("-1:primary"):failures.append("combat memory bounded eviction")
	checks+=1
	combat_memory.enemy_remember_incoming(memory_actor,9,"fire")
	if combat_memory.enemy_recent_threat(memory_actor):failures.append("combat memory trivial damage threshold")
	checks+=1
	combat_memory.enemy_remember_incoming(memory_actor,12,"fire")
	if not combat_memory.enemy_recent_threat(memory_actor) or combat_memory.enemy_cautious_spacing_step(memory_actor,combat_memory.player)!=Vector2i(2,4):failures.append("combat memory observed threat spacing")
	checks+=1
	combat_memory.turns+=4
	if combat_memory.enemy_recent_threat(memory_actor):failures.append("combat memory threat expiry")
	checks+=1
	combat_memory.player=Vector2i(6,4);combat_memory.cells.erase(Vector2i(5,4))
	combat_memory.enemy_remember_incoming(memory_actor,20,"fire")
	if combat_memory.enemy_recent_threat(memory_actor):failures.append("combat memory no unseen attacker inference")
	combat_memory.cells[Vector2i(5,4)]=true
	checks+=1
	combat_memory.player=Vector2i(4,4)
	memory_actor["pp_secondary"]=0
	combat_memory.enemy_turn_actions()
	if combat_memory.enemy_actions.size()!=1 or not memory_actor.combat_observations.has("-1:primary") or memory_actor.pp_primary!=11:failures.append("combat memory real attack records once")
	checks+=1
	print("KINDRIA_COMBAT_MEMORY checks=10")
	# Setup evaluates usable, visible follow-ups, not mere enemy proximity.
	var combo_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):combo_fixture.cells[Vector2i(x,y)]=true
	combo_fixture.player=Vector2i(4,4)
	var setup_actor:Dictionary={"uid":0,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"coralcrab","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_control":5}
	var follow_actor:Dictionary={"uid":1,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"bramble_pup","ecology_search_enabled":true,"pp_primary":10,"pp_secondary":0}
	combo_fixture.enemies.append(setup_actor);combo_fixture.enemies.append(follow_actor)
	var combo_move:Dictionary=Rules.MOVE_LIBRARY["eos_192"]
	var combo_debuff:Dictionary={"stat_changes":{"defense":-1}}
	var available:float=combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)
	if available<=0.0 or combo_fixture.enemy_combo_followup(follow_actor,combo_debuff,0)<=0.0:failures.append("combo available physical followup")
	checks+=1
	follow_actor.pp_primary=0
	if combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)!=0.0:failures.append("combo exhausted partner")
	checks+=1
	follow_actor.pp_primary=10;follow_actor["cooldown"]=2
	if combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)!=0.0:failures.append("combo cooldown partner")
	checks+=1
	follow_actor.cooldown=0;follow_actor["sleep_turns"]=2
	if combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)!=0.0:failures.append("combo incapacitated partner")
	checks+=1
	follow_actor.sleep_turns=0;follow_actor["sealed_moves"]=["primary"]
	if combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)!=0.0:failures.append("combo sealed attack")
	checks+=1
	follow_actor.sealed_moves=[];follow_actor.pos=Vector2i(6,6)
	if combo_fixture.enemy_combo_setup_bonus(setup_actor,combo_move)!=0.0:failures.append("combo unreachable followup")
	checks+=1
	follow_actor.pos=Vector2i(4,3)
	if combo_fixture.enemy_combo_followup(follow_actor,{"stat_changes":{"sp_defense":-1}},0)!=0.0:failures.append("combo irrelevant defense")
	checks+=1
	combo_fixture.player_stages["defense"]=-2
	if combo_fixture.enemy_combo_followup(follow_actor,combo_debuff,0)!=0.0:failures.append("combo redundant defense")
	checks+=1
	combo_fixture.player_stages.clear()
	var charged_skill:Array=combo_fixture.signature_skill(follow_actor).duplicate()
	charged_skill[1]=true
	var idle_charge_score:float=combo_fixture.enemy_attack_score(follow_actor,charged_skill,false)
	combo_fixture.player_boons["hostile_paralysis"]=5
	if combo_fixture.enemy_attack_score(follow_actor,charged_skill,false)<=idle_charge_score or combo_fixture.enemy_status_utility(setup_actor,combo_move)!=0.0:failures.append("combo charged window and no repeat paralysis")
	checks+=1
	if setup_actor.pp_control!=5 or follow_actor.pp_primary!=10 or not combo_fixture.enemy_actions.is_empty():failures.append("combo scoring pure")
	checks+=1
	print("KINDRIA_ATTACK_COMBINATIONS checks=10")
	# A setup must benefit actors who still have a turn, not spent actions.
	var sequencing=Rules.new()
	for y in range(1,8):
		for x in range(1,8):sequencing.cells[Vector2i(x,y)]=true
	sequencing.player=Vector2i(4,4)
	sequencing.hp=100;sequencing.max_hp=100
	var sequence_setup:Dictionary={"uid":1,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"coralcrab","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_control":5}
	var sequence_partner:Dictionary={"uid":2,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"bramble_pup","ecology_search_enabled":true,"pp_primary":10,"pp_secondary":0}
	sequencing.enemies.append(sequence_setup);sequencing.enemies.append(sequence_partner)
	var sequence_debuff:Dictionary={"stat_changes":{"defense":-1}}
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)<=0.0:failures.append("sequence later ready partner")
	checks+=1
	sequencing.enemies.reverse()
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence earlier spent partner excluded")
	sequencing.enemies.reverse()
	checks+=1
	sequence_partner.species="thornbeetle"
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence unstarted charge not immediate")
	checks+=1
	sequence_partner["windup"]=true;sequence_partner["aim"]=Vector2i.DOWN
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)<=0.0:failures.append("sequence committed charge can follow")
	checks+=1
	sequence_partner["aim"]=Vector2i.UP
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence fixed charge cannot reaim")
	checks+=1
	sequence_partner.erase("windup");sequence_partner.erase("aim");sequence_partner.species="bramble_pup"
	sequence_partner["sleep_turns"]=2
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence incapacitated followup")
	sequence_partner.erase("sleep_turns")
	checks+=1
	sequence_setup["whiffer_turns"]=2
	if sequencing.enemy_status_utility(sequence_setup,Rules.MOVE_LIBRARY["eos_192"])!=0.0:failures.append("sequence guaranteed status miss rejected")
	sequence_setup.erase("whiffer_turns")
	checks+=1
	if sequence_setup.pp_control!=5 or sequence_partner.pp_primary!=10 or not sequencing.enemy_actions.is_empty():failures.append("sequence scoring purity")
	checks+=1
	# The setup actor and follow-up actor must both have genuine contact.
	sequencing.enemy_phase_spent[2]=true
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence spent followup cannot contribute")
	checks+=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence future followup remains possible")
	checks+=1
	sequencing.enemy_phase_spent.clear()
	for hidden_phase in ["underground","airborne","vanish"]:
		sequencing.charge_phase=hidden_phase
		if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence concealed target "+hidden_phase)
	sequencing.charge_phase=""
	checks+=1
	sequence_setup["sleep_turns"]=2
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence incapacitated setup rejected")
	sequence_setup.erase("sleep_turns")
	checks+=1
	if sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)<=0.0 or sequence_setup.pp_control!=5 or sequence_partner.pp_primary!=10 or not sequencing.enemy_actions.is_empty():failures.append("sequence restored contact and purity")
	checks+=1
	sequence_partner["slow_turns"]=2
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0 or sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence slow skipped phase")
	checks+=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence slow next active phase")
	checks+=1
	sequence_partner["slow_turns"]=3
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0 or sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)<=0.0:failures.append("sequence slow active phase")
	checks+=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence slow next skipped phase")
	checks+=1
	sequence_partner["slow_turns"]=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0 or sequence_partner.slow_turns!=1 or sequence_partner.pp_primary!=10 or not sequencing.enemy_actions.is_empty():failures.append("sequence slow expiry and forecast purity")
	sequence_partner.erase("slow_turns")
	checks+=1
	# A valid attack footprint alone does not guarantee a damaging follow-up.
	var sequence_damage_rng:int=sequencing.rng.state
	sequencing.player_boons["mirror_veil"]=3
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0 or sequencing.enemy_combo_setup_bonus(sequence_setup,sequence_debuff)!=0.0:failures.append("sequence reflected primary excluded")
	checks+=1
	sequence_partner.pp_primary=0;sequence_partner.pp_secondary=10
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence reflected secondary excluded")
	checks+=1
	sequence_partner.pp_primary=10;sequence_partner.pp_secondary=0
	sequence_partner.species="thornbeetle";sequence_partner["windup"]=true;sequence_partner["aim"]=Vector2i.DOWN
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence reflected charged followup excluded")
	checks+=1
	sequencing.player_boons.erase("mirror_veil")
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0:failures.append("sequence charged followup restored")
	checks+=1
	sequence_partner.erase("windup");sequence_partner.erase("aim");sequence_partner.species="rootgnawer"
	sequencing.player_boons["magnet"]=3
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence ground immunity excluded")
	checks+=1
	sequencing.gravity_active=true
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0:failures.append("sequence gravity restores ground followup")
	checks+=1
	sequencing.gravity_active=false;sequencing.player_boons.clear();sequence_partner.species="bramble_pup"
	if sequence_partner.pp_primary!=10 or sequence_partner.pp_secondary!=0 or sequence_setup.pp_control!=5 or sequencing.rng.state!=sequence_damage_rng or not sequencing.enemy_actions.is_empty():failures.append("sequence damage gates preserve state")
	checks+=1
	# Follow-up estimates reflect staged accuracy instead of nominal attack power.
	sequence_partner["stages"]={"accuracy":10}
	var sequence_skill:Array=sequencing.signature_skill(sequence_partner)
	var sequence_high_score:float=sequencing.enemy_combo_damage_score(sequence_partner,sequence_skill,false)
	var sequence_high_followup:float=sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)
	sequence_partner.stages["accuracy"]=-10
	var sequence_low_score:float=sequencing.enemy_combo_damage_score(sequence_partner,sequence_skill,false)
	if sequence_high_score<=0.0 or sequence_low_score>=sequence_high_score or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)>sequence_high_followup:failures.append("sequence lower accuracy discounts forecast")
	checks+=1
	sequencing.player_stages["evasion"]=10
	if sequencing.enemy_combo_damage_score(sequence_partner,sequence_skill,false)>=sequence_low_score:failures.append("sequence player evasion discounts forecast")
	checks+=1
	sequence_partner["whiffer_turns"]=2
	if sequencing.enemy_combo_damage_score(sequence_partner,sequence_skill,false)!=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0:failures.append("sequence whiffer conservatively rejected")
	checks+=1
	sequence_partner.erase("whiffer_turns");sequence_partner.erase("stages");sequencing.player_stages.clear()
	if sequencing.rng.state!=sequence_damage_rng or sequence_partner.pp_primary!=10 or not sequencing.enemy_actions.is_empty():failures.append("sequence hit forecast purity")
	checks+=1
	# The next-action forecast cannot count a charge that has not begun.
	sequence_partner.species="thornbeetle"
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence future unstarted charge excluded")
	checks+=1
	sequence_partner.pp_secondary=10
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence future immediate secondary available")
	checks+=1
	sequence_partner.pp_secondary=0;sequence_partner["windup"]=true;sequence_partner["aim"]=Vector2i.DOWN
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence future committed charge available")
	checks+=1
	sequence_partner.erase("windup");sequence_partner.erase("aim");sequence_partner.species="bramble_pup"
	sequence_partner["cooldown"]=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence next phase cooldown boundary")
	checks+=1
	sequence_partner.erase("cooldown")
	if sequencing.rng.state!=sequence_damage_rng or sequence_partner.pp_primary!=10 or sequence_partner.pp_secondary!=0 or not sequencing.enemy_actions.is_empty():failures.append("sequence phase forecast purity")
	checks+=1
	# Temporary restrictions expire between phases, unlike PP or a sealed slot.
	sequence_partner["encore_turns"]=1;sequence_partner["encore_slot"]="secondary"
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)!=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence encore expires before next phase")
	checks+=1
	sequence_partner.encore_turns=2
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence encore remains active next phase")
	checks+=1
	sequence_partner.encore_turns=1;sequence_partner["sealed_moves"]=["primary"]
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence seal persists after encore expiry")
	checks+=1
	sequence_partner.erase("sealed_moves");sequence_partner.pp_primary=0
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence expired encore does not restore PP")
	checks+=1
	sequence_partner.pp_primary=10
	if sequencing.enemy_move_allowed(sequence_partner,"primary") or not sequencing.enemy_move_allowed(sequence_partner,"primary",1) or sequence_partner.encore_turns!=1 or sequence_partner.pp_primary!=10 or sequencing.rng.state!=sequence_damage_rng or not sequencing.enemy_actions.is_empty():failures.append("sequence temporal lock forecast purity")
	checks+=1
	sequence_partner.erase("encore_turns");sequence_partner.erase("encore_slot")
	# Forecast deterministic next-tick incapacitation without consuming RNG.
	sequence_partner["yawn_turns"]=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence yawn prevents future action only")
	checks+=1
	sequence_partner.yawn_turns=2
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence yawn not yet triggered")
	checks+=1
	sequence_partner.erase("yawn_turns");sequence_partner["perish_turns"]=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence perish prevents future action only")
	checks+=1
	sequence_partner["perish_immune"]=true
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence perish immunity preserves future action")
	checks+=1
	sequence_partner.erase("perish_immune");sequence_partner.perish_turns=2
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence perish not yet triggered")
	checks+=1
	if sequence_partner.perish_turns!=2 or sequence_partner.pp_primary!=10 or sequencing.rng.state!=sequence_damage_rng or not sequencing.enemy_actions.is_empty():failures.append("sequence pending status forecast purity")
	checks+=1
	sequence_partner.erase("perish_turns")
	# A partner can act now but not after a lethal deterministic status tick.
	sequence_partner.hp=2;sequence_partner["major_status"]="poison";sequence_partner["status_age"]=0
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,0)<=0.0 or sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence lethal poison tick")
	checks+=1
	sequence_partner.status_age=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence poison interval safe")
	checks+=1
	sequence_partner.hp=6;sequence_partner.major_status="burn";sequence_partner.status_age=20
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence lethal burn tick")
	checks+=1
	sequence_partner.major_status="toxic";sequence_partner.status_age=2;sequence_partner.hp=7
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence surviving toxic tick")
	checks+=1
	sequence_partner.hp=16;sequence_partner["max_hp"]=40;sequence_partner["curse_turns"]=3;sequence_partner["curse_age"]=1;sequence_partner["leech_turns"]=2;sequence_partner["leech_age"]=1
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)!=0.0:failures.append("sequence cumulative periodic damage lethal")
	checks+=1
	sequence_partner.hp=27
	if sequencing.enemy_combo_followup(sequence_partner,sequence_debuff,1)<=0.0:failures.append("sequence cumulative periodic damage survivable")
	checks+=1
	if sequence_partner.hp!=27 or sequence_partner.status_age!=2 or sequence_partner.curse_age!=1 or sequence_partner.leech_age!=1 or sequencing.rng.state!=sequence_damage_rng or sequence_partner.pp_primary!=10 or not sequencing.enemy_actions.is_empty():failures.append("sequence periodic forecast purity")
	checks+=1
	for key in ["major_status","status_age","max_hp","curse_turns","curse_age","leech_turns","leech_age"]:sequence_partner.erase(key)
	sequence_partner.hp=30
	print("KINDRIA_ATTACK_SEQUENCING checks=52")
	# Bounded search follows actual witnessed headings and explores alternatives.
	var hunter_search=Rules.new()
	hunter_search.ai_legacy_cardinal_replay=true # Archived cardinal search behavior.
	for y in range(1,10):
		for x in range(1,20):hunter_search.cells[Vector2i(x,y)]=true
	hunter_search.player=Vector2i(19,9);hunter_search.stairs=Vector2i(18,9);hunter_search.relic=Vector2i(18,8);hunter_search.turns=20
	var search_origin:=Vector2i(4,4)
	var hunter_actor:Dictionary={"uid":0,"pos":search_origin,"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"last_seen_player":search_origin,"last_seen_until":22,"search_heading":Vector2i.RIGHT,"search_heading_turn":19,"search_heading_anchor":search_origin}
	hunter_search.enemies.append(hunter_actor)
	if hunter_search.enemy_pursuit_target(hunter_actor,hunter_search.player)!=Vector2i(5,4) or int(hunter_actor.search_until)!=22:failures.append("hunter witnessed direction and bounded budget")
	checks+=1
	hunter_search.traps[Vector2i(5,4)]="snare"
	if hunter_search.enemy_search_target(hunter_actor)==Vector2i(5,4):failures.append("hunter avoids trap")
	hunter_search.traps.clear()
	checks+=1
	var peer_search:Dictionary={"uid":1,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"leafwisp","ecology_search_enabled":true,"search_anchor":search_origin,"search_until":22,"search_claim":Vector2i(5,4),"search_claim_turn":20}
	hunter_search.enemies.append(peer_search)
	if not hunter_search.enemy_hunter_search_claims(hunter_actor,search_origin).has(Vector2i(5,4)) or hunter_search.enemy_search_target(hunter_actor)==Vector2i(5,4):failures.append("hunter respects local shared claim")
	checks+=1
	peer_search["sleep_turns"]=2
	if not hunter_search.enemy_hunter_search_claims(hunter_actor,search_origin).is_empty():failures.append("hunter sleeping peer ignored")
	peer_search.erase("sleep_turns")
	checks+=1
	hunter_search.turns=22
	if not hunter_search.enemy_hunter_search_claims(hunter_actor,search_origin).is_empty():failures.append("hunter expired claim ignored")
	checks+=1
	hunter_search.turns=20
	hunter_search.enemies.pop_back()
	hunter_actor.search_visited={search_origin:true,Vector2i(5,4):true,Vector2i(4,3):true,Vector2i(4,5):true,Vector2i(3,4):true}
	if hunter_search.enemy_search_target(hunter_actor)==search_origin:failures.append("hunter backtracks to unvisited branch")
	checks+=1
	hunter_search.turns=23
	if hunter_search.enemy_search_target(hunter_actor)!=search_origin or hunter_actor.has("search_claim"):failures.append("hunter search expires")
	checks+=1
	hunter_search.player=Vector2i(6,4)
	if hunter_search.enemy_pursuit_target(hunter_actor,hunter_search.player)!=hunter_search.player or hunter_actor.has("search_anchor"):failures.append("hunter direct reacquisition clears search")
	checks+=1
	print("KINDRIA_DUNGEON_HUNTERS checks=8")
	# Ranged spacing reacts to diagonal melee without spending an attack.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var rd:Vector2i=diag
		var rs8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):rs8.cells[Vector2i(xx,yy)]=true
		var rsorigin:=Vector2i(6,6)
		var rsdest:Vector2i=rsorigin+rd
		rs8.player=rsorigin-rd;rs8.stairs=Vector2i(11,11);rs8.relic=Vector2i(11,10);rs8.hp=100;rs8.max_hp=100;rs8.turns=20
		var rsactor:Dictionary={"uid":850,"pos":rsorigin,"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
		rs8.enemies.append(rsactor)
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)!=rsorigin:failures.append("octant ranged no threat "+str(rd))
		checks+=1
		rs8.player_stages["attack"]=2
		var rsrng:int=rs8.rng.state
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)!=rsdest:failures.append("octant ranged diagonal spacing "+str(rd))
		checks+=1
		if rsactor.pos!=rsorigin or rsactor.pp_primary!=12 or rs8.rng.state!=rsrng or not rs8.enemy_actions.is_empty():failures.append("octant ranged pure planning "+str(rd))
		checks+=1
		rs8.player_traps[rsdest]="snare"
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)==rsdest:failures.append("octant ranged trap rejection "+str(rd))
		rs8.player_traps.clear()
		checks+=1
		var rscorner:Vector2i=rsorigin+Vector2i(rd.x,0)
		rs8.cells.erase(rscorner)
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)==rsdest:failures.append("octant ranged corner rejection "+str(rd))
		rs8.cells[rscorner]=true
		checks+=1
		rsactor["windup"]=true
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)!=rsorigin:failures.append("octant ranged preserves announced attack "+str(rd))
		rsactor.erase("windup")
		checks+=1
		rsactor["spacing_count"]=2
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)!=rsorigin:failures.append("octant ranged spacing cap "+str(rd))
		rsactor.erase("spacing_count")
		checks+=1
		rs8.charge_phase="vanish"
		if rs8.enemy_cautious_spacing_step(rsactor,rs8.player)!=rsorigin:failures.append("octant ranged hidden target "+str(rd))
		rs8.charge_phase=""
		checks+=1
		rs8.enemy_turn_actions()
		if rsactor.pos!=rsdest or rsactor.pp_primary!=12 or int(rsactor.get("spacing_count",0))!=1 or rs8.enemy_actions.size()!=1 or str(rs8.enemy_actions[0].phase)!="move":failures.append("octant ranged real single movement "+str(rd))
		checks+=1
	print("KINDRIA_OCTANT_RANGED checks=36")
	# All four diagonal headings should be preferred when directly witnessed.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var hsdir:Vector2i=diag
		var hs8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,20):hs8.cells[Vector2i(xx,yy)]=true
		var hsanchor:=Vector2i(5,5)
		var hspost:Vector2i=hsanchor+hsdir
		hs8.player=Vector2i(19,10);hs8.stairs=Vector2i(18,10);hs8.relic=Vector2i(18,9);hs8.turns=20
		var hsactor:Dictionary={"uid":0,"pos":hsanchor,"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"search_anchor":hsanchor,"search_until":22,"search_visited":{},"search_heading":hsdir,"search_heading_turn":19,"search_heading_anchor":hsanchor,"pp_primary":12}
		hs8.enemies.append(hsactor)
		var hs_rng:int=hs8.rng.state
		if hs8.enemy_search_target(hsactor)!=hspost or hsactor.get("search_claim",Vector2i.ZERO)!=hspost:failures.append("octant hunter follows witnessed heading "+str(hsdir))
		checks+=1
		if hsactor.pos!=hsanchor or hsactor.pp_primary!=12 or hs8.rng.state!=hs_rng or not hs8.enemy_actions.is_empty():failures.append("octant hunter search no free action "+str(hsdir))
		checks+=1
		hs8.player=Vector2i(19,1)
		if hs8.enemy_search_target(hsactor)!=hspost:failures.append("octant hunter remote player independence "+str(hsdir))
		checks+=1
		var hscorner:Vector2i=hsanchor+Vector2i(hsdir.x,0)
		hs8.cells.erase(hscorner)
		var hsstep:Vector2i=hs8.enemy_search_target(hsactor)
		if hsstep==hspost or hsstep==hsanchor or not hs8.step_clear(hsanchor,hsstep-hsanchor):failures.append("octant hunter strict corner "+str(hsdir))
		hs8.cells[hscorner]=true
		checks+=1
		hs8.player_traps[hspost]="snare"
		if hs8.enemy_search_target(hsactor)==hspost:failures.append("octant hunter avoids player trap "+str(hsdir))
		hs8.player_traps.clear()
		checks+=1
		var hspeer:Dictionary={"uid":1,"pos":hsanchor-hsdir,"hp":30,"kind":0,"species":"leafwisp","ecology_search_enabled":true,"search_anchor":hsanchor,"search_until":22,"search_claim":hspost,"search_claim_turn":20}
		hs8.enemies.append(hspeer)
		if not hs8.enemy_hunter_search_claims(hsactor,hsanchor).has(hspost) or hs8.enemy_search_target(hsactor)==hspost:failures.append("octant hunter honors diagonal claim "+str(hsdir))
		checks+=1
		hspeer["sleep_turns"]=2
		if hs8.enemy_search_target(hsactor)!=hspost:failures.append("octant hunter releases sleeping claim "+str(hsdir))
		checks+=1
		hs8.enemies.pop_back()
		hsactor.personality_enabled=false
		for sd in Rules.DIR8:
			if sd!=hsdir:hs8.player_traps[hsanchor+sd]="snare"
		if hs8.enemy_search_target(hsactor)!=hspost:failures.append("octant ordinary scout legal diagonal only "+str(hsdir))
		checks+=1
		hs8.turns=23
		if hs8.enemy_search_target(hsactor)!=hsanchor or hsactor.has("search_anchor") or hsactor.has("search_claim"):failures.append("octant search budget expires "+str(hsdir))
		checks+=1
	print("KINDRIA_OCTANT_HUNTERS checks=36")

	# Firsthand contact cannot be refreshed by repetition or relayed by listeners.
	var comm_v2691=Rules.new()
	for y in range(1,9):
		for x in range(1,20):comm_v2691.cells[Vector2i(x,y)]=true
	comm_v2691.turns=40
	comm_v2691.player=Vector2i(19,8)
	var contact_tile:=Vector2i(6,4)
	var comm_witness:Dictionary={"uid":101,"pos":Vector2i(4,4),"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"contact_tile":contact_tile,"contact_turn":39}
	var comm_listener:Dictionary={"uid":102,"pos":Vector2i(5,4),"hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true}
	var comm_remote:Dictionary={"uid":103,"pos":Vector2i(5,5),"hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true}
	comm_v2691.enemies.append(comm_witness);comm_v2691.enemies.append(comm_listener)
	comm_v2691.enemy_share_remembered_contact(comm_listener)
	if comm_listener.get("alert_tile")!=contact_tile or int(comm_listener.get("alert_until",-1))!=41 or int(comm_listener.get("alert_source",-1))!=101:failures.append("communication firsthand report")
	checks+=1
	comm_v2691.turns=41
	comm_v2691.enemy_share_remembered_contact(comm_listener)
	if int(comm_listener.get("alert_turn",-1))!=39 or int(comm_listener.get("alert_until",-1))!=41:failures.append("communication cannot refresh timestamp")
	checks+=1
	comm_v2691.enemies.erase(comm_witness);comm_v2691.enemies.append(comm_remote)
	comm_v2691.enemy_share_remembered_contact(comm_remote)
	if comm_remote.has("alert_tile") or comm_listener.has("contact_tile"):failures.append("communication no secondhand relay")
	checks+=1
	comm_v2691.enemies.append(comm_witness)
	comm_v2691.turns=42
	comm_v2691.enemy_share_remembered_contact(comm_remote)
	if comm_remote.has("alert_tile"):failures.append("communication expired contact")
	checks+=1
	comm_v2691.turns=40
	comm_witness["sleep_turns"]=2
	comm_v2691.enemy_share_remembered_contact(comm_remote)
	if comm_remote.has("alert_tile"):failures.append("communication sleeping witness")
	checks+=1
	comm_witness.erase("sleep_turns")
	comm_remote["last_seen_turn"]=40
	comm_v2691.enemy_share_remembered_contact(comm_remote)
	if comm_remote.has("alert_tile"):failures.append("communication newer firsthand observation")
	checks+=1
	comm_remote.erase("last_seen_turn")
	comm_v2691.cells.erase(Vector2i(4,5))
	comm_v2691.enemy_share_remembered_contact(comm_remote)
	if comm_remote.has("alert_tile"):failures.append("communication blocked witness")
	comm_v2691.cells[Vector2i(4,5)]=true
	checks+=1
	comm_remote.pos=Vector2i(18,7)
	comm_v2691.enemy_record_witnessed_loss(comm_witness)
	if not comm_v2691.enemy_recent_squad_loss(comm_listener) or comm_v2691.enemy_recent_squad_loss(comm_remote):failures.append("communication visible loss only")
	checks+=1
	comm_v2691.turns=44
	if comm_v2691.enemy_recent_squad_loss(comm_listener):failures.append("communication loss expires")
	checks+=1
	print("KINDRIA_ENEMY_COMMUNICATION checks=9")

	# Dynamic reserve election must use actual routes and preserve immediate fire.
	var reserve_fixture=Rules.new()
	reserve_fixture.ai_legacy_cardinal_replay=true # Historical exact election paths.
	for y in range(1,10):
		for x in range(1,10):reserve_fixture.cells[Vector2i(x,y)]=true
	reserve_fixture.player=Vector2i(4,4);reserve_fixture.stairs=Vector2i(9,9);reserve_fixture.relic=Vector2i(9,8);reserve_fixture.turns=30
	var reserve_actor:Dictionary={"uid":20,"pos":Vector2i(4,6),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"squad_loss_turn":29}
	var reserve_peer:Dictionary={"uid":10,"pos":Vector2i(6,4),"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"squad_loss_turn":29}
	reserve_fixture.enemies.append(reserve_actor);reserve_fixture.enemies.append(reserve_peer)
	if not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty() or reserve_fixture.enemy_dynamic_reserve_plan(reserve_peer,reserve_fixture.player).get("step")!=Vector2i(5,4):failures.append("reserve deterministic election")
	checks+=1
	# Compare the lower-bound election with the unpruned reference across
	# shorter, equal and longer optimistic costs, plus blocked direct routes.
	for reserve_pos in [Vector2i(6,4),Vector2i(7,4),Vector2i(5,5),Vector2i(5,6)]:
		reserve_peer.pos=reserve_pos
		for reserve_uid in [10,30]:
			reserve_peer.uid=reserve_uid
			for reserve_trap in [Vector2i.ZERO,Vector2i(4,5),Vector2i(5,4)]:
				if reserve_trap!=Vector2i.ZERO:reserve_fixture.traps[reserve_trap]="snare"
				for reserve_subject in [reserve_actor,reserve_peer]:
					if reserve_fixture.enemy_dynamic_reserve_plan(reserve_subject,reserve_fixture.player)!=reserve_fixture.enemy_dynamic_reserve_plan(reserve_subject,reserve_fixture.player,false):failures.append("reserve lower bound election parity")
					checks+=1
				reserve_fixture.traps.erase(reserve_trap)
	# Dense reserve elections must reject mathematically noncompetitive
	# rivals without evaluating their attack coverage or perception.
	var rv51_fast:Dictionary={"partner_checks":0,"candidate_checks":0,"bound_skips":0}
	var rv51_ref:Dictionary={"partner_checks":0,"candidate_checks":0,"bound_skips":0}
	var rv51_extra:Array[Dictionary]=[]
	for rv51_i in range(10):
		var rv51_tile:=Vector2i(1+rv51_i%8,8+int(rv51_i/8.0))
		var rv51_rival:Dictionary={"uid":100+rv51_i,"pos":rv51_tile,"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"squad_loss_turn":29}
		rv51_extra.append(rv51_rival);reserve_fixture.enemies.append(rv51_rival)
	var rv51_rng:int=reserve_fixture.rng.state
	var rv51_cases:int=0
	var rv51_winners:int=0
	for rv51_mode in [true,false]:
		reserve_fixture.ai_legacy_cardinal_replay=rv51_mode
		for rv51_pos in [Vector2i(6,4),Vector2i(7,4),Vector2i(5,6)]:
			reserve_peer.pos=rv51_pos
			for rv51_uid in [10,30]:
				reserve_peer.uid=rv51_uid
				for rv51_state in range(3):
					reserve_peer["sleep_turns"]=2 if rv51_state==1 else 0
					if rv51_state==2:reserve_fixture.traps[Vector2i(4,5)]="snare"
					var rv51_actual:Dictionary=reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player,true,rv51_fast)
					var rv51_expected:Dictionary=reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player,false,rv51_ref)
					if rv51_actual!=rv51_expected:failures.append("reserve early bound exact election parity")
					if not rv51_actual.is_empty():rv51_winners+=1
					reserve_fixture.traps.erase(Vector2i(4,5))
					rv51_cases+=1;checks+=1
	if int(rv51_fast.partner_checks)>=int(rv51_ref.partner_checks) or int(rv51_fast.candidate_checks)>int(rv51_ref.candidate_checks) or int(rv51_fast.bound_skips)<=0 or rv51_winners<=0:failures.append("reserve early bound work coverage")
	checks+=1
	if reserve_fixture.rng.state!=rv51_rng or reserve_actor.pos!=Vector2i(4,6) or reserve_actor.pp_primary!=0 or not reserve_fixture.enemy_actions.is_empty():failures.append("reserve early bound purity")
	checks+=1
	for rv51_rival in rv51_extra:reserve_fixture.enemies.erase(rv51_rival)
	reserve_fixture.ai_legacy_cardinal_replay=true;reserve_peer.erase("sleep_turns")
	print("KINDRIA_RESERVE_EARLY_BOUND cases=%d winners=%d partner_fast=%d partner_ref=%d candidate_fast=%d candidate_ref=%d skips=%d"%[rv51_cases,rv51_winners,int(rv51_fast.partner_checks),int(rv51_ref.partner_checks),int(rv51_fast.candidate_checks),int(rv51_ref.candidate_checks),int(rv51_fast.bound_skips)])
	reserve_peer.pos=Vector2i(6,4);reserve_peer.uid=10
	# A bounded route must return the same shortest path if it fits,
	# and no path when the winner's cost cannot be matched.
	var reserve_reference_work:Dictionary={"tile_checks":0}
	var reserve_optimized_work:Dictionary={"tile_checks":0}
	for reserve_budget_pos in [Vector2i(4,6),Vector2i(5,6),Vector2i(6,6)]:
		reserve_actor.pos=reserve_budget_pos
		for reserve_budget_trap in [Vector2i.ZERO,Vector2i(4,5),Vector2i(5,5)]:
			if reserve_budget_trap!=Vector2i.ZERO:reserve_fixture.traps[reserve_budget_trap]="snare"
			var reserve_full_route:Dictionary=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,false,3,reserve_reference_work)
			if reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,true,3,reserve_optimized_work)!=reserve_full_route:failures.append("reserve independent full search parity")
			checks+=1
			for reserve_budget in range(4):
				var reserve_limited:Dictionary=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,true,reserve_budget)
				var reserve_expected:Dictionary=reserve_full_route if not reserve_full_route.is_empty() and int(reserve_full_route.cost)<=reserve_budget else {}
				if reserve_limited!=reserve_expected:failures.append("reserve winning budget route parity")
				checks+=1
			reserve_fixture.traps.erase(reserve_budget_trap)
	if int(reserve_optimized_work.tile_checks)>=int(reserve_reference_work.tile_checks):failures.append("reserve optimized search reduces tile checks")
	checks+=1
	print("KINDRIA_RESERVE_SEARCH_WORK optimized=%d reference=%d"%[int(reserve_optimized_work.tile_checks),int(reserve_reference_work.tile_checks)])
	var occ_rr_fast:Dictionary={"occupancy_reads":0,"occupancy_scans":0,"snapshot_builds":0}
	var occ_rr_ref:Dictionary={"occupancy_reads":0,"occupancy_scans":0}
	for occ_rr_pos in [Vector2i(4,6),Vector2i(5,6),Vector2i(6,6)]:
		reserve_actor.pos=occ_rr_pos
		for occ_rr_trap in [Vector2i.ZERO,Vector2i(4,5),Vector2i(5,5)]:
			if occ_rr_trap!=Vector2i.ZERO:reserve_fixture.traps[occ_rr_trap]="snare"
			if reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,true,3,occ_rr_fast,true)!=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,true,3,occ_rr_ref,false):failures.append("reserve fresh occupancy exact route parity")
			checks+=1
			reserve_fixture.traps.erase(occ_rr_trap)
	if int(occ_rr_fast.occupancy_scans)!=0 or int(occ_rr_fast.occupancy_reads)!=int(occ_rr_ref.occupancy_scans) or int(occ_rr_ref.occupancy_scans)<=0:failures.append("reserve occupancy work coverage")
	checks+=1
	print("KINDRIA_RESERVE_OCCUPANCY scans_reference=%d scans_optimized=%d reads=%d builds=%d"%[int(occ_rr_ref.occupancy_scans),int(occ_rr_fast.occupancy_scans),int(occ_rr_fast.occupancy_reads),int(occ_rr_fast.snapshot_builds)])
	reserve_actor.pos=Vector2i(4,6)
	# An already processed peer cannot win a new frontline election.
	reserve_fixture.enemy_phase_spent[10]=true
	if reserve_fixture.enemy_reserve_candidate(reserve_peer,reserve_fixture.player) or reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).get("step")!=Vector2i(4,5):failures.append("reserve spent peer cannot veto available reinforcement")
	checks+=1
	reserve_fixture.enemy_phase_spent.clear()
	reserve_peer["slow_turns"]=2
	if reserve_fixture.enemy_reserve_candidate(reserve_peer,reserve_fixture.player) or reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).get("step")!=Vector2i(4,5):failures.append("reserve skipped slow peer cannot veto")
	checks+=1
	reserve_peer["slow_turns"]=3
	if not reserve_fixture.enemy_reserve_candidate(reserve_peer,reserve_fixture.player) or not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve executable slow peer retains election")
	checks+=1
	reserve_peer.erase("slow_turns")
	for q in [Vector2i(5,4),Vector2i(6,3),Vector2i(6,5),Vector2i(7,4)]:reserve_fixture.traps[q]="snare"
	var reserve_plan:Dictionary=reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player)
	if reserve_plan.get("step")!=Vector2i(4,5) or reserve_plan.get("post")!=Vector2i(4,5):failures.append("reserve blocked peer cannot veto")
	checks+=1
	if reserve_actor.pos!=Vector2i(4,6) or reserve_actor.pp_primary!=0 or not reserve_fixture.enemy_actions.is_empty():failures.append("reserve plan purity")
	checks+=1
	reserve_fixture.traps[Vector2i(4,5)]="snare"
	if reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player)!=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,false):failures.append("reserve rejected tile memo parity with trap")
	checks+=1
	var reserve_detour:Dictionary=reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player)
	if not reserve_detour.is_empty() and (reserve_detour.get("step")==Vector2i(4,5) or int(reserve_detour.cost)>3):failures.append("reserve bounded safe detour")
	checks+=1
	reserve_fixture.traps.clear()
	reserve_fixture.enemies.erase(reserve_peer)
	# An occluded telegraph is a movement constraint, not evidence of backup.
	var reserve_shooter:Dictionary={"uid":31,"pos":Vector2i(3,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"windup":true,"aim":Vector2i.RIGHT}
	reserve_fixture.enemies.append(reserve_shooter);reserve_fixture.cells.erase(Vector2i(3,4))
	var reserve_occluded:Dictionary=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player)
	if reserve_occluded!=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,false):failures.append("reserve local lane memo parity")
	checks+=1
	if reserve_fixture.enemy_line_of_sight(reserve_shooter.pos,reserve_fixture.player) or not reserve_fixture.enemy_relief_blocks_lane(reserve_shooter,Vector2i(4,5),reserve_fixture.player) or reserve_occluded.get("step")==Vector2i(4,5) or reserve_occluded.get("post")==Vector2i(4,5):failures.append("reserve avoids occluded committed ray")
	checks+=1
	reserve_actor.erase("squad_loss_turn")
	if not reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve occluded ray does not invent backup")
	checks+=1
	reserve_actor["squad_loss_turn"]=29;reserve_shooter.erase("windup");reserve_shooter.erase("aim")
	if reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player).get("step")!=Vector2i(4,5):failures.append("reserve cancelled ray releases route")
	checks+=1
	if reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player)!=reserve_fixture.enemy_reserve_route(reserve_actor,reserve_fixture.player,false):failures.append("reserve cancelled lane memo refresh")
	checks+=1
	reserve_fixture.enemies.erase(reserve_shooter);reserve_fixture.cells[Vector2i(3,4)]=true
	var reserve_front:Dictionary={"uid":30,"pos":Vector2i(3,4),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true}
	reserve_fixture.enemies.append(reserve_front)
	if not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve healthy front line retained")
	checks+=1
	reserve_fixture.enemies.erase(reserve_front)
	reserve_actor["sleep_turns"]=2
	if not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve incapacitated actor")
	reserve_actor.erase("sleep_turns")
	checks+=1
	reserve_fixture.turns=34
	if not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve expired loss without backup")
	checks+=1
	reserve_fixture.turns=30
	reserve_fixture.cells.erase(Vector2i(4,5))
	if not reserve_fixture.enemy_dynamic_reserve_plan(reserve_actor,reserve_fixture.player).is_empty():failures.append("reserve no target sight through wall")
	checks+=1
	print("KINDRIA_DYNAMIC_SQUAD_ROLES checks=111")
	# A diagonal reserve must be judged by movement turns, not Manhattan
	# distance. Compare bounded and unbounded search with varied obstacles.
	var reserve8=Rules.new()
	for r8y in range(1,10):
		for r8x in range(1,10):reserve8.cells[Vector2i(r8x,r8y)]=true
	reserve8.player=Vector2i(4,4);reserve8.hp=100;reserve8.max_hp=100;reserve8.turns=30
	reserve8.stairs=Vector2i(9,9);reserve8.relic=Vector2i(9,8)
	var r8actor:Dictionary={"uid":20,"pos":Vector2i(6,6),"hp":30,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"squad_loss_turn":29}
	var r8peer:Dictionary={"uid":10,"pos":Vector2i(4,7),"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"squad_loss_turn":29}
	reserve8.enemies.append(r8actor);reserve8.enemies.append(r8peer)
	var r8winner:Dictionary=reserve8.enemy_dynamic_reserve_plan(r8actor,reserve8.player)
	if r8winner.get("step")!=Vector2i(5,5) or int(r8winner.get("cost",0))!=1 or not reserve8.enemy_dynamic_reserve_plan(r8peer,reserve8.player).is_empty():failures.append("reserve octant shortest election")
	checks+=1
	var r8cases:int=0
	var r8rng:int=reserve8.rng.state
	for r8pos in [Vector2i(6,6),Vector2i(2,2),Vector2i(2,6),Vector2i(6,2),Vector2i(4,6),Vector2i(7,7)]:
		r8actor.pos=r8pos
		for r8trap in [Vector2i.ZERO,Vector2i(5,5),Vector2i(3,3),Vector2i(4,5)]:
			if r8trap!=Vector2i.ZERO:reserve8.traps[r8trap]="snare"
			for r8subject in [r8actor,r8peer]:
				var r8ref:Dictionary=reserve8.enemy_reserve_route(r8subject,reserve8.player,false,3)
				for r8budget in range(4):
					var r8expected:Dictionary=r8ref if not r8ref.is_empty() and int(r8ref.cost)<=r8budget else {}
					var r8actual:Dictionary=reserve8.enemy_reserve_route(r8subject,reserve8.player,true,r8budget)
					if r8actual!=r8expected:failures.append("reserve octant bounded route parity")
					if not r8actual.is_empty() and not reserve8.step_clear(r8subject.pos,r8actual.step-r8subject.pos):failures.append("reserve octant legal first edge")
					checks+=1;r8cases+=1
				if reserve8.enemy_dynamic_reserve_plan(r8subject,reserve8.player)!=reserve8.enemy_dynamic_reserve_plan(r8subject,reserve8.player,false):failures.append("reserve octant election parity")
				checks+=1;r8cases+=1
			reserve8.traps.erase(r8trap)
	# Compare edge-first and tile-first pruning with identical route budgets
	# and local occupancy. Reordering must preserve FIFO ties and corner legality.
	var ce69_fast:Dictionary={"reserve_edge_checks":0}
	var ce69_ref:Dictionary={"reserve_edge_checks":0}
	var ce69_cases:int=0
	for ce69_legacy in [false,true]:
		reserve8.ai_legacy_cardinal_replay=ce69_legacy
		for ce69_dir in Rules.DIR8:
			r8actor.pos=reserve8.player+ce69_dir*2
			for ce69_mask in range(8):
				if (ce69_mask & 1)!=0:reserve8.cells.erase(Vector2i(5,4))
				if (ce69_mask & 2)!=0:reserve8.cells.erase(Vector2i(4,5))
				if (ce69_mask & 4)!=0:reserve8.traps[Vector2i(5,5)]="snare"
				for ce69_budget in range(1,4):
					var ce69_actual:Dictionary=reserve8.enemy_reserve_route(r8actor,reserve8.player,true,ce69_budget,ce69_fast,true,true)
					var ce69_expected:Dictionary=reserve8.enemy_reserve_route(r8actor,reserve8.player,true,ce69_budget,ce69_ref,true,false)
					if ce69_actual!=ce69_expected:failures.append("reserve edge ordering exact route parity")
					if not ce69_actual.is_empty() and not reserve8.step_clear(r8actor.pos,ce69_actual.step-r8actor.pos):failures.append("reserve edge ordering legal first move")
					ce69_cases+=1;checks+=1
				reserve8.cells[Vector2i(5,4)]=true
				reserve8.cells[Vector2i(4,5)]=true
				reserve8.traps.erase(Vector2i(5,5))
	reserve8.ai_legacy_cardinal_replay=false
	if int(ce69_fast.reserve_edge_checks)<=0 or int(ce69_fast.reserve_edge_checks)>=int(ce69_ref.reserve_edge_checks):failures.append("reserve early edge check reduction")
	checks+=1
	if reserve8.rng.state!=r8rng or not reserve8.enemy_actions.is_empty() or r8actor.pp_primary!=0:failures.append("reserve early edge purity")
	checks+=1
	print("KINDRIA_RESERVE_EDGE_PRUNING cases=%d edges=%d/%d"%[ce69_cases,int(ce69_fast.reserve_edge_checks),int(ce69_ref.reserve_edge_checks)])
	r8actor.pos=Vector2i(6,6);reserve8.cells.erase(Vector2i(5,6))
	var r8blocked:Dictionary=reserve8.enemy_reserve_route(r8actor,reserve8.player)
	if r8blocked.get("step")==Vector2i(5,5) or r8blocked!=reserve8.enemy_reserve_route(r8actor,reserve8.player,false):failures.append("reserve octant corner constraint")
	checks+=1
	reserve8.cells[Vector2i(5,6)]=true
	r8peer["pack_post"]=Vector2i(5,5);r8peer["pack_target"]=reserve8.player;r8peer["pack_turn"]=30
	if not reserve8.enemy_pack_reserved_posts(r8actor,reserve8.player).has(Vector2i(5,5)):failures.append("reserve diagonal claim recognized")
	checks+=1
	if reserve8.rng.state!=r8rng or not reserve8.enemy_actions.is_empty() or r8actor.pp_primary!=0:failures.append("reserve octant planning purity")
	checks+=1
	print("KINDRIA_OCTANT_RESERVE checks=",r8cases+4)
	# The only safe approach is diagonal; a committed friendly ray must
	# prevent using it, even when that ray is not aimed at the current player.
	var flank8=Rules.new()
	for fy in range(1,9):
		for fx in range(1,9):flank8.cells[Vector2i(fx,fy)]=true
	flank8.player=Vector2i(4,4);flank8.hp=100;flank8.max_hp=100;flank8.turns=30
	flank8.stairs=Vector2i(8,8);flank8.relic=Vector2i(8,7)
	var f8actor:Dictionary={"uid":100,"pos":Vector2i(2,2),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	var f8peer:Dictionary={"uid":101,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"bramble_pup","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	flank8.enemies.append(f8actor);flank8.enemies.append(f8peer)
	var f8rng:int=flank8.rng.state
	for fd in Rules.DIR8:
		if fd!=Vector2i(1,1):flank8.traps[f8actor.pos+fd]="snare"
	for fd in Rules.DIR8:
		var f8post:Vector2i=flank8.player+fd
		if f8post!=Vector2i(3,3) and f8post!=f8peer.pos:flank8.traps[f8post]="snare"
	var f8plan:Dictionary=flank8.enemy_pack_intercept_plan(f8actor,flank8.player)
	if f8plan.get("step")!=Vector2i(3,3) or f8plan.get("post")!=Vector2i(3,3):failures.append("pack diagonal only safe flank")
	checks+=1
	if flank8.enemy_cooperative_step(f8actor,flank8.player,"front",1)!=Vector2i(3,3):failures.append("cooperative diagonal only safe flank")
	checks+=1
	var f8shooter:Dictionary={"uid":102,"pos":Vector2i(2,3),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"windup":true,"aim":Vector2i.RIGHT}
	flank8.enemies.append(f8shooter)
	if not flank8.enemy_relief_blocks_lane(f8shooter,Vector2i(3,3),flank8.player):failures.append("pack diagonal post intersects committed ray")
	checks+=1
	if not flank8.enemy_pack_intercept_plan(f8actor,flank8.player).is_empty() or flank8.enemy_cooperative_step(f8actor,flank8.player,"front",1)!=f8actor.pos:failures.append("pack respects committed ray on diagonal")
	checks+=1
	f8shooter.erase("windup");f8shooter.erase("aim")
	if flank8.enemy_pack_intercept_plan(f8actor,flank8.player).get("step")!=Vector2i(3,3):failures.append("pack reuses cancelled diagonal post")
	checks+=1
	flank8.cells.erase(Vector2i(3,2))
	if not flank8.enemy_pack_intercept_plan(f8actor,flank8.player).is_empty() or flank8.enemy_cooperative_step(f8actor,flank8.player,"front",1)!=f8actor.pos:failures.append("pack rejects diagonal closed corner")
	checks+=1
	flank8.cells[Vector2i(3,2)]=true
	flank8.charge_phase="vanish"
	if not flank8.enemy_pack_intercept_plan(f8actor,flank8.player).is_empty() or flank8.enemy_cooperative_step(f8actor,flank8.player,"front",1)!=f8actor.pos:failures.append("pack diagonal hidden target gate")
	checks+=1
	if f8actor.pos!=Vector2i(2,2) or f8actor.pp_primary!=0 or flank8.rng.state!=f8rng or not flank8.enemy_actions.is_empty():failures.append("pack diagonal planning purity")
	checks+=1
	print("KINDRIA_OCTANT_FLANK checks=8")
	# Formation context must not change exact post selection or persist after
	# a shooter cancels a telegraph, allies move, or the board changes.
	var fc_fast:Dictionary={"peer_checks":0,"support_checks":0}
	var fc_ref:Dictionary={"peer_checks":0,"support_checks":0}
	flank8.charge_phase="";flank8.traps.clear()
	var fc_ally:Dictionary={"uid":1102,"pos":Vector2i(5,5),"hp":20}
	flank8.allies.append(fc_ally)
	var fc_cases:int=0
	var fc_winners:int=0
	for fc_mode in [false,true]:
		flank8.ai_legacy_cardinal_replay=fc_mode
		for fc_pos in [Vector2i(2,2),Vector2i(2,4),Vector2i(3,5)]:
			f8actor.pos=fc_pos
			for fc_state in range(4):
				f8shooter["windup"]=fc_state==0
				f8shooter["aim"]=Vector2i.RIGHT
				f8shooter["sleep_turns"]=2 if fc_state==1 else 0
				fc_ally.hp=0 if fc_state>=2 else 20
				for fc_trap in [Vector2i.ZERO,Vector2i(3,3),Vector2i(3,4)]:
					if fc_trap!=Vector2i.ZERO:flank8.traps[fc_trap]="snare"
					var fc_actual:Dictionary=flank8.enemy_pack_intercept_plan(f8actor,flank8.player,true,fc_fast)
					var fc_expected:Dictionary=flank8.enemy_pack_intercept_plan(f8actor,flank8.player,false,fc_ref)
					if fc_actual!=fc_expected:failures.append("formation context exact plan parity")
					if not fc_actual.is_empty():fc_winners+=1
					flank8.traps.erase(fc_trap)
					fc_cases+=1;checks+=1
	if int(fc_fast.peer_checks)>=int(fc_ref.peer_checks) or int(fc_fast.support_checks)>int(fc_ref.support_checks) or fc_winners<=0:failures.append("formation context work coverage")
	checks+=1
	if flank8.rng.state!=f8rng or f8actor.pp_primary!=0 or not flank8.enemy_actions.is_empty():failures.append("formation context purity")
	checks+=1
	print("KINDRIA_FORMATION_CONTEXT cases=%d winners=%d peer_fast=%d peer_ref=%d support_fast=%d support_ref=%d"%[fc_cases,fc_winners,int(fc_fast.peer_checks),int(fc_ref.peer_checks),int(fc_fast.support_checks),int(fc_ref.support_checks)])
	# Forecast only witnessed retreats, and commit only a safe ordinary step.
	var forecast=Rules.new()
	for y in range(1,9):
		for x in range(1,9):forecast.cells[Vector2i(x,y)]=true
	forecast.player=Vector2i(3,4);forecast.stairs=Vector2i(8,8);forecast.relic=Vector2i(8,7)
	forecast.cells.erase(Vector2i(5,3));forecast.cells.erase(Vector2i(5,5))
	var forecaster:Dictionary={"uid":0,"pos":Vector2i(7,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"adaptive_seen":Vector2i(3,4),"adaptive_seen_turn":30,"adaptive_heading":Vector2i.RIGHT,"adaptive_streak":2,"pp_primary":0,"pp_secondary":0}
	forecast.enemies.append(forecaster);forecast.turns=30
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=Vector2i(6,4):failures.append("forecast two-step corridor intercept")
	checks+=1
	if forecaster.pos!=Vector2i(7,4) or forecaster.has("prediction_turn") or not forecast.enemy_actions.is_empty():failures.append("forecast evaluation purity")
	checks+=1
	forecast.cells[Vector2i(5,3)]=true
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=forecaster.pos:failures.append("forecast no open room detour")
	forecast.cells.erase(Vector2i(5,3))
	checks+=1
	forecast.traps[Vector2i(5,4)]="snare"
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=forecaster.pos:failures.append("forecast hazardous post")
	forecast.traps.clear()
	checks+=1
	forecast.player_traps[Vector2i(6,4)]="snare"
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=forecaster.pos:failures.append("forecast hazardous first step")
	forecast.player_traps.clear()
	checks+=1
	forecaster["windup"]=true
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=forecaster.pos:failures.append("forecast preserves windup")
	forecaster.erase("windup")
	checks+=1
	forecast.charge_phase="airborne"
	if forecast.enemy_predictive_cutoff_step(forecaster,forecast.player)!=forecaster.pos:failures.append("forecast hidden player")
	forecast.charge_phase=""
	checks+=1
	forecast.enemy_record_prediction(forecaster,forecast.player)
	forecast.cells[Vector2i(5,3)]=true
	forecast.turns=31;forecast.player=Vector2i(3,3);forecast.adaptive_walk_from=Vector2i(3,4);forecast.adaptive_walk_to=forecast.player;forecast.adaptive_walk_turn=30
	forecast.enemy_review_prediction(forecaster,forecast.player)
	if int(forecaster.get("prediction_retry",0))!=33 or forecaster.has("prediction_turn"):failures.append("forecast witnessed deviation recovery")
	checks+=1
	forecaster["adaptive_seen"]=forecast.player;forecaster["adaptive_seen_turn"]=31;forecaster["adaptive_heading"]=Vector2i.UP;forecaster["adaptive_streak"]=2
	if forecast.enemy_retreat_prediction(forecaster,forecast.player)!=forecast.player:failures.append("forecast retry gate")
	checks+=1
	forecaster.erase("prediction_retry")
	forecast.enemy_record_prediction(forecaster,forecast.player)
	forecast.turns=32;forecast.player=Vector2i(3,2);forecast.adaptive_walk_turn=29
	forecast.enemy_review_prediction(forecaster,forecast.player)
	if forecaster.has("prediction_retry") or forecaster.has("prediction_turn"):failures.append("forecast forced displacement is not failed prediction")
	checks+=1
	forecast.cells.erase(Vector2i(5,3))
	forecast.player=Vector2i(3,4);forecast.turns=40
	# Seed a current witnessed forecast to exercise the actual movement dispatcher.
	forecaster.pos=Vector2i(7,4);forecaster["adaptive_seen"]=forecast.player;forecaster["adaptive_seen_turn"]=41;forecaster["adaptive_heading"]=Vector2i.RIGHT;forecaster["adaptive_streak"]=2
	forecast.enemy_turn_actions()
	var forecast_moves:int=0
	for action in forecast.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":forecast_moves+=1
	if forecast_moves!=1 or forecaster.pos!=Vector2i(6,4) or int(forecaster.get("prediction_turn",-1))!=41:failures.append("forecast actual single movement")
	checks+=1
	print("KINDRIA_PREDICTIVE_COMBAT checks=11")
	# A real doorway leading into a corridor can be intercepted by a legal
	# diagonal first step. Keep the old strict corridor replay unchanged.
	var ce78_cases:int=0
	for ce78_axis in Rules.DIR:
		var ce78=Rules.new()
		var ce78_side:=Vector2i(-ce78_axis.y,ce78_axis.x)
		var ce78_gate:=Vector2i(7,7)
		var ce78_min:=Vector2i(99,99)
		var ce78_max:=Vector2i(-99,-99)
		for ce78_x in range(-3,1):
			for ce78_y in range(-3,4):
				var ce78_tile:Vector2i=ce78_gate+ce78_axis*ce78_x+ce78_side*ce78_y
				ce78.cells[ce78_tile]=true
				ce78_min=Vector2i(mini(ce78_min.x,ce78_tile.x),mini(ce78_min.y,ce78_tile.y))
				ce78_max=Vector2i(maxi(ce78_max.x,ce78_tile.x),maxi(ce78_max.y,ce78_tile.y))
		ce78.rooms.append(Rect2i(ce78_min,ce78_max-ce78_min+Vector2i.ONE))
		ce78.cells[ce78_gate+ce78_axis]=true;ce78.cells[ce78_gate+ce78_axis*2]=true
		var ce78_origin:Vector2i=ce78_gate-ce78_axis+ce78_side*2
		var ce78_first:Vector2i=ce78_gate+ce78_side
		ce78.player=ce78_gate-ce78_axis*2;ce78.stairs=Vector2i(13,13);ce78.relic=Vector2i(13,12);ce78.turns=30;ce78.hp=100;ce78.max_hp=100
		var ce78_actor:Dictionary={"uid":781,"pos":ce78_origin,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"adaptive_seen":ce78.player,"adaptive_seen_turn":30,"adaptive_heading":ce78_axis,"adaptive_streak":2,"pp_primary":0,"pp_secondary":0}
		ce78.enemies.append(ce78_actor)
		var ce78_corner:Vector2i=ce78_gate-ce78_axis+ce78_side
		ce78.traps[ce78_corner]="snare"
		var ce78_rng:int=ce78.rng.state
		if ce78.enemy_terrain_kind(ce78_gate)!="doorway" or ce78.enemy_retreat_prediction(ce78_actor,ce78.player)!=ce78_gate-ce78_axis or ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_first:failures.append("predictive diagonal doorway first step")
		checks+=1
		ce78.ai_legacy_cardinal_replay=true
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_origin:failures.append("predictive doorway legacy replay")
		checks+=1
		ce78.ai_legacy_cardinal_replay=false
		ce78.cells.erase(ce78_corner)
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_origin:failures.append("predictive doorway closed corner")
		checks+=1
		ce78.cells[ce78_corner]=true
		ce78.player_traps[ce78_first]="snare"
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_origin:failures.append("predictive doorway trapped first step")
		checks+=1
		ce78.player_traps.clear()
		ce78.cells[ce78_gate+ce78_axis+ce78_side]=true
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_origin:failures.append("predictive doorway open continuation rejected")
		checks+=1
		ce78.cells.erase(ce78_gate+ce78_axis+ce78_side)
		ce78_actor["adaptive_seen_turn"]=29
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_origin:failures.append("predictive doorway stale observation rejected")
		checks+=1
		ce78_actor["adaptive_seen_turn"]=30
		if ce78.enemy_predictive_cutoff_step(ce78_actor,ce78.player)!=ce78_first or ce78_actor.pos!=ce78_origin or ce78_actor.pp_primary!=0 or ce78.rng.state!=ce78_rng or not ce78.enemy_actions.is_empty():failures.append("predictive doorway fresh path and purity")
		checks+=1
		ce78_cases+=7
	print("KINDRIA_DIAGONAL_CUTOFF checks=%d"%ce78_cases)
	# Every diagonal must be learned from a witnessed legal voluntary step.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var d8:Vector2i=diag
		var oct_forecast=Rules.new()
		for yy in range(1,10):
			for xx in range(1,10):oct_forecast.cells[Vector2i(xx,yy)]=true
		var center8:=Vector2i(5,5)
		var before8:Vector2i=center8-d8
		var ahead8:Vector2i=center8+d8
		oct_forecast.player=center8;oct_forecast.stairs=Vector2i(9,9);oct_forecast.relic=Vector2i(9,8)
		oct_forecast.turns=20
		var watcher8:Dictionary={"uid":0,"pos":before8-d8,"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"adaptive_seen":before8,"adaptive_seen_turn":19,"adaptive_heading":d8,"adaptive_streak":1,"pp_primary":0,"pp_secondary":0}
		oct_forecast.enemies.append(watcher8)
		oct_forecast.adaptive_walk_from=before8;oct_forecast.adaptive_walk_to=center8;oct_forecast.adaptive_walk_turn=19
		oct_forecast.enemy_observe_movement(watcher8,center8)
		if watcher8.get("adaptive_streak",0)!=2 or watcher8.get("search_heading",Vector2i.ZERO)!=d8:failures.append("octant forecast witnessed retreat "+str(d8))
		checks+=1
		watcher8.pos=ahead8+d8
		if oct_forecast.enemy_retreat_prediction(watcher8,center8)!=ahead8:failures.append("octant forecast projected tile "+str(d8))
		checks+=1
		var saved8:Dictionary=watcher8.duplicate(true)
		var rng8:int=oct_forecast.rng.state
		if oct_forecast.enemy_adaptive_intercept_step(watcher8,center8)!=ahead8:failures.append("octant forecast diagonal intercept "+str(d8))
		checks+=1
		if watcher8!=saved8 or oct_forecast.rng.state!=rng8 or not oct_forecast.enemy_actions.is_empty():failures.append("octant forecast pure planning "+str(d8))
		checks+=1
		var corner8:Vector2i=watcher8.pos-Vector2i(d8.x,0)
		oct_forecast.cells.erase(corner8)
		if oct_forecast.enemy_adaptive_intercept_step(watcher8,center8)!=watcher8.pos:failures.append("octant forecast strict corner "+str(d8))
		oct_forecast.cells[corner8]=true
		checks+=1
		oct_forecast.player_traps[ahead8]="snare"
		if oct_forecast.enemy_adaptive_intercept_step(watcher8,center8)!=watcher8.pos:failures.append("octant forecast trap avoidance "+str(d8))
		oct_forecast.player_traps.clear()
		checks+=1
		oct_forecast.charge_phase="vanish"
		if oct_forecast.enemy_retreat_prediction(watcher8,center8)!=center8:failures.append("octant forecast hidden player "+str(d8))
		oct_forecast.charge_phase=""
		checks+=1
		oct_forecast.ai_legacy_cardinal_replay=true
		if oct_forecast.enemy_retreat_prediction(watcher8,center8)!=center8:failures.append("octant forecast historical replay "+str(d8))
		oct_forecast.ai_legacy_cardinal_replay=false
		checks+=1
		watcher8.pos=before8-d8;watcher8["adaptive_seen"]=before8;watcher8["adaptive_seen_turn"]=19;watcher8["adaptive_heading"]=d8;watcher8["adaptive_streak"]=1
		oct_forecast.adaptive_walk_turn=18
		oct_forecast.enemy_observe_movement(watcher8,center8)
		if watcher8.has("adaptive_streak") or watcher8.has("adaptive_heading"):failures.append("octant forecast forced movement "+str(d8))
		checks+=1
	print("KINDRIA_OCTANT_PREDICTION checks=36")
	# Manipulation rewards improved real attack coverage, not arbitrary distance.
	var battlefield=Rules.new()
	for y in range(1,7):
		for x in range(1,8):battlefield.cells[Vector2i(x,y)]=true
	battlefield.cells.erase(Vector2i(6,3))
	battlefield.player=Vector2i(3,3);battlefield.stairs=Vector2i(7,6);battlefield.relic=Vector2i(7,5)
	var manipulator:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":1,"species":"sylphowl","ecology_role":"scout","ecology_search_enabled":true,"control_move":"eos_268","pp_control":5,"pp_primary":0,"pp_secondary":0,"stages":{"accuracy":10}}
	var followup:Dictionary={"uid":1,"pos":Vector2i(5,4),"hp":30,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0,"stages":{"accuracy":10}}
	battlefield.enemies.append(manipulator);battlefield.enemies.append(followup)
	var landing:Dictionary=battlefield.enemy_push_plan(manipulator,battlefield.player)
	if landing.destination!=Vector2i(5,3) or int(landing.position_bonus)!=4 or int(landing.score)<5:failures.append("battlefield opens learned firing lane")
	checks+=1
	if manipulator.pp_control!=5 or followup.pp_primary!=12 or battlefield.player!=Vector2i(3,3) or not battlefield.enemy_actions.is_empty():failures.append("battlefield evaluation purity")
	checks+=1
	followup.pp_primary=0
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=1:failures.append("battlefield exhausted learned move only basic coverage")
	checks+=1
	followup.pp_primary=12;followup["sleep_turns"]=2
	if int(battlefield.enemy_push_plan(manipulator,battlefield.player).score)>=5:failures.append("battlefield sleeping followup excluded")
	checks+=1
	followup.sleep_turns=0
	battlefield.enemies.reverse()
	if int(battlefield.enemy_push_plan(manipulator,battlefield.player).position_bonus)!=0:failures.append("battlefield already acted partner excluded")
	battlefield.enemies.reverse()
	checks+=1
	followup.pos=Vector2i(5,3)
	if int(battlefield.enemy_push_plan(manipulator,battlefield.player).score)>=5:failures.append("battlefield avoids friendly impact")
	checks+=1
	followup.pos=Vector2i(5,4)
	battlefield.stairs=Vector2i(5,3)
	if int(battlefield.enemy_push_plan(manipulator,battlefield.player).score)>=5:failures.append("battlefield avoids granting exit")
	battlefield.stairs=Vector2i(7,6)
	checks+=1
	battlefield.allies.append({"pos":Vector2i(2,4),"hp":20})
	if battlefield.enemy_push_position_bonus(manipulator,battlefield.player,Vector2i(5,3))!=6:failures.append("battlefield visible party separation")
	battlefield.allies.clear()
	checks+=1
	followup.sleep_turns=2; battlefield.traps[Vector2i(5,3)]="snare"
	battlefield.shield_kind="safeguard";battlefield.shield_turns=2
	if int(battlefield.enemy_push_plan(manipulator,battlefield.player).score)>=5:failures.append("battlefield protected trap discounted")
	battlefield.shield_kind="";battlefield.shield_turns=0;battlefield.traps.clear()
	checks+=1
	followup.sleep_turns=0
	# A projected landing must reward only an actor with a real remaining turn.
	followup["slow_turns"]=2
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=0 or int(battlefield.enemy_push_plan(manipulator,battlefield.player).position_bonus)!=0:failures.append("battlefield skipped slow phase")
	checks+=1
	followup.slow_turns=3
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=2 or int(battlefield.enemy_push_plan(manipulator,battlefield.player).position_bonus)!=4:failures.append("battlefield active slow phase")
	checks+=1
	battlefield.enemy_phase_spent[1]=true
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=0 or int(battlefield.enemy_push_plan(manipulator,battlefield.player).position_bonus)!=0:failures.append("battlefield spent actor excluded")
	checks+=1
	battlefield.enemy_phase_spent.clear();followup.erase("slow_turns")
	followup["sleep_turns"]=2
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=0:failures.append("battlefield direct incapacitated coverage")
	checks+=1
	followup.erase("sleep_turns")
	if battlefield.enemy_push_attack_coverage(followup,Vector2i(5,3))!=2 or manipulator.pp_control!=5 or followup.pp_primary!=12 or battlefield.player!=Vector2i(3,3) or not battlefield.enemy_actions.is_empty():failures.append("battlefield restored coverage and purity")
	checks+=1
	battlefield.enemy_turn_actions()
	var push_count:int=0
	var follow_count:int=0
	for action in battlefield.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.get("effect",""))=="push":push_count+=1
		if int(action.get("uid",-1))==1 and str(action.get("phase",""))=="attack":follow_count+=1
	if push_count!=1 or follow_count!=1 or manipulator.pp_control!=4 or followup.pp_primary!=11 or battlefield.player!=Vector2i(5,3):failures.append("battlefield actual ordered knockback and followup")
	checks+=1
	print("KINDRIA_BATTLEFIELD_MANIPULATION checks=15")
	# Counterplay derives from personally observed hits on distinct turns.
	var counterplay=Rules.new()
	counterplay.ai_legacy_cardinal_replay=true # Archived cardinal counterplay.
	for y in range(1,9):
		for x in range(1,9):counterplay.cells[Vector2i(x,y)]=true
	counterplay.stairs=Vector2i(8,8);counterplay.relic=Vector2i(8,7)
	counterplay.player=Vector2i(5,4);counterplay.turns=20
	var counter_actor:Dictionary={"uid":0,"pos":Vector2i(2,2),"hp":40,"max_hp":40,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	counterplay.enemies.append(counter_actor)
	counterplay.enemy_remember_incoming(counter_actor,4,"normal")
	counterplay.enemy_remember_incoming(counter_actor,4,"normal")
	if counterplay.enemy_counter_pattern(counter_actor,"ranged") or int(counter_actor.counter_hit_streak)!=1:failures.append("counterplay no multihit overcount")
	checks+=1
	counterplay.turns=21;counterplay.enemy_remember_incoming(counter_actor,4,"normal")
	if not counterplay.enemy_counter_pattern(counter_actor,"ranged") or counterplay.enemy_counter_pattern(counter_actor,"close"):failures.append("counterplay distinct ranged hits")
	checks+=1
	counterplay.cells.erase(Vector2i(3,4))
	if counterplay.enemy_counter_cover_step(counter_actor,counterplay.player)!=Vector2i(2,3):failures.append("counterplay cover approach")
	checks+=1
	counterplay.traps[Vector2i(2,3)]="snare"
	if counterplay.enemy_counter_cover_step(counter_actor,counterplay.player)!=counter_actor.pos:failures.append("counterplay unsafe cover excluded")
	counterplay.traps.clear()
	checks+=1
	counter_actor["windup"]=true
	if counterplay.enemy_counter_cover_step(counter_actor,counterplay.player)!=counter_actor.pos:failures.append("counterplay windup preserved")
	counter_actor.erase("windup")
	checks+=1
	counterplay.enemy_turn_actions()
	if counter_actor.pos!=Vector2i(2,3) or counterplay.enemy_actions.size()!=1 or int(counter_actor.get("counter_cover_turn",-1))!=22:failures.append("counterplay real cover movement")
	checks+=1
	counterplay.turns=25
	if counterplay.enemy_counter_pattern(counter_actor,"ranged"):failures.append("counterplay pattern expiry")
	checks+=1
	counter_actor.pos=Vector2i(2,2);counterplay.player=Vector2i(3,2)
	counterplay.turns=30;counterplay.enemy_remember_incoming(counter_actor,3,"normal")
	counterplay.turns=31;counterplay.enemy_remember_incoming(counter_actor,3,"normal")
	if not counterplay.enemy_counter_pattern(counter_actor,"close") or counterplay.enemy_counter_pattern(counter_actor,"ranged"):failures.append("counterplay pattern switches")
	checks+=1
	counter_actor.pp_primary=12
	counterplay.shield_kind="protect";counterplay.shield_turns=2
	counterplay.enemy_turn_actions()
	if counter_actor.pp_primary!=12 or not counterplay.enemy_actions.is_empty():failures.append("counterplay protected hold no PP")
	checks+=1
	counterplay.shield_kind="";counterplay.shield_turns=0;counter_actor["stages"]={"accuracy":10}
	counterplay.enemy_turn_actions()
	if counter_actor.pp_primary!=11 or counterplay.enemy_actions.size()!=1 or str(counterplay.enemy_actions[0].phase)!="attack":failures.append("counterplay resumes after protection")
	checks+=1
	print("KINDRIA_INTELLIGENT_COUNTERPLAY checks=10")
	# Pack intentions are local, advisory and bounded to real movement.
	var pack_fixture_hunt=Rules.new()
	pack_fixture_hunt.ai_legacy_cardinal_replay=true # Historical cardinal flank path.
	for y in range(1,9):
		for x in range(1,9):pack_fixture_hunt.cells[Vector2i(x,y)]=true
	pack_fixture_hunt.player=Vector2i(4,4);pack_fixture_hunt.stairs=Vector2i(8,8);pack_fixture_hunt.relic=Vector2i(8,7);pack_fixture_hunt.turns=20
	var pack_actor_hunt:Dictionary={"uid":0,"pos":Vector2i(5,6),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var pack_anchor:Dictionary={"uid":1,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var pack_peer:Dictionary={"uid":2,"pos":Vector2i(6,5),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	pack_fixture_hunt.enemies.append(pack_actor_hunt);pack_fixture_hunt.enemies.append(pack_anchor);pack_fixture_hunt.enemies.append(pack_peer)
	var pack_first:Dictionary=pack_fixture_hunt.enemy_pack_intercept_plan(pack_actor_hunt,pack_fixture_hunt.player)
	var pack_post:Vector2i=pack_first.get("post",Vector2i.ZERO)
	if pack_first.is_empty() or pack_fixture_hunt.distance(pack_post,pack_fixture_hunt.player)!=1 or pack_fixture_hunt.distance(pack_actor_hunt.pos,pack_first.get("step",pack_actor_hunt.pos))!=1:failures.append("pack valid interception post")
	checks+=1
	if pack_actor_hunt.has("pack_post") or pack_actor_hunt.pos!=Vector2i(5,6) or not pack_fixture_hunt.enemy_actions.is_empty():failures.append("pack plan purity")
	checks+=1
	pack_fixture_hunt.enemy_pack_commit(pack_peer,pack_fixture_hunt.player,pack_post)
	if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post):failures.append("pack visible peer intention")
	checks+=1
	# Claims are advisory and must not use a concealed target's actual tile.
	for hidden_phase in ["underground","airborne","vanish"]:
		pack_fixture_hunt.charge_phase=hidden_phase
		if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).is_empty():failures.append("pack concealed claim ignored "+hidden_phase)
	pack_fixture_hunt.charge_phase=""
	checks+=1
	pack_peer["slow_turns"]=2
	if pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post):failures.append("pack skipped slow phase releases claim")
	checks+=1
	pack_peer["slow_turns"]=3
	if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post):failures.append("pack executable slow phase preserves claim")
	pack_peer.erase("slow_turns")
	checks+=1
	if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post) or pack_peer.pos!=Vector2i(6,5) or pack_actor_hunt.pos!=Vector2i(5,6) or not pack_fixture_hunt.enemy_actions.is_empty():failures.append("pack restored claim and planning purity")
	checks+=1
	var pack_alternative:Dictionary=pack_fixture_hunt.enemy_pack_intercept_plan(pack_actor_hunt,pack_fixture_hunt.player)
	if pack_alternative.is_empty() or pack_alternative.get("post",Vector2i.ZERO)==pack_post or pack_alternative.get("step",Vector2i.ZERO)==pack_post:failures.append("pack distinct flank allocation")
	checks+=1
	pack_peer["sleep_turns"]=2
	if pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post):failures.append("pack incapacitated claim ignored")
	pack_peer.erase("sleep_turns")
	checks+=1
	pack_fixture_hunt.turns=22
	if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).is_empty():failures.append("pack stale claim expires")
	checks+=1
	pack_fixture_hunt.enemy_pack_commit(pack_peer,pack_fixture_hunt.player,pack_post)
	pack_fixture_hunt.traps[pack_post]="snare"
	if pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,pack_fixture_hunt.player).has(pack_post):failures.append("pack hazard invalidates claim")
	pack_fixture_hunt.traps.clear()
	checks+=1
	if not pack_fixture_hunt.enemy_pack_reserved_posts(pack_actor_hunt,Vector2i(4,5)).is_empty():failures.append("pack target change invalidates claim")
	checks+=1
	pack_fixture_hunt.charge_phase="airborne"
	if not pack_fixture_hunt.enemy_pack_intercept_plan(pack_actor_hunt,pack_fixture_hunt.player).is_empty():failures.append("pack hidden player gate")
	pack_fixture_hunt.charge_phase=""
	checks+=1
	pack_peer.erase("pack_post")
	pack_fixture_hunt.enemy_turn_actions()
	var pack_moves_hunt:int=0
	for action in pack_fixture_hunt.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":pack_moves_hunt+=1
	if pack_moves_hunt!=1 or int(pack_actor_hunt.get("pack_turn",-1))!=23 or pack_actor_hunt.pp_primary!=0:failures.append("pack real dispatcher commits once")
	checks+=1
	print("KINDRIA_ENEMY_PACK_HUNTING checks=14")
	# Dynamic relief is selected from visible healthy teammates, never new abilities.
	var relief_fixture=Rules.new()
	relief_fixture.ai_legacy_cardinal_replay=true # Archived cardinal relief fixtures.
	for y in range(1,9):
		for x in range(1,9):relief_fixture.cells[Vector2i(x,y)]=true
	relief_fixture.player=Vector2i(4,4);relief_fixture.stairs=Vector2i(8,8);relief_fixture.relic=Vector2i(8,7)
	var relief_guard:Dictionary={"uid":0,"pos":Vector2i(4,6),"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	var relief_wounded:Dictionary={"uid":1,"pos":Vector2i(3,4),"hp":5,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	var relief_ranged:Dictionary={"uid":2,"pos":Vector2i(6,4),"hp":30,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	relief_fixture.enemies.append(relief_guard);relief_fixture.enemies.append(relief_wounded);relief_fixture.enemies.append(relief_ranged)
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief wounded frontline replacement")
	checks+=1
	if relief_guard.pos!=Vector2i(4,6) or relief_guard.pp_primary!=0 or not relief_fixture.enemy_actions.is_empty():failures.append("relief plan purity")
	checks+=1
	relief_fixture.enemy_phase_spent[0]=true
	if relief_fixture.enemy_relief_candidate(relief_guard,relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief spent candidate excluded")
	checks+=1
	relief_fixture.enemy_phase_spent.clear()
	relief_guard["slow_turns"]=2
	if relief_fixture.enemy_relief_candidate(relief_guard,relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief skipped slow candidate excluded")
	checks+=1
	relief_guard["slow_turns"]=3
	if not relief_fixture.enemy_relief_candidate(relief_guard,relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief executable slow candidate retained")
	checks+=1
	relief_guard.erase("slow_turns")
	relief_wounded.hp=30
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief healthy frontline retained")
	checks+=1
	relief_wounded.hp=0
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief fallen frontline with ranged backup")
	checks+=1
	relief_ranged.pp_primary=0
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief exhausted backup")
	checks+=1
	relief_ranged.pp_primary=12;relief_ranged["sleep_turns"]=2
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief incapacitated backup")
	relief_ranged.erase("sleep_turns")
	checks+=1
	# A ranged kit alone cannot provide immediate covering fire.
	if not relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief executable ranged coverage")
	checks+=1
	# Geometry alone is not covering fire against active zero-damage defenses.
	var relief_saved_hp:int=relief_fixture.hp
	for relief_defense in ["protect","endure"]:
		relief_fixture.shield_kind=relief_defense;relief_fixture.shield_turns=2
		relief_fixture.hp=1 if relief_defense=="endure" else relief_saved_hp
		if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief rejects zero damage backup "+relief_defense)
		checks+=1
		relief_ranged["windup"]=true;relief_ranged["aim"]=Vector2i.LEFT
		if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects zero damage windup "+relief_defense)
		checks+=1
		relief_ranged.erase("windup");relief_ranged.erase("aim")
	relief_fixture.shield_kind="";relief_fixture.shield_turns=0;relief_fixture.hp=relief_saved_hp
	if not relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief restores backup after defense")
	checks+=1
	relief_ranged.pos=Vector2i(8,4)
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects out of range backup")
	checks+=1
	relief_ranged.pos=Vector2i(6,4)
	var relief_blocker:Dictionary={"uid":90,"pos":Vector2i(5,4),"hp":30,"kind":0,"species":"rootgnawer"}
	relief_fixture.enemies.append(relief_blocker)
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects obstructed backup")
	relief_fixture.enemies.pop_back()
	checks+=1
	relief_fixture.enemy_phase_spent[2]=true
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects spent backup")
	relief_fixture.enemy_phase_spent.clear()
	checks+=1
	# Slow status alternates skipped and executable phases, including backup.
	for relief_slow in [1,2,3,4]:
		relief_ranged["slow_turns"]=relief_slow
		var relief_can_fire:bool=relief_slow%2==1
		if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player)!=relief_can_fire:failures.append("relief slow phase backup readiness")
		var relief_expected:Vector2i=Vector2i(4,5) if relief_can_fire else relief_guard.pos
		if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_expected:failures.append("relief slow phase replacement")
		checks+=2
	relief_ranged["windup"]=true;relief_ranged["aim"]=Vector2i.LEFT
	relief_ranged["slow_turns"]=2
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief skipped committed backup")
	checks+=1
	relief_ranged["slow_turns"]=3
	if not relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief executable committed backup")
	checks+=1
	relief_ranged.erase("slow_turns")
	relief_ranged["windup"]=true;relief_ranged["aim"]=Vector2i.UP
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects misdirected windup")
	relief_ranged["aim"]=Vector2i.LEFT
	if not relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief accepts executable windup")
	relief_ranged.erase("windup");relief_ranged.erase("aim")
	checks+=1
	relief_fixture.charge_phase="vanish"
	if relief_fixture.enemy_relief_ranged_ready(relief_ranged,relief_fixture.player):failures.append("relief rejects hidden target")
	relief_fixture.charge_phase=""
	if relief_ranged.pp_primary!=12 or relief_ranged.pos!=Vector2i(6,4) or not relief_fixture.enemy_actions.is_empty():failures.append("relief coverage planning purity")
	checks+=1
	relief_guard.hp=12
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief wounded candidate excluded")
	relief_guard.hp=30
	checks+=1
	relief_fixture.traps[Vector2i(4,5)]="snare"
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief unsafe approach excluded")
	relief_fixture.traps.clear()
	checks+=1
	relief_guard.pos=Vector2i(5,5);relief_ranged.pos=Vector2i(6,4)
	if not relief_fixture.enemy_relief_blocks_lane(relief_ranged,Vector2i(5,4),relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief avoids blocking ranged ray")
	checks+=1
	relief_guard.pos=Vector2i(4,6)
	var relief_shooter:Dictionary={"uid":3,"pos":Vector2i(3,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12,"windup":true,"aim":Vector2i.RIGHT}
	relief_fixture.enemies.append(relief_shooter);relief_fixture.cells.erase(Vector2i(3,4))
	if relief_fixture.enemy_line_of_sight(relief_shooter.pos,relief_fixture.player) or not relief_fixture.enemy_relief_blocks_lane(relief_shooter,Vector2i(4,5),relief_fixture.player) or relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=relief_guard.pos:failures.append("relief avoids occluded committed ray")
	checks+=1
	relief_shooter.erase("windup");relief_shooter.erase("aim")
	if relief_fixture.enemy_relief_step(relief_guard,relief_fixture.player)!=Vector2i(4,5):failures.append("relief cancelled ray releases approach")
	checks+=1
	relief_fixture.enemies.erase(relief_shooter);relief_fixture.cells[Vector2i(3,4)]=true
	# Isolate relief dispatch from the guard’s legal support move.
	relief_guard["pp_support"]=0
	relief_fixture.enemies.remove_at(1)
	relief_fixture.enemy_turn_actions()
	var relief_moves:int=0
	for action in relief_fixture.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":relief_moves+=1
	if relief_moves!=1 or relief_guard.pos!=Vector2i(4,5) or relief_guard.pp_primary!=0:failures.append("relief real turn dispatch")
	checks+=1
	print("KINDRIA_DYNAMIC_COMBAT_ROLES checks=16")
	# Reflected diagonal frontline relief honors actual adjacency, safety and turn budget.
	for rf_diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var rf_dir:Vector2i=rf_diag
		var rf8=Rules.new()
		for rf_y in range(1,12):
			for rf_x in range(1,12):rf8.cells[Vector2i(rf_x,rf_y)]=true
		rf8.player=Vector2i(6,6);rf8.stairs=Vector2i(11,11);rf8.relic=Vector2i(11,10);rf8.turns=20;rf8.hp=100;rf8.max_hp=100
		var rf_origin:Vector2i=rf8.player+rf_dir*2
		var rf_post:Vector2i=rf8.player+rf_dir
		var rf_guard:Dictionary={"uid":895,"pos":rf_origin,"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0}
		var rf_wounded:Dictionary={"uid":896,"pos":rf8.player+Vector2i(rf_dir.x,-rf_dir.y),"hp":5,"max_hp":30,"kind":0,"species":"bramble_pup","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		rf8.enemies.append(rf_guard);rf8.enemies.append(rf_wounded)
		for rf_d in Rules.DIR8:
			if rf_d!=-rf_dir:rf8.player_traps[rf_origin+rf_d]="snare"
		var rf_rng:int=rf8.rng.state
		if not rf8.enemy_relief_candidate(rf_guard,rf8.player) or rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_post:failures.append("octant relief diagonal wounded frontline "+str(rf_dir))
		checks+=1
		if rf_guard.pos!=rf_origin or rf_guard.pp_primary!=0 or rf8.rng.state!=rf_rng or not rf8.enemy_actions.is_empty():failures.append("octant relief planning purity "+str(rf_dir))
		checks+=1
		rf_wounded.hp=30
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief respects healthy diagonal frontline "+str(rf_dir))
		rf_wounded.hp=5
		checks+=1
		rf8.player_traps[rf_post]="snare"
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief trapped post "+str(rf_dir))
		rf8.player_traps.erase(rf_post)
		checks+=1
		var rf_corner:Vector2i=rf_origin-Vector2i(rf_dir.x,0)
		rf8.cells.erase(rf_corner)
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief strict corner "+str(rf_dir))
		rf8.cells[rf_corner]=true
		checks+=1
		rf8.enemy_phase_spent[895]=true
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief spent guard "+str(rf_dir))
		rf8.enemy_phase_spent.clear()
		checks+=1
		rf8.charge_phase="vanish"
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief hidden player "+str(rf_dir))
		rf8.charge_phase=""
		checks+=1
		rf_guard["slow_turns"]=2
		if rf8.enemy_relief_step(rf_guard,rf8.player)!=rf_origin:failures.append("octant relief skipped slow phase "+str(rf_dir))
		rf_guard.erase("slow_turns")
		checks+=1
		rf8.enemy_turn_actions()
		var rf_moves:int=0
		for rf_action in rf8.enemy_actions:
			if int(rf_action.get("uid",-1))==895 and str(rf_action.phase)=="move":rf_moves+=1
		if rf_guard.pos!=rf_post or rf_moves!=1 or rf_guard.pp_primary!=0:failures.append("octant relief real movement budget "+str(rf_dir))
		checks+=1
	print("KINDRIA_OCTANT_RELIEF checks=36")
	# Finishers use real non-critical HP estimates, not tactical utility scores.
	var opportunity=Rules.new()
	for y in range(1,7):
		for x in range(1,7):opportunity.cells[Vector2i(x,y)]=true
	opportunity.player=Vector2i(3,3);opportunity.stairs=Vector2i(6,6);opportunity.relic=Vector2i(6,5)
	opportunity.hp=1;opportunity.max_hp=30
	var finisher:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":10,"stages":{"accuracy":10}}
	opportunity.enemies.append(finisher)
	var finish_skill:Array=opportunity.signature_skill(finisher)
	var finish_damage:int=opportunity.enemy_opportunity_damage(finisher,[],false,true)
	if finish_damage<1 or not opportunity.enemy_basic_finish(finisher):failures.append("opportunity basic finisher")
	checks+=1
	var prior_multiplier:float=opportunity.last_type_multiplier
	opportunity.enemy_opportunity_damage(finisher,finish_skill,false)
	if opportunity.hp!=1 or opportunity.last_type_multiplier!=prior_multiplier or finisher.pp_primary!=12 or not opportunity.enemy_actions.is_empty():failures.append("opportunity estimate purity")
	checks+=1
	opportunity.hp=finish_damage+1
	if opportunity.enemy_basic_finish(finisher):failures.append("opportunity no premature basic")
	checks+=1
	opportunity.hp=1;opportunity.shield_kind="protect";opportunity.shield_turns=2
	if opportunity.enemy_basic_finish(finisher) or opportunity.enemy_opportunity_bonus(finisher,finish_skill,false)>0.0:failures.append("opportunity protect gate")
	checks+=1
	opportunity.shield_kind="endure"
	if opportunity.enemy_opportunity_damage(finisher,[],false,true)!=0:failures.append("opportunity endure gate")
	checks+=1
	opportunity.shield_kind="";opportunity.shield_turns=0
	opportunity.charge_phase="airborne"
	if opportunity.enemy_basic_finish(finisher):failures.append("opportunity hidden charge gate")
	opportunity.charge_phase=""
	checks+=1
	finisher["whiffer_turns"]=2
	if opportunity.enemy_basic_finish(finisher):failures.append("opportunity inaccurate basic gate")
	finisher.erase("whiffer_turns")
	checks+=1
	finisher["windup"]=true
	if opportunity.enemy_basic_finish(finisher):failures.append("opportunity existing windup preserved")
	finisher.erase("windup")
	checks+=1
	if opportunity.enemy_opportunity_bonus(finisher,finish_skill,false)<=0.0:failures.append("opportunity immediate lethal bonus")
	var delayed:Array=finish_skill.duplicate();delayed[1]=true
	if opportunity.enemy_opportunity_bonus(finisher,delayed,false)!=0.0:failures.append("opportunity delayed attack not immediate KO")
	checks+=1
	opportunity.enemy_turn_actions()
	if opportunity.hp!=0 or finisher.pp_primary!=12 or finisher.pp_secondary!=10 or opportunity.enemy_actions.size()!=1 or str(opportunity.enemy_actions[0].move)!="Quick strike":failures.append("opportunity real basic finisher no PP")
	checks+=1
	print("KINDRIA_OPPORTUNITY_EXPLOITATION checks=10")
	# A cautious wounded enemy must not retreat from an available basic KO.
	var finish_conflict=Rules.new()
	for y in range(1,7):
		for x in range(1,7):finish_conflict.cells[Vector2i(x,y)]=true
	finish_conflict.player=Vector2i(3,3);finish_conflict.stairs=Vector2i(6,6);finish_conflict.relic=Vector2i(6,5)
	finish_conflict.hp=1;finish_conflict.max_hp=30;finish_conflict.turns=20
	var finish_cautious:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":3,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":10,"stages":{"accuracy":10},"incoming_turn":20,"incoming_damage":10}
	finish_conflict.enemies.append(finish_cautious)
	if not finish_conflict.enemy_basic_finish(finish_cautious) or not finish_conflict.enemy_risk_has_finisher(finish_cautious):failures.append("tactical polish credible finisher")
	checks+=1
	finish_conflict.enemy_turn_actions()
	if finish_conflict.hp!=0 or finish_cautious.pos!=Vector2i(2,3) or finish_cautious.pp_primary!=12 or finish_cautious.pp_secondary!=10 or finish_conflict.enemy_actions.size()!=1 or str(finish_conflict.enemy_actions[0].get("move",""))!="Quick strike":failures.append("tactical polish finisher overrides retreat")
	checks+=1
	print("KINDRIA_TACTICAL_POLISH checks=2")
	# Visible player charge responses must use real catalog geometry and legal actions.
	var charge_counter_fixture=Rules.new()
	for y in range(1,7):
		for x in range(1,7):charge_counter_fixture.cells[Vector2i(x,y)]=true
	charge_counter_fixture.player=Vector2i(3,3);charge_counter_fixture.stairs=Vector2i(6,6);charge_counter_fixture.relic=Vector2i(6,5)
	charge_counter_fixture.hp=100;charge_counter_fixture.max_hp=100;charge_counter_fixture.turns=20
	var charge_counter_actor:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"pp_control":0}
	charge_counter_fixture.enemies.append(charge_counter_actor)
	charge_counter_fixture.charged_move_id="eos_075";charge_counter_fixture.charged_aim=Vector2i.LEFT;charge_counter_fixture.charge_phase="gather"
	var counter_threat:Dictionary=charge_counter_fixture.enemy_visible_charge_threat(charge_counter_actor)
	if not counter_threat.has(charge_counter_actor.pos) or counter_threat.has(Vector2i(2,2)):failures.append("charge counter real focused fist footprint")
	checks+=1
	# Compare saturated congestion scoring to full-roster evaluation while
	# preserving real charged geometry and counterattack preferences.
	var ce53_fast:Dictionary={"peer_checks":0}
	var ce53_ref:Dictionary={"peer_checks":0}
	var ce53_peers:Array[Dictionary]=[]
	for ce53_pos in [Vector2i(1,1),Vector2i(2,1),Vector2i(3,1),Vector2i(1,5),Vector2i(2,5),Vector2i(3,5),Vector2i(5,2),Vector2i(5,4)]:
		var ce53_peer:Dictionary={"uid":530+ce53_peers.size(),"pos":ce53_pos,"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12}
		ce53_peers.append(ce53_peer);charge_counter_fixture.enemies.append(ce53_peer)
	var ce53_rng:int=charge_counter_fixture.rng.state
	var ce53_cases:int=0
	var ce53_winners:int=0
	for ce53_mode in [false,true]:
		charge_counter_fixture.ai_legacy_cardinal_replay=ce53_mode
		for ce53_move in ["eos_075","eos_060"]:
			charge_counter_fixture.charged_move_id=ce53_move
			for ce53_state in range(4):
				ce53_peers[0].hp=0 if ce53_state==1 else 20
				ce53_peers[1]["sleep_turns"]=2 if ce53_state==2 else 0
				ce53_peers[2].pos=Vector2i(3,2) if ce53_state==3 else Vector2i(3,1)
				for ce53_trap in [Vector2i.ZERO,Vector2i(2,2),Vector2i(2,4)]:
					if ce53_trap!=Vector2i.ZERO:charge_counter_fixture.traps[ce53_trap]="snare"
					var ce53_actual:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor,true,ce53_fast)
					var ce53_expected:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor,false,ce53_ref)
					if ce53_actual!=ce53_expected:failures.append("charge evasion congestion exact parity")
					if ce53_actual!=charge_counter_actor.pos:ce53_winners+=1
					charge_counter_fixture.traps.erase(ce53_trap)
					ce53_cases+=1;checks+=1
	if int(ce53_fast.peer_checks)>=int(ce53_ref.peer_checks) or ce53_winners<=0:failures.append("charge evasion congestion work coverage")
	checks+=1
	if charge_counter_fixture.rng.state!=ce53_rng or charge_counter_actor.pos!=Vector2i(2,3) or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("charge evasion congestion purity")
	checks+=1
	for ce53_peer in ce53_peers:charge_counter_fixture.enemies.erase(ce53_peer)
	charge_counter_fixture.ai_legacy_cardinal_replay=false;charge_counter_fixture.charged_move_id="eos_075"
	print("KINDRIA_CHARGE_EVASION_ROSTER cases=%d winners=%d optimized=%d reference=%d"%[ce53_cases,ce53_winners,int(ce53_fast.peer_checks),int(ce53_ref.peer_checks)])
	var counter_evade:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if counter_evade==charge_counter_actor.pos or counter_threat.has(counter_evade) or not charge_counter_fixture.enemy_ambush_safe_tile(counter_evade) or charge_counter_actor.pp_primary!=12:failures.append("charge counter pure safe evasion")
	checks+=1
	charge_counter_fixture.charged_move_id="eos_060"
	if not charge_counter_fixture.enemy_visible_charge_threat(charge_counter_actor).has(Vector2i(2,2)):failures.append("charge counter corner-front footprint")
	checks+=1
	charge_counter_fixture.charged_move_id="eos_075";charge_counter_fixture.charged_aim=Vector2i.RIGHT
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=charge_counter_actor.pos:failures.append("charge counter no response outside threat")
	charge_counter_fixture.charged_aim=Vector2i.LEFT
	checks+=1
	charge_counter_fixture.charged_move_id="eos_153";charge_counter_fixture.charge_phase="airborne"
	if not charge_counter_fixture.enemy_visible_charge_threat(charge_counter_actor).is_empty():failures.append("charge counter hidden aim excluded")
	charge_counter_fixture.charged_move_id="eos_075";charge_counter_fixture.charge_phase="gather"
	checks+=1
	charge_counter_actor["stuck_turns"]=2
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=charge_counter_actor.pos:failures.append("charge counter rooted actor")
	charge_counter_actor.erase("stuck_turns")
	checks+=1
	charge_counter_fixture.traps[Vector2i(2,2)]="snare";charge_counter_fixture.traps[Vector2i(2,4)]="snare";charge_counter_fixture.traps[Vector2i(1,3)]="snare"
	var diagonal_evade:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if diagonal_evade==charge_counter_actor.pos or (diagonal_evade-charge_counter_actor.pos) in Rules.DIR or not charge_counter_fixture.step_clear(charge_counter_actor.pos,diagonal_evade-charge_counter_actor.pos) or counter_threat.has(diagonal_evade) or not charge_counter_fixture.enemy_ambush_safe_tile(diagonal_evade):failures.append("charge counter safe diagonal escape")
	checks+=1
	for diagonal_direction in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		charge_counter_fixture.traps[charge_counter_actor.pos+diagonal_direction]="snare"
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=charge_counter_actor.pos:failures.append("charge counter no unsafe escape")
	charge_counter_fixture.traps.clear()
	checks+=1
	# Two visible party members cover every otherwise legal cardinal escape.
	# A safer diagonal must win without granting an extra action or revealing
	# hidden party members. Cardinal replay remains restricted to four headings.
	var ce54_a:Dictionary={"uid":540,"pos":Vector2i(1,2),"hp":20}
	var ce54_b:Dictionary={"uid":541,"pos":Vector2i(2,5),"hp":20}
	charge_counter_fixture.allies.append(ce54_a);charge_counter_fixture.allies.append(ce54_b)
	var ce54_map:Dictionary=charge_counter_fixture.enemy_charge_party_exposure(charge_counter_actor)
	for ce54_q in [Vector2i(1,3),Vector2i(2,2),Vector2i(2,4)]:
		if int(ce54_map.get(ce54_q,0))!=1:failures.append("multi-threat cardinal exposure")
		checks+=1
	var ce54_rng:int=charge_counter_fixture.rng.state
	var ce54_step:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if ce54_step==charge_counter_actor.pos or (ce54_step-charge_counter_actor.pos) in Rules.DIR or ce54_map.has(ce54_step) or counter_threat.has(ce54_step) or not charge_counter_fixture.enemy_ambush_safe_tile(ce54_step) or not charge_counter_fixture.step_clear(charge_counter_actor.pos,ce54_step-charge_counter_actor.pos):failures.append("multi-threat safer diagonal")
	checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=true
	var ce54_legacy:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if (ce54_legacy-charge_counter_actor.pos) not in Rules.DIR or int(ce54_map.get(ce54_legacy,0))!=1:failures.append("multi-threat cardinal replay")
	checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=false
	ce54_a.hp=0
	if charge_counter_fixture.enemy_charge_party_exposure(charge_counter_actor).has(Vector2i(1,3)):failures.append("multi-threat dead ally ignored")
	checks+=1
	ce54_a.hp=20;ce54_b.hp=0
	charge_counter_fixture.cells.erase(Vector2i(1,2))
	if not charge_counter_fixture.enemy_charge_party_exposure(charge_counter_actor).is_empty():failures.append("multi-threat off-map ally ignored")
	charge_counter_fixture.cells[Vector2i(1,2)]=true
	checks+=1
	if charge_counter_fixture.rng.state!=ce54_rng or charge_counter_actor.pos!=Vector2i(2,3) or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("multi-threat planning purity")
	checks+=1
	charge_counter_fixture.allies.clear()
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=counter_evade:failures.append("multi-threat no ally parity")
	checks+=1
	print("KINDRIA_MULTI_THREAT_EVASION checks=9")
	# The only legal cardinal escape is a pocket with no safe onward step.
	# The diagonal route is legal and leads out of the visible danger zone.
	var ce55_origin:Vector2i=charge_counter_actor.pos
	var ce55_pocket:=Vector2i(2,2)
	for ce55_trap in [Vector2i(1,1),Vector2i(2,1),Vector2i(3,1),Vector2i(1,2),Vector2i(3,2),Vector2i(1,3),Vector2i(2,4)]:
		charge_counter_fixture.traps[ce55_trap]="snare"
	var ce55_occupied:Dictionary=charge_counter_fixture.navigation_occupancy(false)
	if charge_counter_fixture.enemy_charge_escape_has_exit(ce55_origin,ce55_pocket,counter_threat,{},{},ce55_occupied):failures.append("charge route pocket rejects return and hazards")
	checks+=1
	var ce55_rng:int=charge_counter_fixture.rng.state
	var ce55_step:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if ce55_step==ce55_origin or (ce55_step-ce55_origin) in Rules.DIR or counter_threat.has(ce55_step) or not charge_counter_fixture.step_clear(ce55_origin,ce55_step-ce55_origin) or not charge_counter_fixture.enemy_charge_escape_has_exit(ce55_origin,ce55_step,counter_threat,{},{},ce55_occupied):failures.append("charge route open diagonal wins pocket")
	checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=true
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=ce55_pocket:failures.append("charge route cardinal fallback when trapped")
	checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=false
	charge_counter_fixture.traps.clear()
	# Restrict the direct helper to one diagonal exit: corner walls,
	# a reservation, occupancy, and second-step danger must each veto it.
	var ce55_q:=Vector2i(2,2)
	var ce55_next:=Vector2i(1,1)
	for ce55_d in Rules.DIR8:
		if ce55_q+ce55_d!=ce55_next and ce55_q+ce55_d!=ce55_origin:charge_counter_fixture.traps[ce55_q+ce55_d]="snare"
	if not charge_counter_fixture.enemy_charge_escape_has_exit(ce55_origin,ce55_q,counter_threat,{},{},ce55_occupied):failures.append("charge route legal onward diagonal")
	checks+=1
	for ce55_reason in range(4):
		var ce55_exposure:Dictionary={}
		var ce55_reserve:Dictionary={}
		var ce55_blocks:Dictionary=ce55_occupied.duplicate()
		if ce55_reason==0:ce55_exposure[ce55_next]=1
		if ce55_reason==1:ce55_reserve[ce55_next]=true
		if ce55_reason==2:ce55_blocks[ce55_next]=true
		if ce55_reason==3:charge_counter_fixture.cells.erase(Vector2i(1,2))
		if charge_counter_fixture.enemy_charge_escape_has_exit(ce55_origin,ce55_q,counter_threat,ce55_exposure,ce55_reserve,ce55_blocks):failures.append("charge route unsafe onward veto")
		if ce55_reason==3:charge_counter_fixture.cells[Vector2i(1,2)]=true
		checks+=1
	charge_counter_fixture.traps.clear()
	charge_counter_fixture.allies.append({"uid":550,"pos":Vector2i(4,6),"hp":20})
	if charge_counter_fixture.enemy_charge_party_exposure(charge_counter_actor).has(Vector2i(4,5)) or int(charge_counter_fixture.enemy_charge_party_exposure(charge_counter_actor,2).get(Vector2i(4,5),0))!=1:failures.append("charge route second-step visible party range")
	checks+=1
	charge_counter_fixture.allies.clear()
	if charge_counter_fixture.rng.state!=ce55_rng or charge_counter_actor.pos!=ce55_origin or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("charge route lookahead purity")
	checks+=1
	print("KINDRIA_CHARGE_ESCAPE_ROUTE checks=10")
	# A safe second-step firing tile is useful only when its edge, occupancy,
	# hazards and observed attack geometry all agree with the live rules.
	var ce56_q:=Vector2i(1,4)
	var ce56_next:=Vector2i(2,4)
	var ce56_blocks:Dictionary=charge_counter_fixture.navigation_occupancy(false)
	for ce56_d in Rules.DIR8:
		if ce56_q+ce56_d!=ce56_next:charge_counter_fixture.traps[ce56_q+ce56_d]="snare"
	var ce56_rng:int=charge_counter_fixture.rng.state
	if charge_counter_fixture.enemy_recovery_attack_tile(charge_counter_actor,ce56_q,charge_counter_fixture.player,{}) or not charge_counter_fixture.enemy_recovery_attack_tile(charge_counter_actor,ce56_next,charge_counter_fixture.player,{}):failures.append("charge counterattack projected geometry")
	checks+=1
	if not charge_counter_fixture.enemy_charge_escape_attack(charge_counter_actor,ce56_q,counter_threat,{},{},ce56_blocks,{},{}):failures.append("charge counterattack safe followup")
	checks+=1
	for ce56_reason in range(3):
		var ce56_exposure:Dictionary={}
		var ce56_reserved:Dictionary={}
		var ce56_occupied:Dictionary=ce56_blocks.duplicate()
		if ce56_reason==0:ce56_exposure[ce56_next]=1
		if ce56_reason==1:ce56_reserved[ce56_next]=true
		if ce56_reason==2:ce56_occupied[ce56_next]=true
		if charge_counter_fixture.enemy_charge_escape_attack(charge_counter_actor,ce56_q,counter_threat,ce56_exposure,ce56_reserved,ce56_occupied,{},{}):failures.append("charge counterattack unsafe followup")
		checks+=1
	charge_counter_fixture.traps.clear()
	# Exact cached/uncached decisions across trap layouts and both direction modes.
	var ce56_fast:Dictionary={"exit_checks":0,"exit_hits":0}
	var ce56_ref:Dictionary={"exit_checks":0}
	var ce56_cases:int=0
	for ce56_mode in [false,true]:
		charge_counter_fixture.ai_legacy_cardinal_replay=ce56_mode
		for ce56_move in ["eos_075","eos_060"]:
			charge_counter_fixture.charged_move_id=ce56_move
			for ce56_mask in range(16):
				for ce56_i in range(4):
					var ce56_tile:Vector2i=charge_counter_actor.pos+Rules.DIR[ce56_i]
					if (ce56_mask & (1<<ce56_i))!=0:charge_counter_fixture.traps[ce56_tile]="snare"
				var ce56_actual:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor,true,ce56_fast)
				var ce56_expected:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor,false,ce56_ref)
				if ce56_actual!=ce56_expected:failures.append("charge escape cached exact parity")
				charge_counter_fixture.traps.clear()
				ce56_cases+=1;checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=false;charge_counter_fixture.charged_move_id="eos_075"
	# Guaranteed overlap in the two public read-only exit probes.
	var ce56_memo:Dictionary={}
	var ce56_probe:Dictionary={"exit_checks":0,"exit_hits":0}
	for ce56_repeat in range(2):
		if not charge_counter_fixture.enemy_charge_escape_has_exit(charge_counter_actor.pos,Vector2i(2,2),counter_threat,{},{},ce56_blocks,ce56_memo,true,ce56_probe):failures.append("charge escape repeated safe probe")
		checks+=1
	if int(ce56_probe.exit_hits)<=0 or int(ce56_fast.exit_checks)>int(ce56_ref.exit_checks):failures.append("charge escape reuse coverage")
	checks+=1
	if charge_counter_fixture.rng.state!=ce56_rng or charge_counter_actor.pos!=Vector2i(2,3) or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("charge counterattack planning purity")
	checks+=1
	print("KINDRIA_CHARGE_COUNTERATTACK_ROUTE cases=%d optimized=%d reference=%d hits=%d"%[ce56_cases,int(ce56_fast.exit_checks),int(ce56_ref.exit_checks),int(ce56_fast.exit_hits)])
	# A previously evading visible partner at the map edge has one exit.
	# Protect it when another equally safe escape is available, not as a wall.
	charge_counter_fixture.charged_move_id="eos_060"
	var ce57_threat:Dictionary=charge_counter_fixture.enemy_visible_charge_threat(charge_counter_actor)
	var ce57_peer:Dictionary={"uid":570,"pos":Vector2i(1,2),"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"pp_primary":12}
	charge_counter_fixture.enemies.append(ce57_peer)
	charge_counter_fixture.traps[Vector2i(1,1)]="snare";charge_counter_fixture.traps[Vector2i(2,1)]="snare"
	charge_counter_fixture.enemy_charge_evasion_posts[570]={"from":Vector2i(2,2),"to":ce57_peer.pos}
	var ce57_protected:Dictionary=charge_counter_fixture.enemy_charge_group_exits(charge_counter_actor,ce57_threat,{},charge_counter_fixture.navigation_occupancy(false))
	if ce57_protected.size()!=1 or not ce57_protected.has(Vector2i(1,3)):failures.append("charge group sole exit claim")
	checks+=1
	var ce57_rng:int=charge_counter_fixture.rng.state
	var ce57_step:Vector2i=charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)
	if ce57_step==charge_counter_actor.pos or ce57_protected.has(ce57_step) or ce57_threat.has(ce57_step):failures.append("charge group complementary escape")
	checks+=1
	# If no alternative exists, the advisory claim never prevents survival.
	for ce57_d in Rules.DIR8:
		var ce57_tile:Vector2i=charge_counter_actor.pos+ce57_d
		if ce57_tile!=Vector2i(1,3):charge_counter_fixture.traps[ce57_tile]="snare"
	if charge_counter_fixture.enemy_charge_evasion_step(charge_counter_actor)!=Vector2i(1,3):failures.append("charge group survival overrides claim")
	checks+=1
	charge_counter_fixture.traps.clear()
	charge_counter_fixture.traps[Vector2i(1,1)]="snare";charge_counter_fixture.traps[Vector2i(2,1)]="snare"
	for ce57_reason in range(4):
		ce57_peer.hp=0 if ce57_reason==0 else 20
		ce57_peer["sleep_turns"]=2 if ce57_reason==1 else 0
		charge_counter_fixture.enemy_charge_evasion_posts[570]={"from":Vector2i(5,5) if ce57_reason==2 else Vector2i(2,2),"to":Vector2i(1,1) if ce57_reason==3 else ce57_peer.pos}
		if not charge_counter_fixture.enemy_charge_group_exits(charge_counter_actor,ce57_threat,{},charge_counter_fixture.navigation_occupancy(false)).is_empty():failures.append("charge group invalid claim ignored")
		checks+=1
	charge_counter_fixture.enemy_charge_evasion_posts[570]={"from":Vector2i(2,2),"to":ce57_peer.pos}
	charge_counter_fixture.traps.erase(Vector2i(1,1))
	if not charge_counter_fixture.enemy_charge_group_exits(charge_counter_actor,ce57_threat,{},charge_counter_fixture.navigation_occupancy(false)).is_empty():failures.append("charge group multiple exits not exclusive")
	checks+=1
	if charge_counter_fixture.rng.state!=ce57_rng or charge_counter_actor.pos!=Vector2i(2,3) or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("charge group planning purity")
	checks+=1
	charge_counter_fixture.enemies.erase(ce57_peer);charge_counter_fixture.traps.clear()
	charge_counter_fixture.enemy_charge_evasion_posts.clear()
	charge_counter_fixture.charged_move_id="eos_075"
	print("KINDRIA_CHARGE_GROUP_ESCAPE checks=9")
	var counter_push:Dictionary=charge_counter_fixture.enemy_push_plan(charge_counter_actor,charge_counter_fixture.player)
	if charge_counter_fixture.enemy_charge_push_bonus(charge_counter_actor,counter_push)!=3 or charge_counter_fixture.player!=Vector2i(3,3):failures.append("charge counter push shifts release origin without mutation")
	checks+=1
	charge_counter_actor["control_move"]="eos_284"
	if charge_counter_fixture.enemy_execute_control(0):failures.append("charge counter no learned PP no control")
	checks+=1
	charge_counter_fixture.enemy_turn_actions()
	if charge_counter_actor.pos==Vector2i(2,3) or counter_threat.has(charge_counter_actor.pos) or charge_counter_fixture.enemy_actions.size()!=1 or str(charge_counter_fixture.enemy_actions[0].phase)!="move" or charge_counter_actor.pp_primary!=12 or charge_counter_fixture.charged_move_id!="eos_075":failures.append("charge counter actual single evasion preserves release")
	checks+=1
	if not charge_counter_fixture.enemy_charge_evasion_posts.is_empty():failures.append("charge group phase evidence cleared")
	checks+=1
	print("KINDRIA_CHARGE_COUNTERPLAY checks=12")
	if int(charge_counter_actor.get("charge_evade_turn",-1))!=charge_counter_fixture.turns or charge_counter_actor.get("charge_evade_post",Vector2i.ZERO)!=charge_counter_actor.pos or charge_counter_actor.get("charge_evade_target",Vector2i.ZERO)!=charge_counter_fixture.player:failures.append("post evade actual evidence")
	checks+=1
	var ce58_origin:=Vector2i(1,4)
	charge_counter_actor.pos=ce58_origin
	charge_counter_actor["charge_evade_post"]=ce58_origin
	charge_counter_fixture.turns+=1
	charge_counter_fixture.charge_phase=""
	charge_counter_fixture.enemy_actions.clear()
	var ce58_rng:int=charge_counter_fixture.rng.state
	var ce58_step:Vector2i=charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)
	if ce58_step==ce58_origin or not charge_counter_fixture.step_clear(ce58_origin,ce58_step-ce58_origin) or not charge_counter_fixture.enemy_recovery_attack_tile(charge_counter_actor,ce58_step,charge_counter_fixture.player,{}) or not charge_counter_fixture.enemy_ambush_safe_tile(ce58_step):failures.append("post evade legal offensive recovery")
	checks+=1
	for ce58_guard in range(5):
		if ce58_guard==0:charge_counter_fixture.charge_phase="gather"
		if ce58_guard==1:charge_counter_actor["stuck_turns"]=2
		if ce58_guard==2:charge_counter_actor["charge_evade_turn"]=charge_counter_fixture.turns-2
		if ce58_guard==3:charge_counter_actor["charge_evade_target"]=Vector2i(4,3)
		if ce58_guard==4:charge_counter_actor["charge_evade_post"]=Vector2i(1,5)
		if charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)!=ce58_origin:failures.append("post evade invalid evidence guard")
		charge_counter_fixture.charge_phase="";charge_counter_actor.erase("stuck_turns")
		charge_counter_actor["charge_evade_turn"]=charge_counter_fixture.turns-1
		charge_counter_actor["charge_evade_target"]=charge_counter_fixture.player;charge_counter_actor["charge_evade_post"]=ce58_origin
		checks+=1
	for ce58_d in Rules.DIR8:
		charge_counter_fixture.traps[ce58_origin+ce58_d]="snare"
	if charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)!=ce58_origin:failures.append("post evade blocked route")
	checks+=1
	charge_counter_fixture.traps.clear()
	if charge_counter_fixture.rng.state!=ce58_rng or charge_counter_actor.pos!=ce58_origin or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("post evade planning purity")
	checks+=1
	print("KINDRIA_POST_EVASION_RECOVERY checks=9")
	# Synchronized recovery counts only visible, unspent allies with a
	# credible attack. All eight bearings must rotate symmetrically.
	var ce59_peer:Dictionary={"uid":590,"pos":Vector2i(2,2),"hp":20,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	var ce59_peers:Array[Dictionary]=[ce59_peer]
	charge_counter_fixture.enemies.append(ce59_peer)
	var ce59_work:Dictionary={"coverage_checks":0}
	var ce59_headings:Dictionary=charge_counter_fixture.enemy_regroup_attack_headings(charge_counter_actor,charge_counter_fixture.player,ce59_peers,ce59_work)
	if ce59_headings.size()!=1 or not ce59_headings.has(Vector2i(-1,-1)) or int(ce59_work.coverage_checks)!=1:failures.append("regroup witnessed diagonal attack heading")
	checks+=1
	for ce59_d in Rules.DIR8:
		var ce59_mask:Dictionary={ce59_d:true}
		for ce59_candidate in Rules.DIR8:
			var ce59_expected:int=4 if ce59_candidate==-ce59_d else (-2 if ce59_candidate==ce59_d else 2)
			if charge_counter_fixture.enemy_regroup_heading_bonus(charge_counter_fixture.player+ce59_candidate,charge_counter_fixture.player,ce59_mask)!=ce59_expected:failures.append("regroup eight direction symmetry")
			checks+=1
	for ce59_reason in range(5):
		ce59_peer.hp=0 if ce59_reason==0 else 20
		ce59_peer["sleep_turns"]=2 if ce59_reason==1 else 0
		ce59_peer["slow_turns"]=2 if ce59_reason==2 else 0
		ce59_peer["whiffer_turns"]=2 if ce59_reason==3 else 0
		if ce59_reason==4:charge_counter_fixture.enemy_phase_spent[590]=true
		if not charge_counter_fixture.enemy_regroup_attack_headings(charge_counter_actor,charge_counter_fixture.player,ce59_peers).is_empty():failures.append("regroup unavailable peer excluded")
		checks+=1
	charge_counter_fixture.enemy_phase_spent.clear()
	ce59_peer.hp=20;ce59_peer["sleep_turns"]=0;ce59_peer["slow_turns"]=0;ce59_peer["whiffer_turns"]=0
	var ce59_rng:int=charge_counter_fixture.rng.state
	var ce59_step:Vector2i=charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)
	if ce59_step!=ce58_origin and (not charge_counter_fixture.step_clear(ce58_origin,ce59_step-ce58_origin) or not charge_counter_fixture.enemy_ambush_safe_tile(ce59_step) or charge_counter_fixture.enemy_relief_blocks_lane(ce59_peer,ce59_step,charge_counter_fixture.player)):failures.append("regroup coordinated legal movement")
	checks+=1
	if charge_counter_fixture.rng.state!=ce59_rng or charge_counter_actor.pos!=ce58_origin or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("regroup synchronized planning purity")
	checks+=1
	charge_counter_fixture.enemies.erase(ce59_peer)
	if charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)!=ce58_step:failures.append("regroup no peer parity")
	checks+=1
	print("KINDRIA_SYNCHRONIZED_RECOVERY checks=73")
	# Actual observation must produce the heading before the recovery planner
	# can retarget a changed player position. Test every direction and mode.
	var ce60_old:Vector2i=charge_counter_fixture.player
	var ce60_rng:int=charge_counter_fixture.rng.state
	for ce60_legacy in [false,true]:
		charge_counter_fixture.ai_legacy_cardinal_replay=ce60_legacy
		for ce60_d in Rules.DIR8:
			var ce60_target:Vector2i=ce60_old+ce60_d
			charge_counter_fixture.player=ce60_target
			charge_counter_actor["adaptive_seen"]=ce60_old
			charge_counter_actor["adaptive_seen_turn"]=charge_counter_fixture.turns-1
			charge_counter_actor.erase("search_heading");charge_counter_actor.erase("search_heading_turn");charge_counter_actor.erase("search_heading_anchor")
			charge_counter_fixture.adaptive_walk_from=ce60_old;charge_counter_fixture.adaptive_walk_to=ce60_target;charge_counter_fixture.adaptive_walk_turn=charge_counter_fixture.turns-1
			charge_counter_fixture.enemy_observe_movement(charge_counter_actor,ce60_target)
			var ce60_legal:bool=not ce60_legacy or ce60_d in Rules.DIR
			if charge_counter_fixture.enemy_regroup_target_matches(charge_counter_actor,ce60_target)!=ce60_legal:failures.append("adaptive regroup observed eight direction step")
			checks+=1
			charge_counter_fixture.adaptive_walk_turn=-9999
			if charge_counter_fixture.enemy_regroup_target_matches(charge_counter_actor,ce60_target):failures.append("adaptive regroup no forced displacement")
			checks+=1
	charge_counter_fixture.ai_legacy_cardinal_replay=false
	charge_counter_fixture.player=Vector2i(4,3)
	charge_counter_actor["adaptive_seen"]=ce60_old;charge_counter_actor["adaptive_seen_turn"]=charge_counter_fixture.turns-1
	charge_counter_fixture.adaptive_walk_from=ce60_old;charge_counter_fixture.adaptive_walk_to=charge_counter_fixture.player;charge_counter_fixture.adaptive_walk_turn=charge_counter_fixture.turns-1
	charge_counter_fixture.enemy_observe_movement(charge_counter_actor,charge_counter_fixture.player)
	var ce60_step:Vector2i=charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)
	if ce60_step==ce58_origin or not charge_counter_fixture.step_clear(ce58_origin,ce60_step-ce58_origin) or not charge_counter_fixture.enemy_recovery_attack_tile(charge_counter_actor,ce60_step,charge_counter_fixture.player,{}) or not charge_counter_fixture.enemy_ambush_safe_tile(ce60_step):failures.append("adaptive regroup actual moved target recovery")
	checks+=1
	for ce60_guard in range(4):
		charge_counter_actor["search_heading_turn"]=charge_counter_fixture.turns-1 if ce60_guard==0 else charge_counter_fixture.turns
		charge_counter_actor["search_heading_anchor"]=ce60_old if ce60_guard==1 else charge_counter_fixture.player
		charge_counter_actor["search_heading"]=Vector2i.LEFT if ce60_guard==2 else Vector2i.RIGHT
		charge_counter_fixture.charge_phase="vanish" if ce60_guard==3 else ""
		if charge_counter_fixture.enemy_post_evasion_recovery(charge_counter_actor,charge_counter_fixture.player)!=ce58_origin:failures.append("adaptive regroup stale or concealed evidence")
		checks+=1
	charge_counter_fixture.charge_phase=""
	charge_counter_fixture.player=ce60_old
	if charge_counter_fixture.rng.state!=ce60_rng or charge_counter_actor.pos!=ce58_origin or charge_counter_actor.pp_primary!=12 or not charge_counter_fixture.enemy_actions.is_empty():failures.append("adaptive regroup planning purity")
	checks+=1
	print("KINDRIA_ADAPTIVE_REGROUP checks=38")
	# Forecast coverage is a bounded preference, never a substitute for
	# present attack geometry. Use an independent open-room fixture.
	var ce61=Rules.new()
	for ce61_y in range(1,10):
		for ce61_x in range(1,10):ce61.cells[Vector2i(ce61_x,ce61_y)]=true
	ce61.player=Vector2i(5,5);ce61.hp=100;ce61.max_hp=100
	ce61.stairs=Vector2i(9,9);ce61.relic=Vector2i(9,8);ce61.turns=20
	var ce61_actor:Dictionary={"uid":610,"pos":Vector2i(3,4),"hp":30,"max_hp":30,"kind":1,"species":"mossmite","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"adaptive_seen_turn":20,"adaptive_seen":ce61.player,"adaptive_streak":2,"adaptive_heading":Vector2i.RIGHT}
	ce61.enemies.append(ce61_actor)
	var ce61_rng:int=ce61.rng.state
	for ce61_d in Rules.DIR8:
		ce61_actor["adaptive_heading"]=ce61_d
		var ce61_prediction:Vector2i=ce61.enemy_retreat_prediction(ce61_actor,ce61.player)
		if ce61_prediction!=ce61.player+ce61_d:failures.append("regroup forecast eight direction evidence")
		checks+=1
		for ce61_p in [Vector2i(4,4),Vector2i(4,5),Vector2i(4,6),Vector2i(3,3),ce61_prediction]:
			var ce61_expected:int=2 if ce61_p!=ce61_prediction and ce61.enemy_recovery_attack_tile(ce61_actor,ce61_p,ce61_prediction,{}) else 0
			if ce61.enemy_regroup_forecast_bonus(ce61_actor,ce61_p,ce61.player,ce61_prediction,{})!=ce61_expected:failures.append("regroup forecast exact geometry preference")
			checks+=1
	ce61_actor["adaptive_heading"]=Vector2i.RIGHT
	ce61_actor["adaptive_streak"]=0
	if ce61.enemy_retreat_prediction(ce61_actor,ce61.player)!=ce61.player or ce61.enemy_regroup_forecast_bonus(ce61_actor,Vector2i(4,4),ce61.player,ce61.player,{})!=0:failures.append("regroup forecast low evidence")
	checks+=1
	ce61_actor["adaptive_streak"]=2
	ce61_actor["prediction_retry"]=21
	if ce61.enemy_retreat_prediction(ce61_actor,ce61.player)!=ce61.player:failures.append("regroup forecast failed prediction cooldown")
	checks+=1
	ce61_actor.erase("prediction_retry")
	ce61.traps[Vector2i(6,5)]="snare"
	if ce61.enemy_retreat_prediction(ce61_actor,ce61.player)!=ce61.player:failures.append("regroup forecast blocked target")
	checks+=1
	ce61.traps.clear()
	ce61.charge_phase="vanish"
	if ce61.enemy_retreat_prediction(ce61_actor,ce61.player)!=ce61.player:failures.append("regroup forecast concealed target")
	checks+=1
	ce61.charge_phase=""
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or ce61_actor.pp_primary!=12 or not ce61.enemy_actions.is_empty():failures.append("regroup forecast planning purity")
	checks+=1
	print("KINDRIA_REGROUP_FORECAST checks=53")
	# A visible remaining attack covers one bearing of the observer's
	# predicted tile. Duplicate bearings must not stack with squad size.
	var ce62_peer:Dictionary={"uid":620,"pos":Vector2i(5,4),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	var ce62_peers:Array[Dictionary]=[ce62_peer]
	ce61.enemies.append(ce62_peer)
	var ce62_forecast:=Vector2i(6,5)
	var ce62_work:Dictionary={"forecast_checks":0}
	var ce62_mask:Dictionary=ce61.enemy_regroup_forecast_headings(ce61_actor,ce61.player,ce62_forecast,ce62_peers,ce62_work)
	if ce62_mask.size()!=1 or not ce62_mask.has(Vector2i(-1,-1)) or int(ce62_work.forecast_checks)!=1:failures.append("predictive squad witnessed diagonal coverage")
	checks+=1
	for ce62_d in Rules.DIR8:
		var ce62_heading:Dictionary={ce62_d:true}
		for ce62_candidate in Rules.DIR8:
			var ce62_expected:int=0 if ce62_candidate==ce62_d else 1
			if ce61.enemy_regroup_forecast_diversity(ce62_forecast+ce62_candidate,ce62_forecast,ce62_heading)!=ce62_expected:failures.append("predictive squad eight bearing diversity")
			checks+=1
	if ce61.enemy_regroup_forecast_diversity(ce62_forecast,ce62_forecast,ce62_mask)!=0 or ce61.enemy_regroup_forecast_diversity(Vector2i(4,5),ce62_forecast,{})!=0:failures.append("predictive squad neutral empty or occupied forecast")
	checks+=1
	for ce62_reason in range(6):
		ce62_peer.hp=0 if ce62_reason==0 else 30
		ce62_peer["sleep_turns"]=2 if ce62_reason==1 else 0
		ce62_peer["slow_turns"]=2 if ce62_reason==2 else 0
		ce62_peer["whiffer_turns"]=2 if ce62_reason==3 else 0
		if ce62_reason==4:ce61.enemy_phase_spent[620]=true
		if ce62_reason==5:ce62_peer.pos=Vector2i(9,7)
		if not ce61.enemy_regroup_forecast_headings(ce61_actor,ce61.player,ce62_forecast,ce62_peers).is_empty():failures.append("predictive squad unavailable peer")
		ce61.enemy_phase_spent.clear()
		checks+=1
	ce62_peer.pos=Vector2i(5,4);ce62_peer.hp=30;ce62_peer["sleep_turns"]=0;ce62_peer["slow_turns"]=0;ce62_peer["whiffer_turns"]=0
	ce62_peer["windup"]=true;ce62_peer["aim"]=Vector2i.DOWN
	if not ce61.enemy_regroup_forecast_headings(ce61_actor,ce61.player,ce62_forecast,ce62_peers).is_empty():failures.append("predictive squad committed aim cannot rotate")
	checks+=1
	ce62_peer["aim"]=Vector2i(1,1)
	if not ce61.enemy_regroup_forecast_headings(ce61_actor,ce61.player,ce62_forecast,ce62_peers).has(Vector2i(-1,-1)):failures.append("predictive squad committed diagonal aim")
	checks+=1
	ce62_peer["windup"]=false
	if not ce61.enemy_regroup_forecast_headings(ce61_actor,ce61.player,ce61.player,ce62_peers).is_empty():failures.append("predictive squad no forecast parity")
	checks+=1
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or ce61_actor.pp_primary!=12 or ce62_peer.pp_primary!=12 or not ce61.enemy_actions.is_empty():failures.append("predictive squad planning purity")
	checks+=1
	ce61.enemies.erase(ce62_peer)
	print("KINDRIA_PREDICTIVE_SQUAD checks=76")
	# Compare the fused masks to independent exhaustive scans under changing
	# occupancy, incapacitation, fixed windups, and direction modes.
	var ce63_peers:Array[Dictionary]=[]
	var ce63_positions:Array[Vector2i]=[Vector2i(4,5),Vector2i(3,5),Vector2i(4,4),Vector2i(5,4),Vector2i(5,3),Vector2i(4,6),Vector2i(5,6),Vector2i(3,6),Vector2i(6,4),Vector2i(2,4),Vector2i(2,5),Vector2i(3,3)]
	for ce63_i in range(ce63_positions.size()):
		var ce63_peer:Dictionary={"uid":630+ce63_i,"pos":ce63_positions[ce63_i],"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
		ce63_peers.append(ce63_peer);ce61.enemies.append(ce63_peer)
	var ce63_fast:Dictionary={"eligibility_checks":0,"coverage_checks":0,"forecast_checks":0,"score_checks":0,"score_hits":0,"visibility_checks":0,"visibility_reuses":0}
	var ce63_ref:Dictionary={"eligibility_checks":0,"coverage_checks":0,"forecast_checks":0,"score_checks":0,"score_hits":0,"visibility_checks":0,"visibility_reuses":0}
	var ce63_cases:int=0
	for ce63_legacy in [false,true]:
		ce61.ai_legacy_cardinal_replay=ce63_legacy
		for ce63_mask in range(8):
			for ce63_i in range(ce63_peers.size()):
				var ce63_peer:Dictionary=ce63_peers[ce63_i]
				ce63_peer["sleep_turns"]=2 if (ce63_i+ce63_mask)%7==0 else 0
				ce63_peer["whiffer_turns"]=2 if (ce63_i+ce63_mask)%5==0 else 0
				ce63_peer["windup"]=(ce63_i+ce63_mask)%4==0
				ce63_peer["aim"]=Rules.DIR8[(ce63_i+ce63_mask)%8]
				if (ce63_i+ce63_mask)%6==0:ce61.enemy_phase_spent[int(ce63_peer.uid)]=true
			for ce63_d in Rules.DIR8:
				var ce63_future:Vector2i=ce61.player+ce63_d
				var ce63_a:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce63_future,ce63_peers,true,ce63_fast)
				var ce63_b:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce63_future,ce63_peers,false,ce63_ref)
				if ce63_a!=ce63_b:failures.append("regroup fused coverage exact parity")
				ce63_cases+=1;checks+=1
			ce61.enemy_phase_spent.clear()
	ce61.ai_legacy_cardinal_replay=false
	if int(ce63_fast.eligibility_checks)>=int(ce63_ref.eligibility_checks) or int(ce63_fast.coverage_checks)+int(ce63_fast.forecast_checks)>int(ce63_ref.coverage_checks)+int(ce63_ref.forecast_checks):failures.append("regroup fused work reduction")
	checks+=1
	var ce63_no_future:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce61.player,ce63_peers)
	if not ce63_no_future.forecast.is_empty() or ce63_no_future.current!=ce61.enemy_regroup_attack_headings(ce61_actor,ce61.player,ce63_peers):failures.append("regroup fused no forecast parity")
	checks+=1
	ce61.charge_phase="vanish"
	var ce63_hidden:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce62_forecast,ce63_peers)
	if not ce63_hidden.current.is_empty() or not ce63_hidden.forecast.is_empty():failures.append("regroup fused hidden target")
	checks+=1
	ce61.charge_phase=""
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or ce61_actor.pp_primary!=12 or not ce61.enemy_actions.is_empty():failures.append("regroup fused planning purity")
	checks+=1
	for ce63_peer in ce63_peers:ce61.enemies.erase(ce63_peer)
	print("KINDRIA_FUSED_REGROUP cases=%d eligibility=%d/%d coverage=%d/%d"%[ce63_cases,int(ce63_fast.eligibility_checks),int(ce63_ref.eligibility_checks),int(ce63_fast.coverage_checks)+int(ce63_fast.forecast_checks),int(ce63_ref.coverage_checks)+int(ce63_ref.forecast_checks)])
	# A single visible ranged actor can cover both current and forecast tiles.
	# Cache attack utility only after geometry succeeds and never across calls.
	var ce64_peer:Dictionary={"uid":640,"pos":Vector2i(4,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	ce61.enemies.append(ce64_peer)
	var ce64_work:Dictionary={"score_checks":0,"score_hits":0}
	var ce64_ref:Dictionary={"score_checks":0}
	var ce64_cases:int=0
	for ce64_legacy in [false,true]:
		ce61.ai_legacy_cardinal_replay=ce64_legacy
		for ce64_state in range(8):
			ce64_peer["windup"]=ce64_state==1 or ce64_state==2
			ce64_peer["aim"]=Vector2i.LEFT if ce64_state==2 else Vector2i.RIGHT
			ce64_peer["pp_primary"]=0 if ce64_state==3 else 12
			ce64_peer["cooldown"]=2 if ce64_state==4 else 0
			ce64_peer["whiffer_turns"]=2 if ce64_state==5 else 0
			ce64_peer["slow_turns"]=2 if ce64_state==6 else 0
			ce61.shield_kind="protect" if ce64_state==7 else ""
			ce61.shield_turns=1 if ce64_state==7 else 0
			var ce64_memo:Dictionary={}
			for ce64_tile in [ce61.player,Vector2i(6,5),Vector2i(5,4),Vector2i(5,6)]:
				if ce61.enemy_push_attack_coverage(ce64_peer,ce64_tile,ce64_memo,ce64_work)!=ce61.enemy_push_attack_coverage(ce64_peer,ce64_tile,null,ce64_ref):failures.append("coverage score memo exact parity")
				ce64_cases+=1;checks+=1
	ce61.ai_legacy_cardinal_replay=false;ce61.shield_kind="";ce61.shield_turns=0
	if int(ce64_work.score_hits)<=0 or int(ce64_work.score_checks)>=int(ce64_ref.score_checks) or int(ce63_fast.score_checks)>int(ce63_ref.score_checks):failures.append("coverage score memo work reduction")
	checks+=1
	ce64_peer["windup"]=false;ce64_peer["pp_primary"]=12;ce64_peer["cooldown"]=0;ce64_peer["whiffer_turns"]=0;ce64_peer["slow_turns"]=0
	var ce64_before:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,Vector2i(6,5),[ce64_peer])
	ce64_peer["pp_primary"]=0
	var ce64_after:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,Vector2i(6,5),[ce64_peer])
	if ce64_before.forecast.is_empty() or not ce64_after.forecast.is_empty():failures.append("coverage score memo fresh after PP change")
	checks+=1
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or not ce61.enemy_actions.is_empty():failures.append("coverage score memo purity")
	checks+=1
	ce61.enemies.erase(ce64_peer)
	print("KINDRIA_COVERAGE_SCORE_REUSE cases=%d score=%d/%d hits=%d fused_score=%d/%d"%[ce64_cases,int(ce64_work.score_checks),int(ce64_ref.score_checks),int(ce64_work.score_hits),int(ce63_fast.score_checks),int(ce63_ref.score_checks)])
	# Verify exact mask parity under independent changes to the current
	# and projected sight lines. Never reuse contact for a forecast tile.
	var ce65_peer:Dictionary={"uid":650,"pos":Vector2i(4,5),"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	var ce65_peers:Array[Dictionary]=[ce65_peer]
	ce61.enemies.append(ce65_peer)
	var ce65_fast:Dictionary={"visibility_checks":0,"visibility_reuses":0}
	var ce65_ref:Dictionary={"visibility_checks":0}
	var ce65_cases:int=0
	var ce65_walls:Array[Vector2i]=[Vector2i(4,4),Vector2i(5,4),Vector2i(6,4),Vector2i(5,5),Vector2i(6,5),Vector2i(4,6),Vector2i(5,6)]
	for ce65_legacy in [false,true]:
		ce61.ai_legacy_cardinal_replay=ce65_legacy
		for ce65_mask in range(16):
			for ce65_i in range(ce65_walls.size()):
				if (ce65_mask & (1<<(ce65_i%4)))!=0:ce61.cells.erase(ce65_walls[ce65_i])
			for ce65_d in Rules.DIR8:
				var ce65_future:Vector2i=ce61.player+ce65_d
				var ce65_actual:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce65_future,ce65_peers,true,ce65_fast)
				var ce65_expected:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce65_future,ce65_peers,false,ce65_ref)
				if ce65_actual!=ce65_expected:failures.append("coverage verified current visibility exact parity")
				ce65_cases+=1;checks+=1
			for ce65_wall in ce65_walls:ce61.cells[ce65_wall]=true
	ce61.ai_legacy_cardinal_replay=false
	if int(ce65_fast.visibility_reuses)<=0 or int(ce65_fast.visibility_checks)>=int(ce65_ref.visibility_checks) or int(ce63_fast.visibility_checks)>=int(ce63_ref.visibility_checks):failures.append("coverage verified contact work reduction")
	checks+=1
	# Geometry for the forecast must remain independently valid even with
	# known current contact. A fresh scan must notice newly blocked terrain.
	var ce65_future:=Vector2i(6,5)
	var ce65_open:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce65_future,ce65_peers)
	ce61.cells.erase(ce65_future)
	var ce65_closed:Dictionary=ce61.enemy_regroup_coverage_masks(ce61_actor,ce61.player,ce65_future,ce65_peers)
	ce61.cells[ce65_future]=true
	if ce65_open.current.is_empty() or ce65_open.forecast.is_empty() or not ce65_closed.forecast.is_empty() or ce65_open.current!=ce65_closed.current:failures.append("coverage verified contact fresh geometry")
	checks+=1
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or ce65_peer.pp_primary!=12 or not ce61.enemy_actions.is_empty():failures.append("coverage verified contact purity")
	checks+=1
	ce61.enemies.erase(ce65_peer)
	print("KINDRIA_COVERAGE_VISIBILITY_REUSE cases=%d visibility=%d/%d reused=%d crowd=%d/%d"%[ce65_cases,int(ce65_fast.visibility_checks),int(ce65_ref.visibility_checks),int(ce65_fast.visibility_reuses),int(ce63_fast.visibility_checks),int(ce63_ref.visibility_checks)])
	# Identical valid and rejected tile claims may be deduplicated, but an
	# invalid claimant must never suppress a later valid claimant.
	var ce66_peers:Array[Dictionary]=[]
	var ce66_positions:Array[Vector2i]=[Vector2i(3,5),Vector2i(4,4),Vector2i(4,6),Vector2i(5,3),Vector2i(5,7),Vector2i(6,4)]
	var ce66_post:=Vector2i(4,5)
	for ce66_i in range(ce66_positions.size()):
		var ce66_peer:Dictionary={"uid":660+ce66_i,"pos":ce66_positions[ce66_i],"hp":30,"kind":1,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"pack_post":ce66_post,"pack_target":ce61.player,"pack_turn":ce61.turns}
		ce66_peers.append(ce66_peer);ce61.enemies.append(ce66_peer)
	var ce66_fast:Dictionary={"claim_hits":0,"claim_tile_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var ce66_ref:Dictionary={"claim_tile_checks":0,"occupancy_reads":0,"occupancy_scans":0}
	var ce66_cases:int=0
	for ce66_legacy in [false,true]:
		ce61.ai_legacy_cardinal_replay=ce66_legacy
		for ce66_mode in range(8):
			for ce66_peer in ce66_peers:
				ce66_peer["sleep_turns"]=2 if ce66_mode==1 and int(ce66_peer.uid)==660 else 0
				ce66_peer["slow_turns"]=2 if ce66_mode==2 and int(ce66_peer.uid)==660 else 0
				ce66_peer["pack_turn"]=ce61.turns-2 if ce66_mode==3 else ce61.turns
				ce66_peer["windup"]=ce66_mode==4
			if ce66_mode==5:ce61.traps[ce66_post]="snare"
			if ce66_mode==6:ce61.allies.append({"uid":669,"pos":ce66_post,"hp":20})
			if ce66_mode==7:ce61.cells.erase(ce66_post)
			var ce66_actual:Dictionary=ce61.enemy_pack_reserved_posts(ce61_actor,ce61.player,ce61.navigation_occupancy(false),true,ce66_fast)
			var ce66_expected:Dictionary=ce61.enemy_pack_reserved_posts(ce61_actor,ce61.player,null,false,ce66_ref)
			if ce66_actual!=ce66_expected or (ce66_mode<3 and not ce66_actual.has(ce66_post)) or (ce66_mode>=3 and not ce66_actual.is_empty()):failures.append("shared claim exact parity")
			ce66_cases+=1;checks+=1
			ce61.traps.clear();ce61.allies.clear();ce61.cells[ce66_post]=true
	ce61.ai_legacy_cardinal_replay=false
	if int(ce66_fast.claim_hits)<=0 or int(ce66_fast.claim_tile_checks)>=int(ce66_ref.claim_tile_checks) or int(ce66_fast.occupancy_scans)!=0 or int(ce66_ref.occupancy_scans)<=0:failures.append("shared claim work reduction")
	checks+=1
	for ce66_peer in ce66_peers:
		ce66_peer["pack_turn"]=ce61.turns;ce66_peer["windup"]=false
	ce61.allies.append({"uid":669,"pos":ce66_post,"hp":0})
	if not ce61.enemy_pack_reserved_posts(ce61_actor,ce61.player,ce61.navigation_occupancy(false)).has(ce66_post):failures.append("shared claim dead ally not occupied")
	checks+=1
	ce61.allies[0].hp=20
	if ce61.enemy_pack_reserved_posts(ce61_actor,ce61.player,ce61.navigation_occupancy(false)).has(ce66_post):failures.append("shared claim fresh occupancy")
	checks+=1
	ce61.allies.clear()
	if ce61.rng.state!=ce61_rng or ce61_actor.pos!=Vector2i(3,4) or not ce61.enemy_actions.is_empty():failures.append("shared claim planning purity")
	checks+=1
	for ce66_peer in ce66_peers:ce61.enemies.erase(ce66_peer)
	print("KINDRIA_SHARED_RESERVATION cases=%d tile=%d/%d hits=%d occupancy_scans=%d/%d"%[ce66_cases,int(ce66_fast.claim_tile_checks),int(ce66_ref.claim_tile_checks),int(ce66_fast.claim_hits),int(ce66_fast.occupancy_scans),int(ce66_ref.occupancy_scans)])
	# Compare the bounded flanking search with the same exhaustive FIFO
	# reference, including blocked diagonal edges and congested approaches.
	var ce67=Rules.new()
	for ce67_y in range(1,12):
		for ce67_x in range(1,12):ce67.cells[Vector2i(ce67_x,ce67_y)]=true
	ce67.player=Vector2i(6,6);ce67.hp=100;ce67.max_hp=100;ce67.stairs=Vector2i(11,11);ce67.relic=Vector2i(11,10)
	var ce67_actor:Dictionary={"uid":670,"pos":Vector2i(3,6),"hp":30,"kind":1,"species":"mossmite","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	var ce67_peer:Dictionary={"uid":671,"pos":Vector2i(5,6),"hp":30,"kind":1,"species":"mossmite","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	ce67.enemies.append(ce67_actor);ce67.enemies.append(ce67_peer)
	var ce67_fast:Dictionary={"route_nodes":0,"route_tile_checks":0,"route_pruned":0}
	var ce67_ref:Dictionary={"route_nodes":0,"route_tile_checks":0}
	var ce67_cases:int=0
	var ce67_rng:int=ce67.rng.state
	var ce67_obstacles:Array[Vector2i]=[Vector2i(4,5),Vector2i(4,6),Vector2i(4,7),Vector2i(5,5)]
	for ce67_legacy in [false,true]:
		ce67.ai_legacy_cardinal_replay=ce67_legacy
		for ce67_d in Rules.DIR8:
			ce67_actor.pos=ce67.player+ce67_d*2
			ce67_peer.pos=ce67.player+Vector2i.LEFT
			for ce67_mask in range(16):
				for ce67_i in range(ce67_obstacles.size()):
					if (ce67_mask & (1<<ce67_i))!=0:
						if ce67_i%2==0:ce67.cells.erase(ce67_obstacles[ce67_i])
						else:ce67.traps[ce67_obstacles[ce67_i]]="snare"
				var ce67_actual:Dictionary=ce67.enemy_pack_intercept_plan(ce67_actor,ce67.player,true,ce67_fast,true)
				var ce67_expected:Dictionary=ce67.enemy_pack_intercept_plan(ce67_actor,ce67.player,true,ce67_ref,false)
				if ce67_actual!=ce67_expected:failures.append("bounded flank route exact parity")
				ce67_cases+=1;checks+=1
				for ce67_obstacle in ce67_obstacles:ce67.cells[ce67_obstacle]=true
				ce67.traps.clear()
	ce67.ai_legacy_cardinal_replay=false
	if int(ce67_fast.route_pruned)<=0 or int(ce67_fast.route_nodes)>=int(ce67_ref.route_nodes) or int(ce67_fast.route_tile_checks)>=int(ce67_ref.route_tile_checks):failures.append("bounded flank route work reduction")
	checks+=1
	ce67_actor.pos=Vector2i(3,6)
	var ce67_open:Dictionary=ce67.enemy_pack_intercept_plan(ce67_actor,ce67.player)
	if ce67_open.is_empty() or not ce67.step_clear(ce67_actor.pos,ce67_open.get("step",ce67_actor.pos)-ce67_actor.pos) or not ce67.enemy_melee_adjacent(ce67_open.get("post",ce67_actor.pos),ce67.player):failures.append("bounded flank route legal opening")
	checks+=1
	if ce67.rng.state!=ce67_rng or ce67_actor.pos!=Vector2i(3,6) or ce67_actor.pp_primary!=12 or not ce67.enemy_actions.is_empty():failures.append("bounded flank route purity")
	checks+=1
	print("KINDRIA_BOUNDED_FLANK cases=%d nodes=%d/%d tiles=%d/%d pruned=%d"%[ce67_cases,int(ce67_fast.route_nodes),int(ce67_ref.route_nodes),int(ce67_fast.route_tile_checks),int(ce67_ref.route_tile_checks),int(ce67_fast.route_pruned)])
	# Support scoring must use current visible allies, not stale positions or HP.
	var ce68_fast:Dictionary={"flank_support_checks":0}
	var ce68_ref:Dictionary={"flank_support_checks":0}
	var ce68_cases:int=0
	var ce68_ally:Dictionary={"uid":680,"pos":Vector2i(6,4),"hp":20}
	var ce68_other:Dictionary={"uid":681,"pos":Vector2i(8,7),"hp":20}
	ce67.allies.append(ce68_ally);ce67.allies.append(ce68_other)
	for ce68_legacy in [false,true]:
		ce67.ai_legacy_cardinal_replay=ce68_legacy
		for ce68_d in Rules.DIR8:
			ce67_actor.pos=ce67.player+ce68_d*2
			for ce68_mode in range(5):
				ce68_ally.hp=0 if ce68_mode==1 else 20
				ce68_ally.pos=Vector2i(6,3) if ce68_mode==2 else Vector2i(6,4)
				ce68_other.pos=Vector2i(10,10) if ce68_mode==3 else Vector2i(8,7)
				if ce68_mode==4:ce67.cells.erase(Vector2i(6,5))
				var ce68_actual:Dictionary=ce67.enemy_pack_intercept_plan(ce67_actor,ce67.player,true,ce68_fast,true,true)
				var ce68_expected:Dictionary=ce67.enemy_pack_intercept_plan(ce67_actor,ce67.player,true,ce68_ref,true,false)
				if ce68_actual!=ce68_expected:failures.append("flank support snapshot exact parity")
				ce68_cases+=1;checks+=1
				ce67.cells[Vector2i(6,5)]=true
	if int(ce68_fast.flank_support_checks)<=0 or int(ce68_fast.flank_support_checks)>=int(ce68_ref.flank_support_checks):failures.append("flank support snapshot work reduction")
	checks+=1
	if ce67.rng.state!=ce67_rng or ce67_actor.pp_primary!=12 or not ce67.enemy_actions.is_empty() or ce68_ally.hp!=20 or ce68_ally.pos!=Vector2i(6,4):failures.append("flank support snapshot purity")
	checks+=1
	ce67.allies.clear();ce67.ai_legacy_cardinal_replay=false;ce67_actor.pos=Vector2i(3,6)
	print("KINDRIA_FLANK_SUPPORT cases=%d checks=%d/%d"%[ce68_cases,int(ce68_fast.flank_support_checks),int(ce68_ref.flank_support_checks)])
	# A diagonal firing post must be available even when all cardinal posts
	# are hazardous, but a blocked corner must invalidate that specific step.
	var diagonal_post_fixture=Rules.new()
	for diag_y in range(1,8):
		for diag_x in range(1,8):diagonal_post_fixture.cells[Vector2i(diag_x,diag_y)]=true
	diagonal_post_fixture.player=Vector2i(5,4)
	diagonal_post_fixture.hp=30;diagonal_post_fixture.max_hp=30
	diagonal_post_fixture.stairs=Vector2i(7,7)
	diagonal_post_fixture.relic=Vector2i(7,6)
	var diagonal_post_actor:Dictionary={"uid":980,"pos":Vector2i(3,3),"hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0}
	diagonal_post_fixture.enemies.append(diagonal_post_actor)
	for diag_dir in Rules.DIR8:
		if diag_dir!=Vector2i(1,1):diagonal_post_fixture.traps[diagonal_post_actor.pos+diag_dir]="snare"
	var diag_post:Vector2i=diagonal_post_fixture.enemy_tactical_step(diagonal_post_actor,diagonal_post_fixture.player,"line",2)
	if diag_post!=Vector2i(4,4):failures.append("tactical diagonal firing post")
	checks+=1
	var diag_plan:Dictionary=diagonal_post_fixture.enemy_decision_position_plan(diagonal_post_actor,diagonal_post_fixture.player)
	if diag_plan.get("step",Vector2i.ZERO)!=Vector2i(4,4):failures.append("decision diagonal firing post "+str(diag_plan))
	checks+=1
	diagonal_post_fixture.cells.erase(Vector2i(4,3))
	if diagonal_post_fixture.enemy_tactical_step(diagonal_post_actor,diagonal_post_fixture.player,"line",2)==Vector2i(4,4) or diagonal_post_fixture.enemy_decision_position_plan(diagonal_post_actor,diagonal_post_fixture.player).get("step",Vector2i.ZERO)==Vector2i(4,4):failures.append("diagonal firing post blocked corner")
	checks+=1
	if diagonal_post_actor.pos!=Vector2i(3,3) or diagonal_post_actor.pp_primary!=12 or not diagonal_post_fixture.enemy_actions.is_empty():failures.append("diagonal post planning purity")
	checks+=1
	print("KINDRIA_DIAGONAL_POSTS checks=4")
	var diagonal_retreat=Rules.new()
	for retreat_y in range(1,8):
		for retreat_x in range(1,8):diagonal_retreat.cells[Vector2i(retreat_x,retreat_y)]=true
	diagonal_retreat.player=Vector2i(5,4)
	diagonal_retreat.hp=100
	diagonal_retreat.stairs=Vector2i(7,7)
	diagonal_retreat.relic=Vector2i(7,6)
	var retreat_actor:Dictionary={"uid":981,"pos":Vector2i(4,4),"hp":5,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12}
	diagonal_retreat.enemies.append(retreat_actor)
	for retreat_dir in Rules.DIR8:
		if retreat_dir!=Vector2i(-1,-1):diagonal_retreat.traps[retreat_actor.pos+retreat_dir]="snare"
	if diagonal_retreat.enemy_retreat_step(retreat_actor,diagonal_retreat.player)!=Vector2i(3,3):failures.append("retreat safe diagonal escape")
	checks+=1
	diagonal_retreat.cells.erase(Vector2i(3,4))
	if diagonal_retreat.enemy_retreat_step(retreat_actor,diagonal_retreat.player)!=retreat_actor.pos:failures.append("retreat diagonal blocked corner")
	checks+=1
	print("KINDRIA_DIAGONAL_RETREAT checks=2")
	# A diagonal must win on merit even when a legal cardinal escape exists.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ed:Vector2i=diag
		var ev8=Rules.new()
		for yy in range(1,11):
			for xx in range(1,11):ev8.cells[Vector2i(xx,yy)]=true
		var evorigin:=Vector2i(5,5)
		var evcard:Vector2i=evorigin+Vector2i(ed.x,0)
		var evdiag:Vector2i=evorigin+ed
		ev8.player=evorigin-Vector2i(ed.x,0);ev8.stairs=Vector2i(10,10);ev8.relic=Vector2i(10,9);ev8.hp=100;ev8.max_hp=100;ev8.turns=20
		var evactor:Dictionary={"uid":810,"pos":evorigin,"hp":5,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"incoming_turn":20,"incoming_damage":14}
		ev8.enemies.append(evactor)
		for eo in [Vector2i(2*ed.x,0),Vector2i(2*ed.x,-ed.y),Vector2i(ed.x,-ed.y),Vector2i(0,-ed.y)]:ev8.traps[evorigin+eo]="snare"
		var evrng:int=ev8.rng.state
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evdiag:failures.append("octant retreat best diagonal "+str(ed))
		checks+=1
		if ev8.enemy_risk_step(evactor,ev8.player)!=evdiag:failures.append("octant risk best diagonal "+str(ed))
		checks+=1
		if evactor.pos!=evorigin or evactor.hp!=5 or evactor.pp_primary!=0 or ev8.rng.state!=evrng or not ev8.enemy_actions.is_empty():failures.append("octant evasion pure evaluation "+str(ed))
		checks+=1
		ev8.player_traps[evdiag]="snare"
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evcard or ev8.enemy_risk_step(evactor,ev8.player)!=evcard:failures.append("octant evasion safe cardinal fallback "+str(ed))
		ev8.player_traps.clear()
		checks+=1
		var evcorner:Vector2i=evorigin+Vector2i(0,ed.y)
		ev8.cells.erase(evcorner)
		if ev8.enemy_retreat_step(evactor,ev8.player)==evdiag or ev8.enemy_risk_step(evactor,ev8.player)==evdiag:failures.append("octant evasion rejects blocked corner "+str(ed))
		ev8.cells[evcorner]=true
		checks+=1
		ev8.charge_phase="vanish"
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evorigin or ev8.enemy_risk_step(evactor,ev8.player)!=evorigin:failures.append("octant evasion hidden target "+str(ed))
		ev8.charge_phase=""
		checks+=1
		evactor["windup"]=true
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evorigin or ev8.enemy_risk_step(evactor,ev8.player)!=evorigin:failures.append("octant evasion preserves windup "+str(ed))
		evactor.erase("windup")
		checks+=1
		evactor["retreat_steps"]=2
		evactor["risk_move_turn"]=20
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evorigin or ev8.enemy_risk_step(evactor,ev8.player)!=evorigin:failures.append("octant evasion bounded retries "+str(ed))
		evactor.erase("retreat_steps");evactor.erase("risk_move_turn")
		checks+=1
		ev8.traps[evcard]="snare";ev8.traps[evdiag]="snare"
		if ev8.enemy_retreat_step(evactor,ev8.player)!=evorigin or ev8.enemy_risk_step(evactor,ev8.player)!=evorigin:failures.append("octant evasion no false adjacent escape "+str(ed))
		checks+=1
	print("KINDRIA_OCTANT_EVASION checks=36")
	var formation_fixture=Rules.new()
	for y in range(1,8):
		for x in range(1,8):formation_fixture.cells[Vector2i(x,y)]=true
	formation_fixture.player=Vector2i(4,4)
	var formation_actor:Dictionary={"uid":0,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"rootgnawer","ecology_search_enabled":true,"personality_enabled":true}
	var formation_peer:Dictionary={"uid":1,"pos":Vector2i(4,3),"hp":30,"kind":0,"species":"leafwisp","ecology_search_enabled":true,"personality_enabled":true}
	formation_fixture.enemies.append(formation_actor);formation_fixture.enemies.append(formation_peer)
	formation_fixture.allies.append({"uid":10,"pos":Vector2i(4,5),"hp":20})
	formation_fixture.allies.append({"uid":11,"pos":Vector2i(3,5),"hp":20})
	if formation_fixture.enemy_formation_support_count(formation_actor,formation_fixture.player)!=2:failures.append("formation visible support")
	checks+=1
	if formation_fixture.enemy_formation_separation_bonus(formation_actor,formation_fixture.player,Vector2i(7,4))!=4:failures.append("formation separating two allies")
	checks+=1
	if formation_fixture.enemy_formation_separation_bonus(formation_actor,Vector2i(7,4),formation_fixture.player)!=-4:failures.append("formation avoid restoring support")
	checks+=1
	if formation_fixture.enemy_formation_separation_bonus(formation_actor,formation_fixture.player,formation_fixture.player)!=0:failures.append("formation no displacement")
	checks+=1
	formation_fixture.allies[0].hp=0
	if formation_fixture.enemy_formation_support_count(formation_actor,formation_fixture.player)!=1:failures.append("formation defeated ally excluded")
	checks+=1
	formation_fixture.allies.clear()
	if formation_fixture.enemy_formation_post_bonus(formation_actor,Vector2i(4,5),formation_fixture.player)<=formation_fixture.enemy_formation_post_bonus(formation_actor,Vector2i(5,4),formation_fixture.player):failures.append("formation opposite flank priority")
	checks+=1
	formation_actor.personality_enabled=false
	if formation_fixture.enemy_formation_post_bonus(formation_actor,Vector2i(4,5),formation_fixture.player)!=0:failures.append("formation personality gate")
	formation_actor.personality_enabled=true
	checks+=1
	formation_fixture.allies.append({"uid":12,"pos":Vector2i(4,5),"hp":20})
	if formation_fixture.enemy_formation_post_bonus(formation_actor,Vector2i(5,4),formation_fixture.player)!=2:failures.append("formation supported target no isolation bonus")
	checks+=1
	# An announced ray can cross an adjacent flanking post without the
	# shooter having line of sight to the current player.
	formation_fixture.allies.clear()
	formation_fixture.player=Vector2i(5,2)
	formation_actor.pos=Vector2i(3,1);formation_peer.pos=Vector2i(4,1)
	formation_peer["windup"]=true;formation_peer["aim"]=Vector2i.RIGHT;formation_peer["pp_primary"]=12
	formation_fixture.cells.erase(Vector2i(4,2))
	var occluded_flank:=Vector2i(5,1)
	if formation_fixture.enemy_line_of_sight(formation_peer.pos,formation_fixture.player) or not formation_fixture.enemy_relief_blocks_lane(formation_peer,occluded_flank,formation_fixture.player) or formation_fixture.enemy_formation_post_bonus(formation_actor,occluded_flank,formation_fixture.player)!=-12:failures.append("formation avoids occluded announced ray")
	checks+=1
	formation_peer.erase("windup");formation_peer.erase("aim")
	if formation_fixture.enemy_formation_post_bonus(formation_actor,occluded_flank,formation_fixture.player)!=2:failures.append("formation releases cancelled occluded ray without phantom support")
	checks+=1
	print("KINDRIA_FORMATION_BREAKING checks=10")
	# Risk counts visible healthy support and actual recent damage, not hidden actors.
	var risk_fixture=Rules.new()
	risk_fixture.ai_legacy_cardinal_replay=true # Historical cardinal retreat scoring.
	for y in range(1,9):
		for x in range(1,9):risk_fixture.cells[Vector2i(x,y)]=true
	risk_fixture.player=Vector2i(4,3);risk_fixture.stairs=Vector2i(8,8);risk_fixture.relic=Vector2i(8,7)
	risk_fixture.hp=30;risk_fixture.max_hp=30;risk_fixture.turns=20
	var risk_actor:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":12,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":12,"pp_secondary":0,"incoming_turn":20,"incoming_damage":14}
	risk_fixture.enemies.append(risk_actor)
	var risk_report:Dictionary=risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player)
	if int(risk_report.get("risk",0))!=5 or int(risk_report.get("friendly",0))!=1 or int(risk_report.get("hostile",0))!=1:failures.append("risk recent lethal threat")
	checks+=1
	risk_fixture.traps[Vector2i(3,2)]="snare";risk_fixture.traps[Vector2i(3,4)]="snare"
	if risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=Vector2i(2,3) or risk_actor.pos!=Vector2i(3,3) or risk_actor.pp_primary!=12:failures.append("risk safe withdrawal and purity")
	checks+=1
	var risk_backup:Dictionary={"uid":1,"pos":Vector2i(4,5),"hp":30,"max_hp":30,"kind":1,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
	risk_fixture.enemies.append(risk_backup)
	if int(risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player).risk)!=3 or risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=risk_actor.pos:failures.append("risk visible ready reinforcement")
	checks+=1
	risk_backup["sleep_turns"]=2
	if int(risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player).friendly)!=1:failures.append("risk sleeping reinforcement excluded")
	risk_backup.erase("sleep_turns")
	checks+=1
	risk_fixture.allies.append({"uid":1000,"pos":Vector2i(4,2),"hp":20})
	if int(risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player).hostile)!=2 or int(risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player).risk)!=4:failures.append("risk visible hostile numbers")
	risk_fixture.allies.clear()
	checks+=1
	risk_fixture.enemies.pop_back()
	risk_actor["risk_move_turn"]=19
	if risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=risk_actor.pos:failures.append("risk bounded retry")
	risk_actor.erase("risk_move_turn")
	checks+=1
	risk_actor.species="rootgnawer"
	if risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=risk_actor.pos:failures.append("risk aggressive personality")
	risk_actor.species="leafwisp"
	checks+=1
	risk_fixture.hp=1;risk_actor["stages"]={"accuracy":10}
	if not risk_fixture.enemy_risk_has_finisher(risk_actor) or risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=risk_actor.pos:failures.append("risk immediate finisher outweighs retreat")
	risk_fixture.hp=30
	checks+=1
	risk_fixture.turns=24
	if int(risk_fixture.enemy_risk_snapshot(risk_actor,risk_fixture.player).recent)!=0 or risk_fixture.enemy_risk_step(risk_actor,risk_fixture.player)!=risk_actor.pos:failures.append("risk old damage expires")
	checks+=1
	risk_fixture.turns=20
	risk_fixture.enemy_turn_actions()
	if risk_actor.pos!=Vector2i(2,3) or int(risk_actor.get("risk_move_turn",-1))!=21 or risk_actor.pp_primary!=12 or risk_fixture.enemy_actions.size()!=1:failures.append("risk actual single movement")
	checks+=1
	print("KINDRIA_ENEMY_RISK_ASSESSMENT checks=10")
	# Reinforcement holds spend one ordinary turn, with no forced pursuit.
	var reinforcement=Rules.new()
	reinforcement.ai_legacy_cardinal_replay=true # Archived cardinal reinforcement and lure.
	for y in range(1,9):
		for x in range(1,9):reinforcement.cells[Vector2i(x,y)]=true
	reinforcement.player=Vector2i(5,3);reinforcement.stairs=Vector2i(8,8);reinforcement.relic=Vector2i(8,7);reinforcement.turns=20
	reinforcement.hp=30;reinforcement.max_hp=30
	var waiting_actor:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"cooldown":2}
	var arriving_actor:Dictionary={"uid":1,"pos":Vector2i(4,4),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	reinforcement.enemies.append(waiting_actor);reinforcement.enemies.append(arriving_actor)
	if not reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player) or waiting_actor.has("reinforcement_turn"):failures.append("reinforcement eligible pure hold")
	checks+=1
	arriving_actor["sleep_turns"]=2
	if reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player):failures.append("reinforcement incapacitated partner")
	arriving_actor.erase("sleep_turns")
	checks+=1
	reinforcement.enemies.reverse()
	if reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player):failures.append("reinforcement already acted partner")
	reinforcement.enemies.reverse()
	checks+=1
	reinforcement.traps[Vector2i(4,3)]="snare";reinforcement.traps[Vector2i(5,4)]="snare"
	if reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player):failures.append("reinforcement unsafe approach")
	reinforcement.traps.clear()
	checks+=1
	reinforcement.enemy_turn_actions()
	var waiting_actions:int=0
	for action in reinforcement.enemy_actions:
		if int(action.get("uid",-1))==0:waiting_actions+=1
	if waiting_actions!=0 or waiting_actor.pos!=Vector2i(2,3) or int(waiting_actor.get("reinforcement_turn",-1))!=21 or int(waiting_actor.cooldown)!=1:failures.append("reinforcement actual spent hold")
	checks+=1
	arriving_actor.pos=Vector2i(4,4)
	if reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player):failures.append("reinforcement no indefinite holding")
	reinforcement.turns=26
	if not reinforcement.enemy_reinforcement_wait(waiting_actor,reinforcement.player):failures.append("reinforcement retry expires")
	checks+=1
	waiting_actor.pos=Vector2i(3,3);waiting_actor.hp=12;waiting_actor["incoming_turn"]=26;waiting_actor["incoming_damage"]=10
	arriving_actor.pos=Vector2i(4,5);arriving_actor.species="leafwisp";arriving_actor.pp_primary=12
	if reinforcement.enemy_lure_step(waiting_actor,reinforcement.player)!=Vector2i(3,4) or reinforcement.player!=Vector2i(5,3):failures.append("reinforcement lure toward real firing lane")
	checks+=1
	arriving_actor.pp_primary=0
	if reinforcement.enemy_lure_step(waiting_actor,reinforcement.player)!=waiting_actor.pos:failures.append("reinforcement no unlearned followup")
	arriving_actor.pp_primary=12
	checks+=1
	reinforcement.traps[Vector2i(3,4)]="snare"
	if reinforcement.enemy_lure_step(waiting_actor,reinforcement.player)!=waiting_actor.pos:failures.append("reinforcement lure avoids hazard")
	reinforcement.traps.clear()
	checks+=1
	reinforcement.enemy_turn_actions()
	var lure_actions:int=0
	for action in reinforcement.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":lure_actions+=1
	if lure_actions!=1 or waiting_actor.pos!=Vector2i(3,4) or int(waiting_actor.get("lure_turn",-1))!=27 or reinforcement.player!=Vector2i(5,3):failures.append("reinforcement actual lure no forced movement")
	checks+=1
	print("KINDRIA_REINFORCEMENT_AMBUSH checks=10")
	# Four reflected formations: diagonal reinforcement and actual firing support.
	for diag in [Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ld:Vector2i=diag
		var rw8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):rw8.cells[Vector2i(xx,yy)]=true
		rw8.player=Vector2i(6,6);rw8.stairs=Vector2i(11,11);rw8.relic=Vector2i(11,10);rw8.turns=20;rw8.hp=100;rw8.max_hp=100
		var rwait:Dictionary={"uid":870,"pos":rw8.player+Vector2i(3*ld.x,0),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"cooldown":2}
		var rpeer:Dictionary={"uid":871,"pos":rw8.player+ld*2,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		rw8.enemies.append(rwait);rw8.enemies.append(rpeer)
		var rwpost:Vector2i=rw8.player+ld
		if not rw8.enemy_reinforcement_wait(rwait,rw8.player) or rwait.has("reinforcement_turn"):failures.append("octant reinforcement diagonal approach "+str(ld))
		checks+=1
		rw8.player_traps[rwpost]="snare"
		if rw8.enemy_reinforcement_wait(rwait,rw8.player):failures.append("octant reinforcement trap veto "+str(ld))
		rw8.player_traps.clear()
		checks+=1
		var rwcorner:Vector2i=rpeer.pos-Vector2i(ld.x,0)
		rw8.cells.erase(rwcorner)
		if rw8.enemy_reinforcement_wait(rwait,rw8.player):failures.append("octant reinforcement strict corner "+str(ld))
		rw8.cells[rwcorner]=true
		checks+=1
		rw8.enemy_phase_spent[871]=true
		if rw8.enemy_reinforcement_wait(rwait,rw8.player):failures.append("octant reinforcement spent peer "+str(ld))
		rw8.enemy_phase_spent.clear()
		checks+=1
		rw8.enemy_turn_actions()
		if int(rwait.get("reinforcement_turn",-1))!=21 or rwait.pos!=rw8.player+Vector2i(3*ld.x,0) or int(rwait.cooldown)!=1:failures.append("octant reinforcement real spent hold "+str(ld))
		checks+=1
		var lu8=Rules.new()
		for yy in range(1,12):
			for xx in range(1,12):lu8.cells[Vector2i(xx,yy)]=true
		lu8.player=Vector2i(6,6);lu8.stairs=Vector2i(11,11);lu8.relic=Vector2i(11,10);lu8.turns=20;lu8.hp=100;lu8.max_hp=100
		var luorigin:Vector2i=lu8.player+Vector2i(2*ld.x,0)
		var ludest:Vector2i=luorigin+ld
		var luactor:Dictionary={"uid":872,"pos":luorigin,"hp":12,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"incoming_turn":20,"incoming_damage":10}
		var lusupport:Dictionary={"uid":873,"pos":lu8.player+Vector2i(ld.x,3*ld.y),"hp":30,"max_hp":30,"kind":0,"species":"leafwisp","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":12,"pp_secondary":0}
		lu8.enemies.append(luactor);lu8.enemies.append(lusupport)
		lu8.player_traps[luorigin+Vector2i(ld.x,0)]="snare";lu8.player_traps[luorigin+Vector2i(ld.x,-ld.y)]="snare"
		var lu_rng:int=lu8.rng.state
		if lu8.enemy_lure_step(luactor,lu8.player)!=ludest or luactor.pos!=luorigin or lu8.rng.state!=lu_rng or not lu8.enemy_actions.is_empty():failures.append("octant lure diagonal safe support "+str(ld))
		checks+=1
		lusupport.pp_primary=0
		if lu8.enemy_lure_step(luactor,lu8.player)!=luorigin:failures.append("octant lure no executable support "+str(ld))
		lusupport.pp_primary=12
		checks+=1
		lu8.player_traps[ludest]="snare"
		if lu8.enemy_lure_step(luactor,lu8.player)!=luorigin:failures.append("octant lure trap veto "+str(ld))
		lu8.player_traps.erase(ludest)
		checks+=1
		lu8.enemy_turn_actions()
		if luactor.pos!=ludest or int(luactor.get("lure_turn",-1))!=21 or lu8.player!=Vector2i(6,6) or luactor.pp_primary!=0:failures.append("octant lure actual no forced pursuit "+str(ld))
		checks+=1
	print("KINDRIA_OCTANT_REINFORCEMENT checks=36")
	# Terrain is classified from real floor geometry, not cosmetic biome.
	var environment_fixture=Rules.new()
	for y in range(2,6):
		for x in range(4,8):environment_fixture.cells[Vector2i(x,y)]=true
	for x in range(1,4):environment_fixture.cells[Vector2i(x,3)]=true
	environment_fixture.cells[Vector2i(1,4)]=true
	environment_fixture.rooms.append(Rect2i(4,2,4,4))
	environment_fixture.player=Vector2i(6,3);environment_fixture.stairs=Vector2i(7,5);environment_fixture.relic=Vector2i(7,4)
	environment_fixture.turns=20;environment_fixture.hp=30;environment_fixture.max_hp=30
	if environment_fixture.enemy_terrain_kind(Vector2i(3,3))!="corridor" or environment_fixture.enemy_terrain_kind(Vector2i(4,3))!="doorway" or environment_fixture.enemy_terrain_kind(Vector2i(1,3))!="corner" or environment_fixture.enemy_terrain_kind(Vector2i(1,4))!="dead_end" or environment_fixture.enemy_terrain_kind(Vector2i(5,3))!="open" or environment_fixture.enemy_terrain_kind(Vector2i(2,2))!="wall":failures.append("environment six terrain classes")
	checks+=1
	var terrain_guard:Dictionary={"uid":0,"pos":Vector2i(3,3),"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0}
	var terrain_front:Dictionary={"uid":1,"pos":Vector2i(6,4),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
	environment_fixture.enemies.append(terrain_guard);environment_fixture.enemies.append(terrain_front)
	if environment_fixture.enemy_environment_guard_step(terrain_guard,environment_fixture.player)!=Vector2i(4,3) or terrain_guard.pos!=Vector2i(3,3) or terrain_guard.has("environment_guard_turn"):failures.append("environment pure doorway guard")
	checks+=1
	terrain_front.hp=10
	if environment_fixture.enemy_environment_guard_step(terrain_guard,environment_fixture.player)!=terrain_guard.pos:failures.append("environment no unsupported choke")
	terrain_front.hp=30
	checks+=1
	environment_fixture.traps[Vector2i(4,3)]="snare"
	if environment_fixture.enemy_environment_guard_step(terrain_guard,environment_fixture.player)!=terrain_guard.pos:failures.append("environment unsafe gate")
	environment_fixture.traps.clear()
	checks+=1
	terrain_guard["environment_guard_turn"]=19
	if environment_fixture.enemy_environment_guard_step(terrain_guard,environment_fixture.player)!=terrain_guard.pos:failures.append("environment guard retry")
	terrain_guard.erase("environment_guard_turn")
	checks+=1
	terrain_guard["stuck_turns"]=2
	if environment_fixture.enemy_environment_guard_step(terrain_guard,environment_fixture.player)!=terrain_guard.pos:failures.append("environment rooted guard")
	terrain_guard.erase("stuck_turns")
	checks+=1
	if environment_fixture.enemy_terrain_position_bonus(terrain_guard,Vector2i(5,4),environment_fixture.player)<=environment_fixture.enemy_terrain_position_bonus(terrain_guard,Vector2i(2,3),environment_fixture.player):failures.append("environment ranged prefers lateral space")
	checks+=1
	terrain_guard.pos=Vector2i(5,4);terrain_front.pos=Vector2i(4,3);terrain_front.species="leafwisp";terrain_front.pp_primary=12
	var obstructing_score:int=environment_fixture.enemy_terrain_position_bonus(terrain_guard,Vector2i(5,3),environment_fixture.player)
	terrain_front.pp_primary=0
	if environment_fixture.enemy_terrain_position_bonus(terrain_guard,Vector2i(5,3),environment_fixture.player)-obstructing_score!=12:failures.append("environment real friendly ray penalty")
	checks+=1
	terrain_guard.personality_enabled=false
	if environment_fixture.enemy_terrain_position_bonus(terrain_guard,Vector2i(5,3),environment_fixture.player)!=0:failures.append("environment legacy behavior preserved")
	terrain_guard.personality_enabled=true
	checks+=1
	terrain_guard.pos=Vector2i(3,3);terrain_front.pos=Vector2i(6,4);terrain_front.species="rootgnawer"
	environment_fixture.enemy_turn_actions()
	var environmental_moves:int=0
	for action in environment_fixture.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":environmental_moves+=1
	if environmental_moves!=1 or terrain_guard.pos!=Vector2i(4,3) or int(terrain_guard.get("environment_guard_turn",-1))!=21 or terrain_guard.pp_primary!=0:failures.append("environment actual doorway movement")
	checks+=1
	print("KINDRIA_ENVIRONMENTAL_INTELLIGENCE checks=10")
	# A doorway is still a cardinal terrain feature, but a defender can
	# approach it diagonally and recognize an actual diagonal frontline.
	var ce77_cases:int=0
	for ce77_axis in Rules.DIR:
		var ce77=Rules.new()
		var ce77_side:=Vector2i(-ce77_axis.y,ce77_axis.x)
		var ce77_gate:=Vector2i(7,7)
		var ce77_min:=Vector2i(99,99)
		var ce77_max:=Vector2i(-99,-99)
		for ce77_y in range(4):
			for ce77_x in range(-3,4):
				var ce77_tile:Vector2i=ce77_gate+ce77_axis*ce77_x+ce77_side*ce77_y
				ce77.cells[ce77_tile]=true
				ce77_min=Vector2i(mini(ce77_min.x,ce77_tile.x),mini(ce77_min.y,ce77_tile.y))
				ce77_max=Vector2i(maxi(ce77_max.x,ce77_tile.x),maxi(ce77_max.y,ce77_tile.y))
		ce77.rooms.append(Rect2i(ce77_min,ce77_max-ce77_min+Vector2i.ONE))
		ce77.cells[ce77_gate-ce77_side]=true;ce77.cells[ce77_gate-ce77_side*2]=true
		var ce77_origin:Vector2i=ce77_gate+ce77_axis+ce77_side
		ce77.player=ce77_gate-ce77_axis*2;ce77.stairs=Vector2i(13,13);ce77.relic=Vector2i(13,12);ce77.turns=20;ce77.hp=100;ce77.max_hp=100
		var ce77_guard:Dictionary={"uid":771,"pos":ce77_origin,"hp":30,"max_hp":30,"kind":0,"species":"shellguard","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0,"pp_support":0,"pp_control":0}
		var ce77_front:Dictionary={"uid":772,"pos":ce77_gate-ce77_axis+ce77_side,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"pp_primary":0,"pp_secondary":0}
		ce77.enemies.append(ce77_guard);ce77.enemies.append(ce77_front)
		var ce77_rng:int=ce77.rng.state
		if ce77.enemy_terrain_kind(ce77_gate)!="doorway" or not ce77.enemy_melee_adjacent(ce77_front.pos,ce77.player) or ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_gate:failures.append("defensive diagonal doorway and support")
		checks+=1
		ce77.ai_legacy_cardinal_replay=true
		if ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_origin:failures.append("defensive doorway legacy replay")
		checks+=1
		ce77.ai_legacy_cardinal_replay=false
		ce77_front.hp=10
		if ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_origin:failures.append("defensive diagonal requires healthy support")
		checks+=1
		ce77_front.hp=30
		ce77.traps[ce77_gate]="snare"
		if ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_origin:failures.append("defensive diagonal rejects trapped gate")
		checks+=1
		ce77.traps.clear()
		var ce77_corner:Vector2i=ce77_gate+ce77_axis
		ce77.cells.erase(ce77_corner)
		if ce77.step_clear(ce77_origin,ce77_gate-ce77_origin) or ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_origin:failures.append("defensive diagonal rejects closed corner")
		checks+=1
		ce77.cells[ce77_corner]=true
		ce77_guard["environment_guard_turn"]=19
		if ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_origin:failures.append("defensive diagonal retry cooldown")
		checks+=1
		ce77_guard.erase("environment_guard_turn")
		if ce77.enemy_environment_guard_step(ce77_guard,ce77.player)!=ce77_gate or ce77_guard.pos!=ce77_origin or ce77_guard.pp_primary!=0 or ce77.rng.state!=ce77_rng or not ce77.enemy_actions.is_empty():failures.append("defensive diagonal fresh gate and purity")
		checks+=1
		ce77_cases+=7
	print("KINDRIA_DIAGONAL_ENVIRONMENT checks=%d"%ce77_cases)
	# A witnessed reversal must consider a clear diagonal when every other
	# forward tile is unsafe. Preserve the original cardinal replay contract.
	var ce75_cases:int=0
	for ce75_dir in [Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:
		var ce75=Rules.new()
		for ce75_y in range(1,14):
			for ce75_x in range(1,14):ce75.cells[Vector2i(ce75_x,ce75_y)]=true
		var ce75_origin:=Vector2i(7,7)
		var ce75_return:Vector2i=ce75_origin-Vector2i(ce75_dir.x,0)
		var ce75_post:Vector2i=ce75_origin+ce75_dir
		ce75.player=ce75_origin+Vector2i(ce75_dir.x*3,ce75_dir.y*2)
		ce75.stairs=Vector2i(13,13);ce75.relic=Vector2i(13,12);ce75.turns=20;ce75.hp=100;ce75.max_hp=100
		var ce75_actor:Dictionary={"uid":751,"pos":ce75_return,"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
		ce75.enemies.append(ce75_actor)
		ce75.enemy_strategy_record_step(ce75_actor,ce75_return,ce75_origin,ce75.player)
		ce75_actor.pos=ce75_origin;ce75.turns=21
		for ce75_d in Rules.DIR8:
			if ce75_d!=ce75_dir and ce75_origin+ce75_d!=ce75_return:ce75.traps[ce75_origin+ce75_d]="snare"
		var ce75_rng:int=ce75.rng.state
		if not ce75.enemy_strategy_reversal(ce75_actor,ce75_return,ce75.player) or ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_post:failures.append("strategy octant only safe forward tile")
		checks+=1
		ce75.ai_legacy_cardinal_replay=true
		if ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_return:failures.append("strategy octant legacy replay")
		checks+=1
		ce75.ai_legacy_cardinal_replay=false
		var ce75_corner:Vector2i=ce75_origin+Vector2i(0,ce75_dir.y)
		ce75.cells.erase(ce75_corner)
		if not ce75.enemy_live_contact(ce75_actor,ce75.player) or ce75.step_clear(ce75_origin,ce75_dir) or ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_return:failures.append("strategy octant rejects blocked corner with visible target")
		checks+=1
		ce75.cells[ce75_corner]=true
		ce75.traps[ce75_post]="snare"
		if ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_return:failures.append("strategy octant rejects trapped diagonal")
		checks+=1
		ce75.traps.erase(ce75_post)
		ce75.enemies.append({"uid":752,"pos":ce75_post,"hp":30,"kind":0})
		if ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_return:failures.append("strategy octant rejects occupied diagonal")
		checks+=1
		ce75.enemies.pop_back()
		if ce75.enemy_strategy_alternative(ce75_actor,ce75_return,ce75.player)!=ce75_post or ce75_actor.pos!=ce75_origin or ce75_actor.pp_primary!=0 or ce75.rng.state!=ce75_rng or not ce75.enemy_actions.is_empty():failures.append("strategy octant fresh opening and purity")
		checks+=1
		ce75_cases+=6
	print("KINDRIA_STRATEGY_OCTANT checks=%d"%ce75_cases)
	# An alternate route is only chosen for a consecutive witnessed reversal.
	var strategy_fixture=Rules.new()
	strategy_fixture.ai_legacy_cardinal_replay=true # Archived exact cardinal scenario.
	for y in range(1,9):
		for x in range(1,9):strategy_fixture.cells[Vector2i(x,y)]=true
	strategy_fixture.player=Vector2i(5,4);strategy_fixture.stairs=Vector2i(8,8);strategy_fixture.relic=Vector2i(8,7);strategy_fixture.turns=20
	var strategy_actor:Dictionary={"uid":0,"pos":Vector2i(2,4),"hp":30,"max_hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true,"pp_primary":0,"pp_secondary":0}
	strategy_fixture.enemies.append(strategy_actor)
	strategy_fixture.enemy_strategy_record_step(strategy_actor,Vector2i(2,4),Vector2i(2,5),strategy_fixture.player)
	strategy_actor.pos=Vector2i(2,5);strategy_fixture.turns=21
	if not strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy witnessed reversal")
	checks+=1
	if strategy_fixture.enemy_strategy_alternative(strategy_actor,Vector2i(2,4),strategy_fixture.player)!=Vector2i(3,5) or strategy_actor.pos!=Vector2i(2,5) or strategy_actor.pp_primary!=0 or not strategy_fixture.enemy_actions.is_empty():failures.append("strategy safe alternative pure evaluation")
	checks+=1
	strategy_fixture.traps[Vector2i(3,5)]="snare"
	if strategy_fixture.enemy_strategy_alternative(strategy_actor,Vector2i(2,4),strategy_fixture.player)!=Vector2i(2,4):failures.append("strategy no safe alternative allows return")
	strategy_fixture.traps.clear()
	checks+=1
	strategy_fixture.turns=22
	if strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy stale movement ignored")
	strategy_fixture.turns=21
	checks+=1
	strategy_fixture.player=Vector2i(5,5)
	if strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy target changes reset")
	strategy_fixture.player=Vector2i(5,4)
	checks+=1
	strategy_fixture.charge_phase="airborne"
	if strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy hidden player excluded")
	strategy_fixture.charge_phase=""
	checks+=1
	strategy_actor["windup"]=true
	if strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy charged attack preserved")
	strategy_actor.erase("windup")
	checks+=1
	strategy_actor.species="leafwisp";strategy_actor.pp_primary=12
	if not strategy_fixture.enemy_strategy_attack_tile(strategy_actor,Vector2i(2,4),strategy_fixture.player) or strategy_fixture.enemy_strategy_alternative(strategy_actor,Vector2i(2,4),strategy_fixture.player)!=Vector2i(2,4):failures.append("strategy useful return retained")
	strategy_actor.species="rootgnawer";strategy_actor.pp_primary=0
	checks+=1
	strategy_actor.personality_enabled=false
	if strategy_fixture.enemy_strategy_reversal(strategy_actor,Vector2i(2,4),strategy_fixture.player):failures.append("strategy legacy actor unchanged")
	strategy_actor.personality_enabled=true
	checks+=1
	strategy_fixture.enemy_turn_actions()
	var strategy_moves:int=0
	for action in strategy_fixture.enemy_actions:
		if int(action.get("uid",-1))==0 and str(action.phase)=="move":strategy_moves+=1
	if strategy_moves!=1 or int(strategy_actor.get("strategy_turn",-1))!=22 or strategy_actor.get("strategy_to",Vector2i.ZERO)!=strategy_actor.pos or strategy_actor.pp_primary!=0:failures.append("strategy real movement recorded once")
	checks+=1
	# A projected retreat must vacate only the actor's original tile, never a teammate.
	var projected_fixture=Rules.new()
	for x in range(1,7):projected_fixture.cells[Vector2i(x,4)]=true
	projected_fixture.player=Vector2i(5,4)
	var projected_actor:Dictionary={"uid":41,"pos":Vector2i(3,4),"hp":30,"kind":0,"species":"leafwisp","pp_primary":12,"pp_secondary":0}
	projected_fixture.enemies.append(projected_actor)
	for enabled in [true,false]:
		projected_fixture.ai_cache_enabled=enabled
		projected_fixture.ai_begin_turn_cache();projected_fixture.ai_begin_actor_cache()
		if not projected_fixture.enemy_strategy_attack_tile(projected_actor,Vector2i(2,4),projected_fixture.player):failures.append("strategy projected self tile must be vacated")
		checks+=1
		projected_fixture.ai_end_turn_cache()
		projected_fixture.enemies.append({"uid":42,"pos":Vector2i(4,4),"hp":20})
		projected_fixture.ai_begin_turn_cache();projected_fixture.ai_begin_actor_cache()
		if projected_fixture.enemy_strategy_attack_tile(projected_actor,Vector2i(2,4),projected_fixture.player):failures.append("strategy projected teammate must still block ray")
		checks+=1
		projected_fixture.ai_end_turn_cache()
		projected_fixture.enemies.pop_back()
	if projected_actor.pos!=Vector2i(3,4) or projected_actor.pp_primary!=12 or not projected_fixture.enemy_actions.is_empty():failures.append("strategy projected planning must not mutate actor")
	checks+=1
	print("KINDRIA_ADAPTIVE_STRATEGY checks=15")
	# Hidden charge and decoy observations must not refresh tactical tracking.
	var visibility_audit=Rules.new()
	for y in range(1,7):
		for x in range(1,7):visibility_audit.cells[Vector2i(x,y)]=true
	visibility_audit.player=Vector2i(4,3);visibility_audit.turns=20
	var audit_actor:Dictionary={"uid":0,"pos":Vector2i(2,3),"hp":30,"kind":0,"species":"rootgnawer","ecology_role":"hunter","ecology_search_enabled":true,"personality_enabled":true}
	var audit_peer:Dictionary={"uid":1,"pos":Vector2i(2,4),"hp":30,"kind":0,"species":"leafwisp","ecology_search_enabled":true,"decoy_turns":2}
	visibility_audit.enemies.append(audit_actor);visibility_audit.enemies.append(audit_peer)
	visibility_audit.enemy_observe_movement(audit_actor,visibility_audit.player)
	visibility_audit.enemy_pursuit_target(audit_actor,visibility_audit.player)
	visibility_audit.turns=21;visibility_audit.player=Vector2i(4,4);visibility_audit.charge_phase="airborne"
	visibility_audit.enemy_observe_movement(audit_actor,visibility_audit.player)
	if audit_actor.has("adaptive_seen_turn"):failures.append("audit hidden movement memory")
	checks+=1
	if visibility_audit.enemy_pursuit_target(audit_actor,visibility_audit.player)!=Vector2i(4,3) or int(audit_actor.get("last_seen_turn",-1))!=20:failures.append("audit hidden location not refreshed")
	checks+=1
	if visibility_audit.enemy_squad_partner(audit_actor,audit_peer):failures.append("audit decoy peer excluded")
	checks+=1
	audit_peer.erase("decoy_turns");visibility_audit.charge_phase=""
	if not visibility_audit.enemy_squad_partner(audit_actor,audit_peer) or visibility_audit.enemy_pursuit_target(audit_actor,visibility_audit.player)!=visibility_audit.player:failures.append("audit visibility restored")
	checks+=1
	checks+=enemy_adversarial_gauntlet(failures)
	checks+=living_dungeon_gauntlet(failures)
	# Geometry-only cache must be symmetric, bounded and cleared between turns.
	var geometry_audit=Rules.new()
	for y in range(1,19):
		for x in range(1,19):geometry_audit.cells[Vector2i(x,y)]=true
	geometry_audit.rooms.append(Rect2i(1,1,18,18))
	for x in range(3,17,3):geometry_audit.cells.erase(Vector2i(x,9))
	geometry_audit.ai_begin_turn_cache()
	for y in range(1,19):
		for x in range(1,19):
			var q:=Vector2i(x,y)
			if geometry_audit.enemy_terrain_kind(q)!=geometry_audit.compute_enemy_terrain_kind(q):failures.append("topology cache parity")
			checks+=1
	for y in range(1,19):
		for x in range(1,19):
			var q:=Vector2i(x,y)
			var r:=Vector2i(19-x,19-y)
			var direct:bool=geometry_audit.compute_enemy_line_of_sight(q,r)
			if direct!=geometry_audit.compute_enemy_line_of_sight(r,q) or direct!=geometry_audit.enemy_line_of_sight(q,r) or direct!=geometry_audit.enemy_line_of_sight(r,q):failures.append("reciprocal LOS parity")
			checks+=1
	if geometry_audit.ai_topology_cache.size()>256 or geometry_audit.ai_cache_hits<=0:failures.append("topology cap or cache reuse")
	checks+=1
	geometry_audit.ai_end_turn_cache()
	if not geometry_audit.ai_topology_cache.is_empty() or not geometry_audit.ai_los_cache.is_empty():failures.append("geometry cache escaped turn")
	checks+=1
	geometry_audit.ai_begin_turn_cache()
	var geometry_point:=Vector2i(2,2)
	geometry_audit.enemy_terrain_kind(geometry_point)
	geometry_audit.ai_end_turn_cache()
	geometry_audit.cells.erase(geometry_point)
	geometry_audit.ai_begin_turn_cache()
	if geometry_audit.enemy_terrain_kind(geometry_point)!="wall":failures.append("topology invalidation between turns")
	geometry_audit.ai_end_turn_cache()
	checks+=1
	print("KINDRIA_GEOMETRY_CACHE checks=651")
	checks+=enemy_integration_gauntlet(failures)
	# Actual disk I/O, legacy migration, corruption recovery, and resumed writes.
	var test_path:String="user://kindria_procedural_test_"+str(OS.get_process_id())+".cfg"
	var exact:Array[String]=["legacy exact".sha256_text()]
	var shapes:Array[String]=["first shape".sha256_text()]
	var legacy:=ConfigFile.new()
	legacy.set_value("dungeons","geometry",exact)
	if legacy.save(test_path)!=OK or Rules.read_layout_history(test_path).get_value("dungeons","geometry",[])!=exact:failures.append("legacy history disk load")
	if Rules.write_layout_history(test_path,exact,shapes)!=OK:failures.append("first snapshot write")
	var loaded:ConfigFile=Rules.read_layout_history(test_path)
	if loaded.get_value("dungeons","canonical_shapes_v1",[])!=shapes:failures.append("snapshot roundtrip")
	var latest:Array[String]=shapes.duplicate()
	latest.append("second shape".sha256_text())
	if Rules.write_layout_history(test_path,exact,latest)!=OK:failures.append("second snapshot write")
	if Rules.read_layout_history(test_path).get_value("dungeons","canonical_shapes_v1",[])!=latest:failures.append("replacement snapshot read")
	var damaged:=ConfigFile.new()
	damaged.set_value("dungeons","geometry",["invalid"])
	damaged.save(test_path)
	if Rules.read_layout_history(test_path).get_value("dungeons","canonical_shapes_v1",[])!=shapes:failures.append("corrupt primary backup recovery")
	if Rules.write_layout_history(test_path,exact,latest)!=OK or Rules.read_layout_history(test_path).get_value("dungeons","canonical_shapes_v1",[])!=latest:failures.append("resumed snapshot write")
	var backup:=ConfigFile.new()
	if backup.load(test_path+".bak")!=OK or backup.get_value("dungeons","canonical_shapes_v1",[])!=shapes:failures.append("valid backup preservation")
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(test_path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path+suffix))
	checks+=8
	timings.sort()
	print("KINDRIA_PROCEDURAL_RESULT floors=",timings.size()," unique=",signatures.size()," families=",families.size()," profile_pairs=",profiles.size()," retries=",retries," same_tile=",lucky," side_chambers=",optional_chambers," median_usec=",timings[int(timings.size()/2)]," p95_usec=",timings[int((timings.size()-1)*.95)]," max_usec=",timings.back()," rollover_checks=",rollover_checks," forced_retries=",forced_retries," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	quit(0 if failures.is_empty() else 1)
