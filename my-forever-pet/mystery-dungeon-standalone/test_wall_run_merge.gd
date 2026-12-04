extends SceneTree
const Planner=preload("res://wall_boundary_planner.gd")
const Assembler=preload("res://wall_corner_assembler.gd")
const Rules=preload("res://dungeon_rules.gd")
var checks:int=0
var failures:int=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr(msg)
func _initialize()->void:
	call_deferred("run_tests")
func run_tests()->void:
	var calibration:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://socket-calibration-v04.json"))
	var room:Dictionary={}
	for x in range(-2,3):
		for z in range(-2,3):room[Vector2i(x,z)]=true
	for z in range(-5,-2):room[Vector2i(0,z)]=true
	var fixture:Array[Dictionary]=Assembler.plan(room,0,calibration)
	var straight:int=0
	for p in fixture:
		if p.kind=="straight":straight+=1
	check(straight==13 and fixture.size()==21,"room fixture count mismatch")
	var total:int=0
	for seed_value in range(1024):
		var rules=Rules.new()
		rules.setup(0,1,0,false,true,seed_value,0)
		var before:Dictionary=rules.cells.duplicate()
		var p:Array[Dictionary]=Assembler.plan(before,seed_value,calibration)
		check(p==Assembler.plan(before,seed_value,calibration),"nondeterministic plan")
		check(before==rules.cells,"logic changed")
		var covered:int=0
		for item in p:
			var t:Transform3D=item.transform
			check(t.is_finite() and t.basis.determinant()>0.0,"invalid transform")
			check(calibration.models.has(item.asset),"unknown asset")
			if item.kind=="straight":
				check(item.span>0.0 and item.span<=3.32001,"invalid span")
				covered+=1
		check(covered>0,"no straight wall modules")
		total+=p.size()
	print("KINDRIA_RUN_MERGE_RESULT seeds=1024 checks=",checks," failures=",failures," modules=",total)
	quit(0 if failures==0 else 1)
