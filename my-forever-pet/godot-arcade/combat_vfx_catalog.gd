extends RefCounted
# Additional original mesh choreographies. The owner supplies bounded mesh buffers.
# No scene nodes, move execution, RNG calls or gameplay state are created here.
var r
var points: Array
var targets: Array
var t: float
var impact: float
var head: float
var age: float
var tail: float
var source: Vector3
var destination: Vector3
var axis: Vector3
var side: Vector3
var recipe: Dictionary
var family: String
var form: String
var motif: String
var size_scale: float
var spin: float
var critical_hit: bool
var confirmed_hit: bool
var impact_only: bool

func draw(owner, burst: Dictionary, clock: float, peak: float, confirmed: Array) -> void:
	r=owner;points=burst.points;targets=confirmed;t=clock;impact=peak
	recipe=r.MOVE_STYLE[str(burst.id)]
	family=str(recipe.family);form=str(recipe.get("form","hero"));motif=str(recipe.get("motif",""))
	size_scale=float(recipe.get("scale",1.0));spin=float(int(recipe.get("seed",17)))/10007.0*TAU
	critical_hit=bool(burst.get("mesh_critical",false))
	head=r._travel(t,impact);age=r._after(t,impact);tail=r._tail(t,impact)
	source=points[0];destination=points[-1];axis=r._axis(points);side=r._side(axis)
	if form not in ["reference","hero"] and points.size()==2 and source.distance_squared_to(destination)>0.01:
		points=points.duplicate()
		points.insert(1,source.lerp(destination,0.5)+side*sin(spin)*0.035+Vector3.UP*(0.015+0.015*cos(spin)))
	confirmed_hit=not confirmed.is_empty()
	impact_only=bool(burst.get("mesh_impact_only",false))
	if bool(burst.get("mesh_launch_only",false)):targets=[]
	if bool(burst.get("mesh_impact_only",false)):tail=0.0;head=1.0
	match str(burst.id):
		"eos_345": ice_beam()
		"eos_484": earth_power()
		"eos_280": sludge_bomb()
		"eos_442": air_slash()
		"eos_321": mega_kick()
		"eos_090": cross_chop()
		"eos_470": x_scissor()
		"eos_127": shadow_ball()
		"eos_538": draco_meteor()
		"eos_062": crunch()
		"eos_001": iron_tail()
		"lunar_dust": lunar_dust()
		_: draw_common()

# Dynamic module calls cannot infer Array[Vector3] from a literal. Convert at
# this boundary once so every family uses the same typed mesh API safely.
func tube(path: Array, radius: float, color: Color, taper: bool = false, sides: int = 6) -> void:
	var typed: Array[Vector3]=[]
	typed.assign(path)
	r._tube(typed,radius,color,taper,sides)

func fade(color: String, opacity: float = 1.0) -> Color:
	return r._fade(Color(color),opacity)

func box(center: Vector3, size: Vector3, basis: Basis, color: Color) -> void:
	var v: Array[Vector3]=[]
	for p in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
		v.append(center+basis*(p*size*0.5))
	for f in [Vector4i(0,1,2,3),Vector4i(5,4,7,6),Vector4i(4,0,3,7),Vector4i(1,5,6,2),Vector4i(3,2,6,7),Vector4i(4,5,1,0)]:
		r._quad(v[f.x],v[f.y],v[f.z],v[f.w],color)

func shard(center: Vector3, length_value: float, width: float, direction: Vector3, spin: float, color: Color) -> void:
	var forward: Vector3=direction.normalized()
	var tangent: Vector3=r._side(forward).rotated(forward,spin)
	var up: Vector3=forward.cross(tangent).normalized()
	var tip: Vector3=center+forward*length_value*0.65
	var base: Vector3=center-forward*length_value*0.35
	var ring: Array[Vector3]=[]
	for i in range(6):
		var a: float=float(i)*TAU/6.0
		ring.append(center+(tangent*cos(a)+up*sin(a))*width)
	for i in range(6):
		var tint: Color=color.lightened(0.14) if i%2==0 else color.darkened(0.15)
		r._tri(tip,ring[i],ring[(i+1)%6],tint)
		r._tri(base,ring[(i+1)%6],ring[i],color.darkened(0.25))

func crescent(center: Vector3, forward: Vector3, radius: float, width: float, spin: float, opacity: float, color: String, sweep: float = PI*1.35) -> void:
	var facing: Vector3=forward if absf(forward.dot(Vector3.UP))>0.98 else r.readable_axis(center,forward)
	var tangent: Vector3=r._side(facing).rotated(facing,spin)
	var up: Vector3=facing.cross(tangent).normalized()
	var steps: int=maxi(7,roundi(18.0*r.active_quality_scale))
	for i in range(steps):
		var u: float=float(i)/float(steps)
		var v: float=float(i+1)/float(steps)
		var a: float=(u-0.5)*sweep
		var b: float=(v-0.5)*sweep
		var va: Vector3=tangent*cos(a)+up*sin(a)
		var vb: Vector3=tangent*cos(b)+up*sin(b)
		var wa: float=width*sin(u*PI)
		var wb: float=width*sin(v*PI)
		var ridge_a: Vector3=center+va*(radius-wa*0.4)+facing*wa*0.24
		var ridge_b: Vector3=center+vb*(radius-wb*0.4)+facing*wb*0.24
		r._quad(center+va*radius,ridge_a,ridge_b,center+vb*radius,fade(color,opacity))
		r._quad(ridge_a,center+va*(radius-wa),center+vb*(radius-wb),ridge_b,fade(color,opacity*0.78))
		r._quad(center+va*(radius-wa),center+va*radius,center+vb*radius,center+vb*(radius-wb),fade(color,opacity*0.35))

func frost(target: Vector3, amount: float, opacity: float) -> void:
	var ground:=Vector3(target.x,0.08,target.z)
	for i in range(6):
		var angle: float=float(i)*TAU/6.0
		var radial:=Vector3(cos(angle),0,sin(angle))
		var tip: Vector3=ground+radial*(0.18+amount*0.55)
		tube([ground,tip],0.013,fade("#b3f4ff",opacity),true,3)
		shard(tip+Vector3.UP*0.08,0.25+amount*0.30,0.06,Vector3.UP+radial*0.35,angle,fade("#86d8f2",opacity))

func ice_beam() -> void:
	if not impact_only:
		var path: Array[Vector3]=[]
		for i in range(15):path.append(r._point(points,head*float(i)/14.0))
		tube(path,0.035,fade("#c4f5ff",tail),false,5)
		for i in range(8):
			var f: float=(float(i)+0.5)/8.0*head
			var p: Vector3=r._point(points,f)
			var spin: float=t*8.0+float(i)*2.1
			shard(p+side*sin(spin)*0.07,0.30,0.065,axis,spin,fade("#8ccdf3",tail))
	if t>=impact:
		for target in targets.slice(0,4):
			frost(target,age,1.0-age)
			for i in range(5):
				var a: float=float(i)*TAU/5.0
				shard(target+Vector3(cos(a),0.1+age*0.7,sin(a))*(0.15+age*0.5),0.25,0.045,Vector3(cos(a),0.5,sin(a)),a+t*4.0,fade("#d8f9ff",1.0-age))

