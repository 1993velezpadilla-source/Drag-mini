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
	# Group exact collinear edges before fitting meshes, not one model per tile.
	var starts:Dictionary={}
	var ends:Dictionary={}
	for e in topology.edges:
		starts[Vector3i(e.a.x,e.a.y,e.side)]=e
		ends[Vector3i(e.b.x,e.b.y,e.side)]=true
	for e in topology.edges:
		if ends.has(Vector3i(e.a.x,e.a.y,e.side)):continue
		var last:Dictionary=e
		var tiles:int=1
		while starts.has(Vector3i(last.b.x,last.b.y,e.side)):
			last=starts[Vector3i(last.b.x,last.b.y,e.side)]
			tiles+=1
		var a:float=trims.get(e.a,0.0)
		var z:float=trims.get(last.b,0.0)
		var left:float=a-minf(.12,a)
		var right_end:float=tiles*Fit.TILE-z+minf(.12,z)
		var length:float=right_end-left
		assert(length>0.0)
		var count:int=maxi(1,ceili(length/3.2))
		var d:Vector2i=Planner.CARDINAL[int(e.side)]
		var tangent:=Vector3(-d.y,0,d.x)
		var front:=Vector3(-d.x,0,-d.y)
		var right:=Vector3(front.z,0,-front.x)
		var rotation:=Basis(right,Vector3.UP,front)
		var origin:=Vector3(e.a.x*Fit.TILE*.5,0,e.a.y*Fit.TILE*.5)+Vector3(d.x,0,d.y)*Fit.THICKNESS
		for i in range(count):
			var lo:float=left+length*i/count-(.06 if i>0 else 0.0)
			var hi:float=left+length*(i+1)/count+(.06 if i+1<count else 0.0)
			var span:float=hi-lo
			var name:String=""
			var best:float=INF
			for candidate in ["straight_long","straight_tall","straight_roots","straight_short"]:
				var rec:Dictionary=calibration.models[candidate]
				var rows:Array=rec.basis_rows
				var natural:float=Fit.TILE*Fit.vector(rows[1]).length()/Fit.vector(rows[0]).length()
				var score:float=absf(log(span/natural))
				if score<best:
					best=score
					name=candidate
			var record:Dictionary=calibration.models[name]
			var scale_basis:=Basis.from_scale(Vector3(span/Fit.TILE,1,1))
			var center:Vector3=origin+tangent*((lo+hi)*.5)
			output.append({"asset":name,"transform":Transform3D(rotation*scale_basis*calibrated_basis(record),center+rotation*scale_basis*Fit.vector(record.offset)),"kind":"straight","anchor":e.floor,"run_tiles":tiles,"span":span})
	return output
