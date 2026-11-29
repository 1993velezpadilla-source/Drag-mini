extends SceneTree
const Dungeon=preload("res://dungeon_view.gd")
const Rules=preload("res://dungeon_rules.gd")

func _initialize()->void:
	call_deferred("verify_scenery")

func verify_scenery()->void:
	var view:=Dungeon.new()
	var failures:Array[String]=[]
	var checks:int=0
	var candidates:int=0
	var selected:int=0
	for biome in range(3):
		view.region=biome
		for layout in range(128):
			var cells:Dictionary={}
			var boundary:Dictionary={}
			var visited:Dictionary={}
			var expected:Array[Vector3]=[]
			for y in range(-5,6):
				for x in range(-6,7):
					if posmod(x*17+y*31+layout*13,11)<8:cells[Vector2i(x,y)]=true
			for cell in cells:
				for direction in Rules.DIR:
					var q:Vector2i=cell+direction
					if not cells.has(q):boundary[q]=true
			for cell in boundary:
				for direction in Rules.DIR:
					var q:Vector2i=cell+direction
					if cells.has(q) or boundary.has(q) or visited.has(q):continue
					visited[q]=true
					if posmod(q.x*17+q.y*31+view.landscape_seed(),4)==0:
						expected.append(view.pos(q)+Vector3(0,-.45,0))
			candidates+=visited.size()
			selected+=expected.size()
			var fallback:Array[Vector3]=view.fallback_scenery_points(cells,boundary,false,view.landscape_seed())
			if fallback!=expected:failures.append("fallback ordering or coordinates mismatch "+str(biome)+":"+str(layout))
			checks+=1
			if not view.fallback_scenery_points(cells,boundary,true,view.landscape_seed()).is_empty():failures.append("authored biome spawned redundant clusters")
			checks+=1
			if cells.is_empty() or boundary.is_empty() or fallback.size()>visited.size():failures.append("fixture or count invalid")
			checks+=1
	if candidates<=0 or selected<=0:failures.append("no fallback coverage")
	checks+=1
	print("KINDRIA_SCENERY_FALLBACK layouts=384 candidates=",candidates," clusters=",selected," checks=",checks," failures=",failures.size())
	for failure in failures:push_error(failure)
	view.free()
	quit(0 if failures.is_empty() else 1)