func fault(center: Vector3, spread: float, opacity: float, count: int = 7) -> void:
	var ground:=Vector3(center.x,0.075,center.z)
	for i in range(count):
		var a: float=float(i)*TAU/float(count)
		var radial:=Vector3(cos(a),0,sin(a))
		var middle: Vector3=ground+radial*spread*0.55+Vector3(-sin(a),0,cos(a))*0.09
		var end: Vector3=ground+radial*spread
		tube([ground,middle,end],0.025,fade("#34282b",opacity),true,3)
		shard(end+Vector3.UP*0.12,0.35+spread*0.4,0.11,Vector3.UP+radial*0.35,a,fade("#9a7860",opacity))

func earth_power() -> void:
	if not impact_only:
		var charge: float=sin(head*PI*0.8)*tail
		var ground:=Vector3(destination.x,0.075,destination.z)
		# Hairline stress advances along the path; the eruption waits for the ledger.
		for i in range(4):
			var f: float=(float(i)+1.0)/5.0*head
			var p: Vector3=r._point(points,f);p.y=0.08
			tube([p-side*0.10,p+side*0.14+axis*0.08],0.012,fade("#b68750",charge*0.75),true,3)
	if t>=impact:
		for target in targets.slice(0,4):
			fault(target,0.40+age*0.65,1.0-age)
			for i in range(4):
				var a: float=float(i)*TAU/4.0
				var p: Vector3=target+Vector3(cos(a),sin(age*PI)*(0.6+float(i)*0.1),sin(a))*(0.18+age*0.55)
				r._boulder(p,0.12+float(i)*0.02,t*8.0+a,1.0-age)
			r.cast_layer=2.0
			for i in range(3):r._globe(Vector3(target.x,0.18+age*0.35,target.z)+side*(float(i)-1.0)*0.30,Vector3(0.36,0.20,0.36)*(0.5+age),fade("#ba9879",(1.0-age)*0.25),float(i),6)
			r.cast_layer=1.0

func sludge_bomb() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)+Vector3.UP*sin(head*PI)*0.50
		if t<impact or not confirmed_hit:
			r._globe(center,Vector3(0.25,0.28,0.24),fade("#773d99",tail),t*3.0,10)
			for i in range(4):
				var a: float=float(i)*TAU/4.0+t*3.0
				r._globe(center+Vector3(cos(a),sin(a*2.0)*0.12,sin(a))*0.20,Vector3.ONE*0.10,fade("#a166b8",tail),a,6)
	if t>=impact:
		for target in targets.slice(0,4):
			r.cast_layer=2.0
			r._soft_disc(Vector3(target.x,0.08,target.z),0.30+age*0.7,fade("#6d3a80",(1.0-age)*0.85))
			r.cast_layer=1.0
			for i in range(7):
				var a: float=float(i)*TAU/7.0
				var p: Vector3=target+Vector3(cos(a),0,sin(a))*(0.10+age*0.90)
				p.y+=sin(age*PI)*(0.3+r._noise(float(i))*0.5)-age*0.35
				r._globe(p,Vector3(0.065,0.12,0.065)*(1.0-age*0.35),fade("#aa66c2",1.0-age),a,8)
			for i in range(3):
				r._globe(target+Vector3(sin(float(i)*2.0)*0.23,0.15+age*0.40,cos(float(i))*0.2),Vector3.ONE*(0.13+age*0.1),fade("#b0c36a",(1.0-age)*0.25),float(i),6)

func air_slash() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)
		crescent(center,axis,0.48,0.16,t*4.0,tail,"#d8f2ed")
		crescent(center-axis*0.15,axis,0.36,0.055,t*4.0+0.4,tail*0.7,"#8dbccd")
		for i in range(5):
			var f: float=maxf(0.0,head-float(i)*0.06)
			var p: Vector3=r._point(points,f)+side*sin(float(i)*1.5+t*6.0)*0.18
			tube([p-axis*0.18,p],0.009,fade("#e9ffff",tail*(1.0-float(i)*0.13)),true,3)
	if t>=impact:
		for target in targets.slice(0,4):
			crescent(target+axis*age*0.15,axis,0.45+age*0.65,0.07,t*5.0,1.0-age,"#c8e9ed",PI*1.5)
			for i in range(3):
				var p: Vector3=target+side*(float(i)-1.0)*0.16+Vector3.UP*age*0.25
				tube([p-axis*0.16,p+axis*0.22],0.008,fade("#ecffff",1.0-age),true,3)

func foot(center: Vector3, facing: Vector3, spin: float, opacity: float, color: String = "#e5c48a") -> void:
	var basis:=Basis(Quaternion(Vector3.FORWARD,r.readable_axis(center,facing)))*Basis(Vector3.FORWARD,spin)
	r._globe(center,Vector3(0.17,0.12,0.29),fade(color,opacity),0.0,10,basis)
	for i in range(3):
		var p: Vector3=center+basis*Vector3((float(i)-1.0)*0.105,0.03,-0.23)
		r._globe(p,Vector3(0.065,0.065,0.085),fade("#fff0c9",opacity),0.0,6,basis)
	r._globe(center+basis*Vector3(0,-0.07,0.07),Vector3(0.11,0.04,0.12),fade("#98745e",opacity),0.0,6,basis)

func mega_kick() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)+Vector3.UP*sin(head*PI)*0.12
		foot(center,axis,0.2*sin(t*6.0),tail)
		for i in range(3):
			var p: Vector3=center-axis*(0.25+float(i)*0.10)+side*(float(i)-1.0)*0.09
			tube([p-axis*0.20,p],0.012,fade("#f8e6bb",tail*0.7),true,3)
	if t>=impact:
		for target in targets.slice(0,3):
			crescent(target,axis,0.27+age*0.60,0.10,0.8,1.0-age,"#fff0c4",TAU*0.8)
			for i in range(5):
				var a: float=float(i)*TAU/5.0
				var p: Vector3=target+(side*cos(a)+Vector3.UP*sin(a))*(0.18+age*0.65)
				tube([target,p],0.013,fade("#fbe1ac",1.0-age),true,3)

func hand(center: Vector3, facing: Vector3, spin: float, opacity: float) -> void:
	var basis:=Basis(Quaternion(Vector3.FORWARD,r.readable_axis(center,facing)))*Basis(Vector3.FORWARD,spin)
	r._globe(center,Vector3(0.15,0.22,0.08),fade("#dc9b6c",opacity),0.0,8,basis)
	for i in range(4):
		var height: float=0.12+0.04*sin(float(i)*PI/3.0)
		var p: Vector3=center+basis*Vector3((float(i)-1.5)*0.07,0.17+height*0.35,0)
		box(p,Vector3(0.065,height,0.09),basis,fade("#ffd9a4",opacity))
	r._globe(center+basis*Vector3(-0.17,-0.02,0.0),Vector3(0.06,0.12,0.06),fade("#f1ba85",opacity),0.0,6,basis)

