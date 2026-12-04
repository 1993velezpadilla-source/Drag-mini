extends RefCounted
# V0.3: corner reservations and straight edge fitting. Pure placement planner.
# Uses V0.3 socket-calibration.json produced from measured Tripo geometry.
const Planner=preload("res://wall_boundary_planner.gd")
const Fit=preload("res://wall_module_assembler.gd")
const CORNERS=["corner_convex_a","corner_convex_b","corner_concave"]
const QUADS=[Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1),Vector2i(1,-1)]
static func calibrated_basis(record:Dictionary)->Basis:
	var rows:Array=record["basis_rows"]
	return Basis(Fit.vector(rows[0]),Fit.vector(rows[1]),Fit.vector(rows[2])).transposed()
static func plan(cells:Dictionary,seed_value:int,calibration:Dictionary)->Array[Dictionary]:
	var topology:Dictionary=Planner.build(cells,seed_value)
	var output:Array[Dictionary]=[]
	var trims:Dictionary={}
	for c in topology.corners:
		var v:Vector2i=c.vertex2
		var kind:String=c.kind
		if kind=="straight":continue
		var occupied:Array[bool]=[]
		for q in QUADS:
			occupied.append(cells.has(Vector2i((v.x+q.x)/2,(v.y+q.y)/2)))
		var name:String=CORNERS[posmod(v.x*17+v.y*23+seed_value,2)] if kind=="floor_convex" else CORNERS[2]
		var record:Dictionary=calibration.models[name]
		trims[v]=float(record.trim)
		for i in range(4):
			if occupied[i]!=(kind=="floor_convex"):continue
			# Positive mathematical rotation in the XZ plane.
			var rotation:=Basis(Vector3.UP,-float(i)*PI*.5)
			var origin:=Vector3(v.x*Fit.TILE*.5,0,v.y*Fit.TILE*.5)
			output.append({"asset":name,"transform":Transform3D(rotation*calibrated_basis(record),origin+rotation*Fit.vector(record.offset)),"kind":kind,"anchor":v})
	for e in topology.edges:
		var a:float=trims.get(e.a,0.0)
		var z:float=trims.get(e.b,0.0)
		var length:float=Fit.TILE-a-z
		assert(length>0.0)
		var name:String=Fit.STRAIGHTS[int(e.variant)]
		var record:Dictionary=calibration.models[name]
		var d:Vector2i=Planner.CARDINAL[int(e.side)]
		var tangent:=Vector3(-d.y,0,d.x)
		var front:=Vector3(-d.x,0,-d.y)
		var right:=Vector3(front.z,0,-front.x)
		var rotation:=Basis(right,Vector3.UP,front)
		var scale_basis:=Basis.from_scale(Vector3(length/Fit.TILE,1,1))
		var p:Vector2i=e.floor
		var origin:=Vector3(p.x*Fit.TILE,0,p.y*Fit.TILE)+Vector3(d.x,0,d.y)*(Fit.TILE*.5+Fit.THICKNESS)+tangent*(a-z)*.5
		output.append({"asset":name,"transform":Transform3D(rotation*scale_basis*calibrated_basis(record),origin+rotation*scale_basis*Fit.vector(record.offset)),"kind":"straight","anchor":p})
	return output
