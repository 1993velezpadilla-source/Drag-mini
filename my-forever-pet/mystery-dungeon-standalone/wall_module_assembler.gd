extends RefCounted
# V0.2: transform authored straight wall modules onto the certified boundary.
# Local convention: X is length, Y is height, +Z points toward walkable floor.
# Input calibration comes from exact GLB position bounds, not guessed pivots.
const Planner=preload("res://wall_boundary_planner.gd")
const STRAIGHTS=["straight_long","straight_tall","straight_roots"]
const TILE=1.4
const THICKNESS=.55
const HEIGHT=1.0
static func vector(a:Array)->Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))
static func transform_for(edge:Dictionary,calibration:Dictionary)->Transform3D:
	var d:Vector2i=Planner.CARDINAL[int(edge.side)]
	var front:=Vector3(-d.x,0,-d.y)
	var right:=Vector3(front.z,0,-front.x)
	var rotation:=Basis(right,Vector3.UP,front)
	var rows:Array=calibration["basis_rows"]
	var local_basis:=Basis(vector(rows[0]),vector(rows[1]),vector(rows[2])).transposed()
	var cell:Vector2i=edge.floor
	var base:=Vector3(cell.x*TILE,0,cell.y*TILE)+Vector3(d.x,0,d.y)*(TILE*.5+THICKNESS)
	return Transform3D(rotation*local_basis,base+rotation*vector(calibration["offset"]))

static func plan(cells:Dictionary,seed_value:int,calibration:Dictionary)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var topology:Dictionary=Planner.build(cells,seed_value)
	for edge in topology.edges:
		var name:String=STRAIGHTS[int(edge.variant)]
		var record:Dictionary=calibration["models"][name]
		assert(record["admitted_for_straight_preview"])
		result.append({"asset":name,"transform":transform_for(edge,record),"floor":edge.floor,"side":edge.side})
	return result

# No corner substitute is silently invented. This is only the straight-wall
# stage; concave/convex and diagonal-touch socket profiles must follow.
static func instantiate_straights(parent:Node3D,cells:Dictionary,seed_value:int,calibration:Dictionary,source_dir:String)->int:
	var scene_cache:Dictionary={}
	var placements:Array[Dictionary]=plan(cells,seed_value,calibration)
	# Load every required scene before modifying the scene tree.
	for name in STRAIGHTS:
		var path:String=source_dir.path_join(name+".glb")
		if not ResourceLoader.exists(path):return -1
		var scene:=load(path) as PackedScene
		if scene==null:return -1
		scene_cache[name]=scene
	var staged:Array[Node3D]=[]
	for placement in placements:
		var node:=scene_cache[placement.asset].instantiate() as Node3D
		if node==null:
			for old in staged:old.free()
			return -1
		node.transform=placement.transform
		staged.append(node)
	for node in staged:parent.add_child(node)
	return staged.size()