func cross_chop() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)
		for i in range(2):
			var sign_value: float=-1.0 if i==0 else 1.0
			var offset: Vector3=(side*sign_value+Vector3.UP)*0.18*(1.0-head)
			hand(center+offset,axis,sign_value*0.80,tail)
			crescent(center-axis*0.12,axis,0.38,0.045,sign_value*0.75,tail*0.65,"#eabd8a",PI*0.7)
	if t>=impact:
		for target in targets.slice(0,3):
			for sign_value in [-1.0,1.0]:
				var delta: Vector3=(side*float(sign_value)+Vector3.UP).normalized()*(0.18+age*0.65)
				tube([target-delta,target+delta],0.033*(1.0-age),fade("#fff0b7",1.0-age),true,4)

func x_scissor() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)
		for sign_value in [-1.0,1.0]:
			crescent(center,axis,0.38,0.14,float(sign_value)*(0.8-head*0.15),tail,"#b7ce77",PI*1.0)
			crescent(center-axis*0.035,axis,0.32,0.045,float(sign_value)*(0.8-head*0.15),tail,"#506d55",PI*0.9)
	if t>=impact:
		for target in targets.slice(0,4):
			for sign_value in [-1.0,1.0]:
				crescent(target,axis,0.35+age*0.5,0.08,float(sign_value)*0.75,1.0-age,"#dcebb2",PI)
			for i in range(5):
				var a: float=float(i)*TAU/5.0+age*2.0
				shard(target+(side*cos(a)+Vector3.UP*sin(a))*(0.12+age*0.55),0.12,0.026,side*cos(a)+Vector3.UP*sin(a),a,fade("#d3e5a0",1.0-age))

func shadow_ball() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)+Vector3.UP*0.12
		r.cast_layer=1.0
		if t<impact or not confirmed_hit:
			r._globe(center,Vector3.ONE*0.24,fade("#28213f",tail),t,12)
			for i in range(3):
				var trail: Array[Vector3]=[]
				for j in range(10):
					var f: float=float(j)/9.0
					var a: float=float(i)*TAU/3.0+t*10.0+f*3.0
					trail.append(center-axis*f*0.65+(side*cos(a)+Vector3.UP*sin(a))*(0.12+f*0.14))
				tube(trail,0.025,fade("#a48bd6",tail*0.7),true,4)
	if t>=impact:
		for target in targets.slice(0,4):
			r.cast_layer=0.0
			r._globe(target,Vector3(0.45,0.55,0.45)*(0.7+age*0.65),fade("#7b6fa9",(1.0-age)*0.65),age,12)
			r.cast_layer=1.0
			for i in range(5):
				var a: float=float(i)*TAU/5.0+t*5.0
				var p: Vector3=target+Vector3(cos(a),age*0.55,sin(a))*(0.18+age*0.65)
				r._globe(p,Vector3(0.075,0.12,0.075),fade("#b4aedc",(1.0-age)*0.6),a,6)

func draco_meteor() -> void:
	if not impact_only:
		if t<impact or not confirmed_hit:
			for i in range(5):
				var a: float=float(i)*TAU/5.0
				var start: Vector3=destination+Vector3(cos(a)*1.5,2.7+float(i)*0.22,sin(a)*1.5)
				var p: Vector3=start.lerp(destination,head)
				var direction: Vector3=(destination-start).normalized()
				shard(p,0.36,0.17,direction,t*9.0+float(i),fade("#aa92e0",tail))
				r._flame(p-direction*0.05,-direction,0.55,0.13,float(i),tail*0.7)
	if t>=impact:
		for target in targets.slice(0,5):
			for i in range(6):
				var a: float=float(i)*TAU/6.0
				var direction:=Vector3(cos(a),0.35,sin(a)).normalized()
				shard(target+direction*(0.15+age*0.75),0.20,0.065,direction,t*7.0+a,fade("#d8b1f0",1.0-age))
			crescent(target,Vector3.UP,0.22+age*0.95,0.09,t*3.0,1.0-age,"#f3c49b",TAU)

func jaw(center: Vector3, openness: float, opacity: float, size_value: float = 1.0) -> void:
	var jaw_side: Vector3=r._side(r.readable_axis(center,axis))
	for sign_value in [-1.0,1.0]:
		var path: Array[Vector3]=[]
		for i in range(11):
			var a: float=PI*float(i)/10.0
			path.append(center+jaw_side*cos(a)*0.33*size_value+Vector3.UP*float(sign_value)*(sin(a)*0.18+openness)*size_value)
		tube(path,0.045*size_value,fade("#47405d",opacity),false,5)
		for i in range(5):
			var a: float=PI*(float(i)+0.5)/5.0
			var p: Vector3=center+jaw_side*cos(a)*0.33*size_value+Vector3.UP*float(sign_value)*(sin(a)*0.18+openness)*size_value
			shard(p,0.18*size_value,0.035*size_value,Vector3.DOWN*float(sign_value),a,fade("#e1d8d2",opacity))

func crunch() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)
		jaw(center,(0.08+0.16*(1.0-head))*maxf(0.0,1.0-age*3.0),tail,1.15)
	if t>=impact:
		for target in targets.slice(0,3):
			for i in range(5):
				var a: float=float(i)*TAU/5.0
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)).normalized()
				shard(target+direction*(0.1+age*0.6),0.16,0.03,direction,t*4.0+a,fade("#67587e",1.0-age))

func iron_tail() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)
		var spine: Array[Vector3]=[]
		for i in range(8):
			var f: float=float(i)/7.0
			var p: Vector3=center-axis*(1.0-f)*0.7+side*sin(f*2.0-t*8.0)*0.25*(1.0-f)
			spine.append(p)
			if i>0:
				var direction: Vector3=(p-spine[i-1]).normalized()
				var basis:=Basis(Quaternion(Vector3.FORWARD,direction))
				box(p,Vector3(0.13+f*0.10,0.07,0.15),basis,fade("#a4bbc4",tail))
		tube(spine,0.035,fade("#5f7583",tail),true,5)
		shard(center,0.38,0.11,axis,t*3.0,fade("#deedf0",tail))
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(8):
				var a: float=float(i)*TAU/8.0
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)).normalized()
				var p: Vector3=target+direction*(0.12+age*0.7)
				tube([p-direction*0.15,p],0.009,fade("#fff0cd",1.0-age),true,3)

func lunar_dust() -> void:
	if not impact_only:
		var center: Vector3=r._point(points,head)+Vector3.UP*0.12
		crescent(center,axis,0.24,0.13,t*3.0,tail,"#ffe4c9",PI*1.55)
		for i in range(8):
			var f: float=(float(i)+0.5)/8.0*head
			var a: float=f*TAU*1.4-t*5.0
			var p: Vector3=r._point(points,f)+(side*cos(a)+Vector3.UP*sin(a))*0.16
			r._thought_glint(p,0.045,a*0.4,tail*0.8)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(7):
				var a: float=float(i)*TAU/7.0+age*3.0
				var p: Vector3=target+Vector3(cos(a),0.12+age*0.5,sin(a))*(0.18+age*0.65)
				# Folded petal geometry with a warm pearlescent material.
				var tangent:=Vector3(-sin(a),0,cos(a))*0.07
				r._tri(p-tangent,p+Vector3.UP*0.16,p+tangent,fade("#f7b6d7",1.0-age))
				r._tri(p-tangent,p+tangent,p-Vector3.UP*0.09,fade("#f1d4ed",1.0-age))
				r._thought_glint(p,0.045,a,1.0-age)

