extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")

func _initialize()->void:
	call_deferred("verify_actor_frame")

# Legacy per-frame presentation loop, retained only as the regression oracle.
func reference_frame(nodes:Dictionary,elapsed:float,dt:float,view:Dungeon)->void:
	var smoothing:float=1.0-exp(-dt*15.0)
	for key in nodes.keys():
		var candidate=nodes[key]
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			nodes.erase(key);continue
		var n:Node3D=candidate
		if n.has_meta("target"):
			var target:Vector3=n.get_meta("target")
			var next:Vector3=n.position.lerp(target,smoothing)
			if n.has_meta("house_drop_remaining"):
				var left:float=maxf(0.0,float(n.get_meta("house_drop_remaining"))-dt)
				next.y=target.y+view.house_landing_sample(.36-left).x
				if left<=0.0:n.remove_meta("house_drop_remaining")
				else:n.set_meta("house_drop_remaining",left)
			if n.position!=next:n.position=next
		elif n.has_meta("float_item"):
			n.position.y=.12+.07*sin(elapsed*4.0+n.position.x);n.rotation.y=elapsed*1.8

func fixture(parent:Node3D,index:int)->Node3D:
	var n:=Node3D.new()
	parent.add_child(n);n.position=Vector3(float(index)*.2,0,float(index)*.1)
	match index%4:
		0:n.set_meta("target",n.position+Vector3(1.4,0,-1.4))
		1:n.set_meta("float_item",true)
		2:
			n.set_meta("target",n.position);n.set_meta("house_drop_remaining",.36)
			n.position.y+=2.0
		_:pass
	return n

func verify_actor_frame()->void:
	var view:=Dungeon.new()
	var parent:=Node3D.new();root.add_child(parent)
	var reference:Dictionary={}
	var failures:Array[String]=[]
	var checks:int=0
	var stale_count:int=0
	for i in range(64):
		var key:=str(i)
		view.actor_nodes[key]=fixture(parent,i)
		reference[key]=fixture(parent,i)
	for frame in range(360):
		var dt:float=[1.0/60.0,1.0/30.0,1.0/90.0][frame%3]
		view.elapsed+=dt
		if frame%30==0:
			var key:=str(int(frame/30))
			if view.actor_nodes.has(key):
				if frame%60==0:
					view.actor_nodes[key].queue_free();reference[key].queue_free()
				else:
					view.actor_nodes[key].free();reference[key].free()
				stale_count+=1
		if frame%40==0:
			for key in view.actor_nodes:
				var candidate=view.actor_nodes[key]
				if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():continue
				var n:Node3D=candidate
				if n.has_meta("target"):
					var target:Vector3=n.get_meta("target")+Vector3(.3,0,-.2)
					n.set_meta("target",target);reference[key].set_meta("target",target)
		reference_frame(reference,view.elapsed,dt,view)
		view.update_actor_frame(dt)
		if view.actor_nodes.keys()!=reference.keys() or not view.actor_frame_stale_keys.is_empty():failures.append("registry mismatch "+str(frame))
		checks+=1
		for key in reference:
			var a=view.actor_nodes.get(key)
			var b=reference[key]
			if not is_instance_valid(a) or not is_instance_valid(b):
				failures.append("invalid actor "+key+" frame "+str(frame))
			elif not a.transform.is_equal_approx(b.transform) or a.has_meta("house_drop_remaining")!=b.has_meta("house_drop_remaining") or a.get_meta("house_drop_remaining",-1.0)!=b.get_meta("house_drop_remaining",-1.0):
				failures.append("actor transform mismatch "+key+" frame "+str(frame))
			checks+=1
	if stale_count!=12 or view.actor_nodes.size()!=52:failures.append("stale cleanup count")
	checks+=1
	print("KINDRIA_ACTOR_FRAME_REGRESSION frames=360 actors=64 stale=",stale_count," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free();parent.free()
	quit(0 if failures.is_empty() else 1)
