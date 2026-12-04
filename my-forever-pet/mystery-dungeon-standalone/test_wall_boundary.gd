extends SceneTree
const Planner=preload("res://wall_boundary_planner.gd")
const Rules=preload("res://dungeon_rules.gd")
var checks:int=0
var failures:int=0
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr(message)
func _initialize()->void:
	call_deferred("run_tests")
func run_tests()->void:
	for mask in range(256):
		var cells:Dictionary={}
		for i in range(8):
			if mask&(1<<i):cells[Planner.DIRECTIONS[i]]=true
		check(Planner.neighbor_mask(cells,Vector2i.ZERO)==mask,"neighbor mask")
	var single:Dictionary={Vector2i.ZERO:true}
	var p:Dictionary=Planner.build(single,1)
	check(p.edges.size()==4,"one cell perimeter")
	check(p.corners.size()==4,"one cell corners")
	for c in p.corners:check(c.kind=="floor_convex","one cell corner")
	var kinds:Dictionary={}
	for seed_value in range(1024):
		var rules=Rules.new()
		rules.setup(0,1,0,false,true,seed_value,0)
		var before:Dictionary=rules.cells.duplicate()
		var result:Dictionary=Planner.build(rules.cells,seed_value)
		var expected:int=0
		for cell in before:
			for d in Planner.CARDINAL:
				if not before.has(cell+d):expected+=1
		check(result.edges.size()==expected,"perimeter mismatch")
		check(rules.cells==before,"gameplay grid mutated")
		check(result==Planner.build(before,seed_value),"non-deterministic plan")
		var unique:Dictionary={}
		for edge in result.edges:
			check(before.has(edge.floor) and not before.has(edge.wall),"bad edge ownership")
			check(not unique.has(edge.center2),"duplicate edge")
			unique[edge.center2]=true
			check(edge.variant>=0 and edge.variant<3,"bad variant")
		for c in result.corners:
			kinds[c.kind]=int(kinds.get(c.kind,0))+1
			check(c.incident==2 or c.incident==4,"unclosed perimeter")
	check(kinds.has("floor_convex") and kinds.has("floor_concave"),"missing corner classes")
	print("KINDRIA_STANDALONE_BOUNDARY_RESULT seeds=1024 checks=",checks," failures=",failures," corners=",kinds)
	quit(0 if failures==0 else 1)