# Catalog grammar: reusable physical forms plus element-specific construction.
# Recipes choose anatomy, trajectories, motifs and scale, not just a tint.
func ink(alpha: float = 1.0) -> Color:
	return r._fade(Color(recipe.palette[0]),alpha)
func light_ink(alpha: float = 1.0) -> Color:
	return r._fade(Color(recipe.palette[1]),alpha)
func family_motif(center: Vector3, size_value: float, opacity: float) -> void:
	if opacity<=0.002:return
	match family:
		"fire":
			for i in range(3):r._flame(center+side*(float(i)-1.0)*size_value*0.25,(Vector3.UP+axis*0.25).normalized(),size_value*(0.7+float(i)*0.1),size_value*0.18,t*2.0+float(i),opacity)
		"water":
			for i in range(3):
				var a: float=t*6.0+float(i)*TAU/3.0
				r._globe(center+Vector3(cos(a),sin(a*1.5)*0.4,sin(a))*size_value*0.4,Vector3(0.035,0.07,0.035)*maxf(0.5,size_value*2.0),light_ink(opacity),a,6)
		"electric":
			for i in range(2):
				var a: float=float(i)*PI+t*5.0
				var p: Vector3=center+(side*cos(a)+Vector3.UP*sin(a))*size_value*0.6
				r._bolt(center,p,float(recipe.seed)+float(i)*7.0,0.012,opacity,0)
		"grass":
			for i in range(3):
				var a: float=float(i)*TAU/3.0+t*3.0+spin
				r._leaf(center+(side*cos(a)+Vector3.UP*sin(a))*size_value*0.35,(side*cos(a)+Vector3.UP*sin(a)+axis*0.3).normalized(),size_value*0.55,size_value*0.22,a,opacity)
		"ice":
			for i in range(3):
				var a: float=float(i)*TAU/3.0+t*2.0+spin
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)).normalized()
				shard(center+direction*size_value*0.4,size_value*0.45,size_value*0.07,direction,a,light_ink(opacity))
		"ground","rock":
			for i in range(3):
				var a: float=float(i)*TAU/3.0+t*2.0+spin
				r._boulder(center+Vector3(cos(a),sin(a)*0.25,sin(a))*size_value*0.4,size_value*0.12,a+t*5.0,opacity)
		"poison":
			for i in range(3):
				var a: float=float(i)*TAU/3.0+t*2.5+spin
				r._globe(center+Vector3(cos(a),sin(a)*0.4,sin(a))*size_value*0.4,Vector3(0.07,0.10,0.07)*maxf(0.5,size_value*2.0),ink(opacity),a,6)
		"psychic":
			r._arc(center,size_value*0.6,0.02,Vector3(0.3,0.7,0.4).normalized(),t*5.0+spin,PI*1.55,light_ink(opacity),16)
			r._thought_glint(center+Vector3.UP*size_value*0.25,0.05,spin,opacity)
		"ghost":
			for i in range(2):
				var path: Array[Vector3]=[]
				for j in range(7):
					var u: float=float(j)/6.0
					var a: float=u*PI*1.6+t*5.0+float(i)*PI
					path.append(center+Vector3(cos(a)*size_value*0.35,(u-0.4)*size_value,sin(a)*size_value*0.35))
				tube(path,0.018,light_ink(opacity*0.75),true,3)
		"dark":
			crescent(center,axis,size_value*0.5,size_value*0.16,spin+t*3.0,opacity,str(recipe.palette[0]),PI*1.1)
		"steel":
			for i in range(3):
				var direction: Vector3=(side*(float(i)-1.0)+Vector3.UP*0.5).normalized()
				shard(center+direction*size_value*0.4,size_value*0.35,size_value*0.045,direction,spin+float(i),light_ink(opacity))
		"dragon":
			for i in range(3):
				var a: float=t*5.0+float(i)*TAU/3.0
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)+axis*0.2).normalized()
				shard(center+direction*size_value*0.3,size_value*0.5,size_value*0.09,direction,a,ink(opacity))
		"flying":
			crescent(center,axis,size_value*0.6,0.025,spin+t*3.0,opacity*0.65,str(recipe.palette[1]),PI*1.4)
		"bug":
			for sign_value in [-1.0,1.0]:
				var p: Vector3=center+side*float(sign_value)*size_value*0.25
				r._tri(p,p+side*float(sign_value)*size_value*0.38+Vector3.UP*size_value*0.25,p+axis*size_value*0.25,light_ink(opacity))
		"fairy":
			for i in range(3):
				var a: float=t*4.0+float(i)*TAU/3.0
				r._thought_glint(center+(side*cos(a)+Vector3.UP*sin(a))*size_value*0.45,size_value*0.12,a,opacity)
		"normal","fighting":
			for i in range(3):
				var p: Vector3=center+side*(float(i)-1.0)*size_value*0.25
				tube([p-axis*size_value*0.4,p],0.009,light_ink(opacity*0.7),true,3)

func fist(center: Vector3, opacity: float, size_value: float = 1.0) -> void:
	var basis:=Basis(Quaternion(Vector3.FORWARD,r.readable_axis(center,axis)))*Basis(Vector3.FORWARD,spin*0.15)
	r._globe(center,Vector3(0.18,0.15,0.12)*size_value,ink(opacity),0.0,8,basis)
	for i in range(4):
		var p: Vector3=center+basis*(Vector3((float(i)-1.5)*0.075,0.10,-0.06)*size_value)
		r._globe(p,Vector3(0.055,0.075,0.065)*size_value,light_ink(opacity),0.0,6,basis)
	r._globe(center+basis*Vector3(-0.16,-0.05,-0.02)*size_value,Vector3(0.07,0.10,0.07)*size_value,ink(opacity),0.0,6,basis)

func seed_mesh(center: Vector3, opacity: float) -> void:
	var basis:=Basis(Vector3.UP,spin+t*4.0)
	r._globe(center,Vector3(0.10,0.14,0.08)*size_scale,fade("#a6a16d",opacity),0.0,8,basis)
	r._leaf(center+Vector3.UP*0.08,axis.rotated(Vector3.UP,0.4),0.16,0.08,spin,opacity)

