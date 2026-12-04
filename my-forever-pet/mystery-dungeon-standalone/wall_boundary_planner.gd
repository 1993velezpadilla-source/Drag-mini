extends RefCounted
# Original boundary planner; independent of gameplay mutation and visual models.
const DIRECTIONS=[Vector2i(0,1),Vector2i(1,1),Vector2i(1,0),Vector2i(1,-1),Vector2i(0,-1),Vector2i(-1,-1),Vector2i(-1,0),Vector2i(-1,1)]
const CARDINAL=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
static func neighbor_mask(cells:Dictionary,p:Vector2i)->int:
	var mask:int=0
	for i in range(8):
		if cells.has(p+DIRECTIONS[i]):mask|=1<<i
	return mask

static func variant(p:Vector2i,side:int,seed_value:int)->int:
	return posmod(p.x*73856093+p.y*19349663+side*83492791+seed_value*2654435761,3)

# Coordinates are on a doubled integer grid; boundary edges are exact.
# The module renderer can align sockets without changing the collision grid.
static func build(cells:Dictionary,seed_value:int)->Dictionary:
	var edges:Array[Dictionary]=[]
	var vertices:Dictionary={}
	var boundary_masks:Dictionary={}
	var ordered:Array= cells.keys()
	ordered.sort_custom(func(a:Vector2i,b:Vector2i):return a.y<b.y or (a.y==b.y and a.x<b.x))
	for cell in ordered:
		var p:Vector2i=cell
		for side in range(4):
			var d:Vector2i=CARDINAL[side]
			var wall:Vector2i=p+d
			if cells.has(wall):continue
			var center:Vector2i=p*2+d
			var tangent:=Vector2i(-d.y,d.x)
			var a:Vector2i=center-tangent
			var z:Vector2i=center+tangent
			edges.append({"floor":p,"wall":wall,"side":side,"center2":center,"a":a,"b":z,"variant":variant(p,side,seed_value)})
			vertices[a]=int(vertices.get(a,0))+1
			vertices[z]=int(vertices.get(z,0))+1
			boundary_masks[wall]=neighbor_mask(cells,wall)
	var corners:Array[Dictionary]=[]
	var keys:Array=vertices.keys()
	keys.sort_custom(func(a:Vector2i,b:Vector2i):return a.y<b.y or (a.y==b.y and a.x<b.x))
	for key in keys:
		var v:Vector2i=key
		var nw:=Vector2i((v.x-1)/2,(v.y-1)/2)
		var quadrants:Array[Vector2i]=[nw,nw+Vector2i.RIGHT,nw+Vector2i(1,1),nw+Vector2i.DOWN]
		var mask:int=0
		for i in range(4):
			if cells.has(quadrants[i]):mask|=1<<i
		var count:int=0
		for i in range(4):
			if mask&(1<<i):count+=1
		var kind:String="straight"
		if count==1:kind="floor_convex"
		elif count==3:kind="floor_concave"
		elif mask==5 or mask==10:kind="diagonal_touch"
		corners.append({"vertex2":v,"quadrants":mask,"kind":kind,"incident":vertices[v]})
	return {"edges":edges,"corners":corners,"wall_masks":boundary_masks}