func projectile(center: Vector3, opacity: float) -> void:
	match family:
		"fire":
			if motif in ["blast","blastburn"]:
				for i in range(5):
					var a: float=float(i)*TAU/5.0+spin
					r._flame(center,(side*cos(a)+Vector3.UP*sin(a)).normalized(),0.42*size_scale,0.13,float(i)+t,opacity)
			else:r._flame(center-axis*0.18,axis,0.45*size_scale,0.18,spin+t,opacity)
		"water":
			if motif in ["bubble","bubblebeam"]:
				r._globe(center,Vector3.ONE*0.18*size_scale,light_ink(opacity*0.6),t,10)
				r.cast_layer=2.0;r._arc(center,0.17*size_scale,0.015,r.readable_axis(center,axis),spin,PI*1.4,light_ink(opacity*0.75),16);r.cast_layer=1.0
			elif motif=="ink":
				r.cast_layer=3.0;r._globe(center,Vector3.ONE*0.22*size_scale,fade("#292638",opacity),t,10);r.cast_layer=1.0
			else:r._globe(center,Vector3(0.17,0.15,0.25)*size_scale,ink(opacity),t,10,Basis(Quaternion(Vector3.FORWARD,axis)))
		"electric":
			if motif in ["sky","short","spark","wave","burst","room"]:
				if motif=="sky":r._bolt(center+Vector3.UP*1.6,center,float(recipe.seed),0.035,opacity,2)
				else:r._bolt(source,center,float(recipe.seed),0.025,opacity,2)
			else:
				r._globe(center,Vector3.ONE*0.18*size_scale,ink(opacity*0.45),t,8)
				family_motif(center,0.48,opacity)
		"grass":
			if motif in ["bullet","leech","worry","bomb"]:seed_mesh(center,opacity)
			elif motif in ["razor","magic","petal","blade","storm"]:
				r._leaf(center,axis,0.46*size_scale,0.20*size_scale,spin+t*7.0,opacity)
			else:
				r._globe(center,Vector3.ONE*0.15*size_scale,ink(opacity),t,8)
				family_motif(center,0.43,opacity)
		"ice":shard(center,0.42*size_scale,0.095,axis,spin+t*3.0,light_ink(opacity))
		"ground","rock":r._boulder(center,0.18*size_scale,spin+t*8.0,opacity)
		"poison":
			r._globe(center,Vector3(0.18,0.22,0.18)*size_scale,ink(opacity),t,10)
			for i in range(2):r._globe(center+side*(float(i)-0.5)*0.19,Vector3.ONE*0.09,light_ink(opacity*0.8),float(i),6)
		"psychic":
			r.cast_layer=0.0;r._globe(center,Vector3.ONE*0.20*size_scale,ink(opacity*0.7),t,10);r.cast_layer=1.0
			r._arc(center,0.25*size_scale,0.018,Vector3(0.4,0.7,0.2).normalized(),t*5.0,TAU,light_ink(opacity),18)
		"ghost":
			r._globe(center,Vector3.ONE*0.20*size_scale,fade("#322a46",opacity),t,10)
			family_motif(center,0.45,opacity)
		"dragon":
			shard(center,0.44*size_scale,0.15,axis,spin+t*5.0,ink(opacity))
			family_motif(center,0.35,opacity)
		"dark":
			crescent(center,axis,0.25*size_scale,0.14,spin+t*5.0,opacity,str(recipe.palette[0]),PI*1.65)
			r._globe(center,Vector3.ONE*0.11,ink(opacity),t,8)
		"steel":shard(center,0.35*size_scale,0.12,axis,spin+t*7.0,light_ink(opacity))
		"flying":crescent(center,axis,0.34*size_scale,0.12,spin+t*4.0,opacity,str(recipe.palette[1]),PI*1.4)
		"bug":
			shard(center,0.36*size_scale,0.08,axis,spin,ink(opacity))
			family_motif(center,0.35,opacity)
		"fairy":
			r._thought_glint(center,0.22*size_scale,spin+t*3.0,opacity)
			crescent(center,axis,0.27,0.08,-spin-t*3.0,opacity*0.7,str(recipe.palette[1]),PI*1.4)
		"normal","fighting":
			if motif in ["egg","present","gift","barrage"]:
				r._globe(center,Vector3(0.15,0.20,0.15)*size_scale,light_ink(opacity),spin,10)
			else:
				r._globe(center,Vector3.ONE*0.19*size_scale,ink(opacity),spin,10)
				for i in range(2):r._arc(center,0.21*size_scale,0.025,Vector3(0.6,0.4,float(i)*0.5+0.3).normalized(),t*6.0+float(i)*PI,PI*1.5,light_ink(opacity),16)

func stream(opacity: float) -> void:
	var count: int=maxi(3,roundi(7.0*r.active_quality_scale))
	if family=="fire":
		for i in range(count):
			var f: float=(float(i)+0.5)/float(count)*head
			var p: Vector3=r._point(points,f)+side*sin(f*12.0-t*9.0+spin)*0.06
			r._flame(p-axis*0.10,(axis+Vector3.UP*0.15).normalized(),0.48*size_scale,0.14+f*0.11,float(i)+spin,opacity)
	elif family=="water" and not motif in ["bubblebeam","bubble","ink"]:
		var path: Array[Vector3]=[]
		for i in range(14):
			var f: float=head*float(i)/13.0
			path.append(r._point(points,f)+side*sin(f*10.0-t*17.0+spin)*0.045)
		tube(path,0.10*size_scale,ink(opacity),false,8)
		r.cast_layer=2.0
		for i in range(5):
			var f: float=head*(float(i)+0.5)/5.0
			r._arc(r._point(points,f),0.11*size_scale,0.014,axis,t*9.0+f*8.0,PI*1.2,light_ink(opacity*0.7),10)
		r.cast_layer=1.0
	elif family=="electric":r._bolt(source,r._point(points,head),float(recipe.seed),0.025*size_scale,opacity,3)
	elif family=="psychic":
		for strand in range(2):
			var path: Array[Vector3]=[]
			for i in range(15):
				var f: float=head*float(i)/14.0
				var a: float=f*TAU*1.5-t*7.0+float(strand)*PI+spin
				path.append(r._point(points,f)+(side*cos(a)+Vector3.UP*sin(a))*0.09)
			tube(path,0.025,light_ink(opacity),false,4)
	else:
		for i in range(count):
			var f: float=head*(float(i)+0.5)/float(count)
			var p: Vector3=r._point(points,f)
			if family in ["normal","fighting"]:
				var a: float=float(i)*1.9+t*8.0
				r._arc(p,0.13*size_scale+f*0.08,0.022,axis,a,PI*1.7,light_ink(opacity),12)
				if i>0:tube([r._point(points,head*(float(i)-0.5)/float(count)),p],0.025*size_scale,ink(opacity),false,4)
			else:projectile(p,opacity)

func glyph_arrow(center: Vector3, up_value: bool, opacity: float) -> void:
	var direction: Vector3=Vector3.UP if up_value else Vector3.DOWN
	var normal: Vector3=r.readable_axis(center,axis)
	var tangent: Vector3=r._side(normal)
	tube([center-direction*0.15,center+direction*0.12],0.025,light_ink(opacity),false,4)
	r._tri(center+direction*0.24,center+direction*0.06-tangent*0.11,center+direction*0.06+tangent*0.11,light_ink(opacity))
	r._tri(center+direction*0.24-normal*0.025,center+direction*0.06+tangent*0.11,center+direction*0.06-tangent*0.11,ink(opacity))

func note(center: Vector3, opacity: float, sleep_value: bool = false) -> void:
	var normal: Vector3=r.readable_axis(center,axis)
	var tangent: Vector3=r._side(normal)
	if sleep_value:
		tube([center-tangent*0.10+Vector3.UP*0.13,center+tangent*0.10+Vector3.UP*0.13,center-tangent*0.10-Vector3.UP*0.12,center+tangent*0.10-Vector3.UP*0.12],0.018,light_ink(opacity),false,4)
	else:
		r._globe(center-tangent*0.04,Vector3(0.08,0.055,0.045),ink(opacity),spin,8)
		tube([center,center+Vector3.UP*0.27,center+Vector3.UP*0.23+tangent*0.12],0.018,light_ink(opacity),false,4)

func focus_glyph(center: Vector3, radius: float, opacity: float) -> void:
	var normal: Vector3=r.readable_axis(center,axis)
	var tangent: Vector3=r._side(normal)
	var vertical: Vector3=normal.cross(tangent).normalized()
	for i in range(4):
		var a: float=float(i)*PI*0.5
		var direction: Vector3=tangent*cos(a)+vertical*sin(a)
		var cross_direction: Vector3=-tangent*sin(a)+vertical*cos(a)
		var p: Vector3=center+direction*radius
		tube([p-cross_direction*0.055,p,p+direction*0.08],0.015,light_ink(opacity),false,4)
	r._arc(center,radius*0.62,0.014,normal,spin+t*3.0,PI*1.4,ink(opacity),18)

# Lock plates converge around a disabled action. Cleansing motes peel outward.
func seal_or_cleanse(center: Vector3, phase: float, opacity: float) -> void:
	var opening: bool = form == "cleanse"
	var radius: float = lerpf(0.15,0.47,phase) if opening else lerpf(0.46,0.22,phase)
	for i in range(3):
		var angle: float = TAU*float(i)/3.0 + spin
		var radial := Vector3(cos(angle),0,sin(angle))
		var anchor := center + radial*radius
		if opening:
			var lift := Vector3.UP*phase*0.48
			shard(anchor+lift,0.20,0.045,Vector3.UP+radial*0.4,angle,light_ink(opacity))
		else:
			r._arc(anchor,0.16,0.038,axis,angle,PI*1.2,light_ink(opacity),12)
			shard(anchor,0.18,0.054,-radial,angle,ink(opacity))

func status_cast() -> void:
	var center: Vector3=source if str(recipe.pattern)=="self" else r._point(points,head)
	var opacity: float=tail
	match form:
		"seal","cleanse":
			seal_or_cleanse(center,head,opacity)
		"focus":
			focus_glyph(center,0.23+head*0.06,opacity)
		"drum":
			var p: Vector3=source+Vector3.UP*0.12
			r._globe(p,Vector3(0.19,0.14,0.15),ink(opacity),spin,10)
			r._arc(p+Vector3.UP*0.13,0.18,0.035,Vector3.UP,spin,TAU,light_ink(opacity),18)
			for sign_value in [-1.0,1.0]:
				var end: Vector3=p+side*float(sign_value)*0.12+Vector3.UP*(0.19+0.08*sin(t*18.0+float(sign_value)))
				tube([end+side*float(sign_value)*0.12+Vector3.UP*0.14,end],0.014,light_ink(opacity),false,4)
		"heal","boost","mark","gaze","copy","shield":
			if form=="shield":
				r.cast_layer=0.0;r._globe(source+Vector3.UP*0.05,Vector3(0.40,0.48,0.30)*size_scale,ink(opacity*0.35),spin,10);r.cast_layer=1.0
			elif form=="gaze":
				var normal: Vector3=r.readable_axis(center,axis)
				crescent(center,normal,0.20,0.05,0.0,opacity,str(recipe.palette[1]),PI*1.3)
				crescent(center,normal,0.20,0.05,PI,opacity,str(recipe.palette[1]),PI*1.3)
				r._globe(center,Vector3.ONE*0.05,ink(opacity),0,6)
			elif form=="copy":
				for sign_value in [-1.0,1.0]:
					var p: Vector3=center+side*float(sign_value)*0.18
					shard(p,0.29,0.08,Vector3.UP,spin,light_ink(opacity*0.7))
			else:
				r._arc(center,0.28*size_scale,0.025,Vector3.UP,spin+t*5.0,PI*1.6,light_ink(opacity*0.75),18)
			family_motif(center,0.30,opacity*0.6)
		"song","sleep":
			for i in range(3):
				var f: float=(float(i)+0.5)/3.0*head
				var p: Vector3=r._point(points,f)+Vector3.UP*(0.06+float(i)*0.09)+side*sin(t*4.0+float(i))*0.06
				note(p,opacity,form=="sleep")
		"sound":
			for i in range(4):
				var f: float=(float(i)+0.5)/4.0*head
				r._arc(r._point(points,f),0.12+f*0.35,0.027,axis,spin,TAU,light_ink(opacity*(1.0-f*0.5)),18)
		"cloud":
			for i in range(5):
				var a: float=float(i)*TAU/5.0+spin+t*2.0
				var p: Vector3=center+Vector3(cos(a),0.2+sin(a)*0.1,sin(a))*0.30
				r._globe(p,Vector3.ONE*(0.12+head*0.09),ink(opacity*0.22),a,8)
		"weather":
			var sky: Vector3=source+Vector3.UP*1.1
			if str(recipe.weather)=="sun" or motif=="sun":
				r._globe(sky,Vector3.ONE*0.20,light_ink(opacity),spin,10)
				for i in range(8):
					var a: float=float(i)*TAU/8.0+t
					shard(sky+(side*cos(a)+Vector3.UP*sin(a))*0.30,0.15,0.025,side*cos(a)+Vector3.UP*sin(a),a,light_ink(opacity))
			else:
				for i in range(7):
					var a: float=float(i)*2.3+spin
					var p: Vector3=sky+Vector3(sin(a)*0.6,-fposmod(t*1.7+float(i)*0.17,1.0),cos(a)*0.5)
					if family=="ice":shard(p,0.11,0.035,Vector3.DOWN,a,light_ink(opacity))
					else:tube([p+Vector3.UP*0.12,p],0.012,light_ink(opacity*0.75),true,3)
		"swap","teleport":
			for endpoint in [source,destination]:
				r._arc(endpoint,0.35,0.04,Vector3.UP,t*5.0+spin,TAU,light_ink(opacity),20)
			if form=="swap":
				for sign_value in [-1.0,1.0]:
					var u: float=head if sign_value>0.0 else 1.0-head
					var p: Vector3=r._point(points,u)+side*float(sign_value)*0.12
					shard(p,0.20,0.045,axis*float(sign_value),spin,light_ink(opacity))
		"trap":
			var ground:=Vector3(destination.x,0.08,destination.z)
			for i in range(4):
				var a: float=float(i)*TAU/4.0+spin
				shard(ground+Vector3(cos(a),0,sin(a))*0.26,0.26*head,0.055,Vector3.UP,a,ink(opacity))
		"splash":
			for i in range(3):r._arc(Vector3(source.x,0.10+float(i)*0.04,source.z),0.16+head*0.25+float(i)*0.07,0.018,Vector3.UP,spin,TAU,light_ink(opacity*0.45),16)

func common_cast() -> void:
	var center: Vector3=r._point(points,head)
	var opacity: float=tail
	match form:
		"punch":
			fist(center,opacity,0.75*size_scale)
			family_motif(center-axis*0.10,0.28*size_scale,opacity*0.7)
		"kick":
			foot(center+Vector3.UP*sin(head*PI)*0.1,axis,spin*0.2,opacity,str(recipe.palette[0]))
			family_motif(center-axis*0.10,0.30,opacity*0.7)
		"bite":
			jaw(center,0.12*(1.0-head),opacity,0.75*size_scale)
			family_motif(center,0.25,opacity*0.6)
		"claw":
			for i in range(3):
				var p: Vector3=center+side*(float(i)-1.0)*0.13
				crescent(p,axis,0.29*size_scale,0.045,spin*0.2+0.55,opacity,str(recipe.palette[1]),PI*0.9)
			family_motif(center,0.24,opacity*0.5)
		"slash":
			crescent(center,axis,0.40*size_scale,0.12,spin*0.2+t*2.5,opacity,str(recipe.palette[1]))
			family_motif(center-axis*0.05,0.25,opacity*0.65)
		"thorn":
			shard(center,0.47*size_scale,0.085,axis,spin+t*4.0,light_ink(opacity))
			family_motif(center-axis*0.10,0.26,opacity*0.5)
		"slam":
			var p: Vector3=center+Vector3.UP*sin(head*PI)*0.38
			if family in ["rock","ground"]:r._boulder(p,0.26*size_scale,t*8.0,opacity)
			else:
				box(p,Vector3(0.22,0.30,0.16)*size_scale,Basis(Vector3.UP,spin+t*4.0),ink(opacity))
				tube([p-Vector3.UP*0.28,p+Vector3.UP*0.12],0.04,light_ink(opacity),false,5)
			family_motif(p,0.28,opacity*0.6)
		"dash","roll":
			if form=="roll" and family in ["rock","ground"]:r._boulder(center+Vector3.UP*0.08,0.28*size_scale,t*14.0,opacity)
			else:
				for i in range(4):
					var p: Vector3=center+side*(float(i)-1.5)*0.12+Vector3.UP*(0.03+float(i%2)*0.14)
					tube([p-axis*0.50,p-axis*0.08],0.015,light_ink(opacity*0.75),true,3)
			if form=="roll":r._arc(center,0.25*size_scale,0.06,axis,t*10.0+spin,TAU,light_ink(opacity),20)
			family_motif(center,0.40,opacity)
		"lash","bind":
			for strand in range(2):
				var path: Array[Vector3]=[]
				for i in range(16):
					var f: float=float(i)/15.0
					var p: Vector3=r._point(points,f*head)+side*sin(f*7.0-t*8.0+float(strand)*PI+spin)*0.18*sin(f*PI)+Vector3.UP*sin(f*PI)*0.18
					path.append(p)
				tube(path,0.025 if family=="bug" else 0.045,ink(opacity),true,5)
				if family=="grass":
					for i in range(3,15,4):r._leaf(path[i],(side+Vector3.UP*0.4).normalized(),0.21,0.10,float(i)+t,opacity)
		"beam":stream(opacity)
		"orb","volley":
			var count: int=int(recipe.count) if form=="volley" and not bool(recipe.get("multi",false)) else 1
			for i in range(count):
				var p: Vector3=center+side*(float(i)-float(count-1)*0.5)*0.17
				if family in ["rock","ground","poison"]:p.y+=sin(head*PI)*0.40
				projectile(p,opacity)
		"wave","vortex","eruption":
			if form=="eruption":
				for i in range(4):
					var f: float=head*(float(i)+0.5)/4.0
					var p: Vector3=r._point(points,f);p.y=0.10
					tube([p-side*0.14,p+side*0.14+axis*0.08],0.015,ink(opacity),true,3)
			elif form=="vortex":
				var path: Array[Vector3]=[]
				for i in range(24):
					var u: float=float(i)/23.0
					var a: float=u*TAU*1.75+t*7.0+spin
					path.append(center+Vector3(cos(a)*(0.10+u*0.25),(u-0.4)*0.65,sin(a)*(0.10+u*0.25)))
				tube(path,0.025,light_ink(opacity),false,4)
				family_motif(center,0.50,opacity)
			else:
				for i in range(3):
					var f: float=(float(i)+0.5)/3.0*head
					var p: Vector3=r._point(points,f)
					if family=="water":
						var path: Array[Vector3]=[]
						for j in range(12):
							var u: float=(float(j)/11.0-0.5)*PI
							path.append(p+side*sin(u)*0.55+Vector3.UP*cos(u)*0.32)
						tube(path,0.095,ink(opacity),false,6)
					else:crescent(p,axis,0.28+f*0.25,0.06,spin,opacity*0.7,str(recipe.palette[1]),PI*1.4)
					family_motif(p,0.35,opacity*0.7)
		"drain":
			var pulse: Vector3=r._point(points,head)
			family_motif(pulse,0.36*size_scale,opacity)
			if t>=impact and confirmed_hit:
				for i in range(4):
					var u: float=clampf(age*1.5-float(i)*0.12,0.0,1.0)
					var p: Vector3=destination.lerp(source,u)+side*sin(u*PI)*0.15+Vector3.UP*sin(u*PI)*0.20
					r._globe(p,Vector3.ONE*0.045,light_ink(1.0-age),float(i),6)
		_:status_cast()

func common_impact(target: Vector3) -> void:
	var opacity: float=1.0-age
	var center: Vector3=target
	if form=="splash":return
	if form in ["seal","cleanse"]:
		seal_or_cleanse(center,age,opacity)
		return
	if form=="focus":
		focus_glyph(center,0.30+age*0.15,opacity)
		return
	if form=="drum":
		for i in range(3):glyph_arrow(center+side*(float(i)-1.0)*0.20+Vector3.UP*age*0.35,true,opacity)
		r._arc(center,0.25+age*0.6,0.035,Vector3.UP,spin,TAU,light_ink(opacity),20)
		return
	if form=="weather":
		var sky: Vector3=center+Vector3.UP*1.0
		if str(recipe.weather)=="sun" or motif=="sun":
			r._globe(sky,Vector3.ONE*(0.22+age*0.1),fade("#ffe2a3",opacity),spin,10)
			for i in range(8):
				var a: float=float(i)*TAU/8.0+spin+age
				shard(sky+(side*cos(a)+Vector3.UP*sin(a))*0.36,0.18,0.026,side*cos(a)+Vector3.UP*sin(a),a,fade("#fff1c9",opacity))
		else:
			for i in range(3):r._globe(sky+side*(float(i)-1.0)*0.17,Vector3(0.25,0.14,0.19),ink(opacity*0.35),float(i),8)
			for i in range(7):
				var a: float=float(i)*2.1+spin
				var p: Vector3=sky+side*sin(a)*0.5-Vector3.UP*fposmod(age*1.6+float(i)*0.13,1.0)
				if family=="ice":shard(p,0.13,0.04,Vector3.DOWN,a,light_ink(opacity))
				elif family=="ground" or family=="rock":r._globe(p,Vector3.ONE*0.10,ink(opacity*0.3),a,6)
				else:tube([p+Vector3.UP*0.13,p],0.013,light_ink(opacity),true,3)
		return
	if form=="cloud":
		for i in range(5):
			var a: float=float(i)*TAU/5.0+spin+age
			var p: Vector3=center+Vector3(cos(a),0.10+age*0.4,sin(a))*(0.20+age*0.35)
			r._globe(p,Vector3.ONE*(0.15+age*0.14),ink(opacity*0.25),a,8)
		if family=="grass":family_motif(center,0.4,opacity*0.6)
		return
	if form=="heal":
		for i in range(3):
			var p: Vector3=center+side*(float(i)-1.0)*0.18+Vector3.UP*(age*0.50+float(i)*0.09)
			tube([p-Vector3.UP*0.08,p+Vector3.UP*0.08],0.025,fade("#b5edb1",opacity),false,4)
			tube([p-side*0.07,p+side*0.07],0.025,fade("#e7ffcc",opacity),false,4)
		family_motif(center,0.45,opacity*0.7)
		return
	if form=="boost":
		for i in range(3):glyph_arrow(center+side*(float(i)-1.0)*0.18+Vector3.UP*age*0.35,true,opacity)
		return
	if form in ["song","sleep"]:
		for i in range(3):note(center+Vector3.UP*(0.12+age*0.55)+side*(float(i)-1.0)*0.18,opacity,form=="sleep")
		return
	if form=="shield":
		r.cast_layer=0.0;r._globe(center,Vector3(0.48,0.57,0.36)*(1.0+age*0.1),ink(opacity*0.4),spin,10);r.cast_layer=1.0
		for i in range(3):r._arc(center,0.44+float(i)*0.04,0.02,Vector3(0.2+float(i)*0.2,0.7,0.4).normalized(),spin+age*2.0,PI*1.5,light_ink(opacity),16)
		return
	if form in ["mark","gaze","copy","swap","teleport","trap"]:
		status_cast_at_target(center,opacity)
		return
	if form=="bind":
		var path: Array[Vector3]=[]
		for i in range(25):
			var u: float=float(i)/24.0
			var a: float=u*TAU*2.0+spin+age
			path.append(center+Vector3(cos(a)*0.35,(u-0.5)*0.65,sin(a)*0.35))
		tube(path,0.025,light_ink(opacity),false,4)
		family_motif(center,0.40,opacity*0.7)
		return
	match family:
		"fire":
			for i in range(3):r._flame(center+side*(float(i)-1.0)*0.17,Vector3.UP,0.55+age*0.4,0.14,spin+float(i),opacity)
		"water":
			var ground:=Vector3(center.x,0.10,center.z)
			r.cast_layer=2.0;r._arc(ground,0.20+age*0.70,0.025,Vector3.UP,spin,TAU,light_ink(opacity),20);r.cast_layer=1.0
			for i in range(6):
				var a: float=float(i)*TAU/6.0+spin
				var p: Vector3=center+Vector3(cos(a),sin(age*PI)*0.6,sin(a))*(0.12+age*0.65)
				r._globe(p,Vector3(0.04,0.07,0.04),light_ink(opacity),a,6)
		"electric":
			for i in range(4):
				var a: float=float(i)*TAU/4.0+spin
				r._bolt(center,center+(side*cos(a)+Vector3.UP*sin(a))*(0.20+age*0.6),float(recipe.seed)+float(i),0.018,opacity,1)
		"grass":
			if form=="eruption" or motif in ["leech","roots","frenzy"]:
				for i in range(5):
					var a: float=float(i)*TAU/5.0+spin
					var p: Vector3=Vector3(center.x,0.08,center.z)+Vector3(cos(a),0,sin(a))*(0.20+age*0.55)
					tube([p,p+Vector3.UP*(0.25+age*0.4),p-axis*0.15+Vector3.UP*0.45],0.035,ink(opacity),true,4)
					r._leaf(p+Vector3.UP*0.3,Vector3(cos(a),0.4,sin(a)).normalized(),0.27,0.13,a,opacity)
			else:
				for i in range(5):
					var a: float=float(i)*TAU/5.0+spin+age*2.0
					r._leaf(center+(side*cos(a)+Vector3.UP*sin(a))*(0.16+age*0.55),(side*cos(a)+Vector3.UP*sin(a)).normalized(),0.25,0.12,a+t*4.0,opacity)
		"ice":frost(center,age,opacity)
		"ground","rock":
			fault(center,0.25+age*0.7,opacity,5)
			r.cast_layer=2.0;r._globe(Vector3(center.x,0.16+age*0.15,center.z),Vector3(0.5,0.16,0.5)*(0.5+age),fade("#b8a18a",opacity*0.20),spin,8);r.cast_layer=1.0
		"poison":
			r.cast_layer=2.0;r._soft_disc(Vector3(center.x,0.08,center.z),0.28+age*0.65,ink(opacity*0.7));r.cast_layer=1.0
			for i in range(5):
				var a: float=float(i)*TAU/5.0+spin
				r._globe(center+Vector3(cos(a),sin(age*PI)*0.5,sin(a))*(0.12+age*0.6),Vector3(0.055,0.09,0.055),ink(opacity),a,6)
		"psychic","ghost":
			r.cast_layer=0.0;r._globe(center,Vector3(0.4,0.48,0.4)*(0.7+age*0.55),ink(opacity*0.6),spin,10);r.cast_layer=1.0
			family_motif(center,0.45+age*0.2,opacity)
		"dragon":
			for i in range(5):
				var a: float=float(i)*TAU/5.0+spin
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)).normalized()
				shard(center+direction*(0.15+age*0.65),0.25,0.06,direction,a+t*4.0,light_ink(opacity))
		"dark":
			crescent(center,axis,0.28+age*0.4,0.12,spin+age*2.0,opacity,str(recipe.palette[0]),PI*1.4)
			family_motif(center,0.40+age*0.2,opacity)
		"steel":
			for i in range(7):
				var a: float=float(i)*TAU/7.0+spin
				var direction: Vector3=(side*cos(a)+Vector3.UP*sin(a)).normalized()
				var p: Vector3=center+direction*(0.12+age*0.65)
				tube([p-direction*0.13,p],0.009,fade("#fff3d4",opacity),true,3)
		"fairy":
			for i in range(6):
				var a: float=float(i)*TAU/6.0+spin+age*2.0
				r._thought_glint(center+(side*cos(a)+Vector3.UP*sin(a))*(0.15+age*0.6),0.07,a,opacity)
		"flying","bug","normal","fighting":
			crescent(center,axis,0.25+age*0.55,0.05,spin,opacity,str(recipe.palette[1]),PI*1.6)
			family_motif(center,0.35+age*0.3,opacity)
	if critical_hit:r._thought_glint(center,0.22*(1.0-age),spin,opacity)

func status_cast_at_target(center: Vector3, opacity: float) -> void:
	if form=="trap":
		for i in range(5):
			var a: float=float(i)*TAU/5.0+spin
			shard(Vector3(center.x,0.12,center.z)+Vector3(cos(a),0,sin(a))*0.26,0.28,0.06,Vector3.UP,a,ink(opacity))
	elif form=="gaze":
		for angle in [0.0,PI]:crescent(center,axis,0.28,0.05,float(angle),opacity,str(recipe.palette[1]),PI*1.2)
		r._globe(center,Vector3.ONE*0.07,ink(opacity),spin,8)
	else:
		for i in range(3):
			var normal: Vector3=Vector3(0.3+float(i)*0.2,0.8,0.4).normalized()
			r._arc(center,0.28+age*0.35+float(i)*0.04,0.025,normal,spin+age*3.0+float(i),PI*1.4,light_ink(opacity),16)
		if form=="copy":
			for sign_value in [-1.0,1.0]:shard(center+side*float(sign_value)*0.20,0.25,0.07,Vector3.UP,spin,ink(opacity))
		elif form=="mark":
			for i in range(3):glyph_arrow(center+side*(float(i)-1.0)*0.16-Vector3.UP*age*0.20,false,opacity)

func draw_common() -> void:
	if not impact_only:common_cast()
	if t>=impact:
		for target in targets.slice(0,4):common_impact(target)
