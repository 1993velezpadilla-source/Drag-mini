extends RefCounted

const Score = preload("res://combat_vfx_score.gd")
const Shape = Score.Shape
const Motion = Score.Motion
const Layout = Score.Layout

# Coordinates are lateral, vertical and forward in the cast's local frame.
static func stroke(motion: int, u: float) -> Vector3:
	var arch := sin(PI * u)
	match motion:
		Motion.BURST: return Vector3(u * 0.32, arch * 0.33, u * 0.25)
		Motion.CLOSE: return Vector3(0.45 * (1.0-u), arch * 0.12, 0.12*u)
		Motion.FALL: return Vector3(0.12*arch, 0.72*(1.0-u*u), 0.15*u)
		Motion.FAN: return Vector3(0.46*u, arch*0.16, 0.18*u)
		Motion.FOLD: return Vector3(0.32*arch, 0.25*(1.0-u), -0.12*arch)
		Motion.JET: return Vector3(0.0, 0.04*arch, -0.30*(1.0-u))
		Motion.ORBIT: return Vector3(cos(TAU*u)*0.34, 0.16*sin(TAU*u), sin(TAU*u)*0.29)
		Motion.PULSE: return Vector3(0.0, 0.10*arch, 0.16*sin(TAU*u))
		Motion.RETURN: return Vector3(0.24*arch, 0.29*arch, -0.22*u)
		Motion.RISE: return Vector3(0.10*arch, 0.58*u, 0.06*u)
		Motion.ROLL: return Vector3(0.0, 0.22*(1.0-cos(TAU*u)), 0.22*sin(TAU*u))
		Motion.SKIP: return Vector3(0.15*arch, 0.32*absf(sin(TAU*u))*(1.0-u*0.45), 0.20*u)
		Motion.SNAP: return Vector3(0.0, 0.10*arch, -0.18*arch+0.27*smoothstep(0.55,0.82,u))
		Motion.SPIRAL: return Vector3(cos(TAU*u*1.5)*0.24, 0.38*u, sin(TAU*u*1.5)*0.24)
		Motion.SWEEP: return Vector3(sin((u-0.5)*PI)*0.42, arch*0.27, arch*0.22)
		Motion.WAKE: return Vector3(0.07*arch, 0.07*arch, -0.55*(1.0-u))
	return Vector3.ZERO

static func draw(r, burst: Dictionary, t: float, peak: float, targets: Array) -> void:
	var id: String = burst.id
	var recipe: Dictionary = r.MOVE_STYLE[id]
	var score: Vector3i = Score.MOVES[id]
	var contact := t >= peak and not bool(burst.get("mesh_launch_only",false))
	# Launch and confirmed contact have independent clocks in live combat.
	if contact and (targets.is_empty() or recipe.form == "splash"): return
	if not contact and t >= peak: return
	var u := clampf((t-peak)/(1.0-peak) if contact else t/peak,0.0,1.0)
	var opacity := (1.0-smoothstep(0.52,1.0,u)) if contact else smoothstep(0.0,0.14,u)
	var points: Array = burst.points
	var axis: Vector3 = r._axis(points)
	var side: Vector3 = r._side(axis)
	var palette := Color(str(recipe.palette[0])).lerp(Color(str(recipe.palette[1])),0.52)
	var color := Color(palette,opacity*0.88)
	var accent_size := float(recipe.scale) * (0.26 if contact else 0.20)
	var radial: bool = recipe.pattern in ["self","room","floor","radius"]
	var travel := smoothstep(0.0,1.0,u)
	var origin: Vector3 = points[0] if radial else r._point(points,travel)
	r.cast_layer = 2.0 if recipe.family == "fire" else 1.0
	var sites: int = mini(4,targets.size()) if contact else 1
	for site in range(sites):
		if contact:
			origin = targets[site]
			if score.y == Motion.RETURN and recipe.drain: origin = origin.lerp(points[0],travel)
		# The sprite is alpha-cut and writes depth. Place the surface accent
		# on the visible side of the body while its underlying effect stays anchored.
		var visible_origin := origin
		if r.icon_camera_valid:
			visible_origin += origin.direction_to(r.icon_camera_position)*(0.39 if contact else 0.18)
		draw_group(r,score,visible_origin,axis,side,u,accent_size,color)

static func draw_group(r, score: Vector3i, origin: Vector3, axis: Vector3, side: Vector3, u: float, size: float, color: Color) -> void:
	var count := 1
	match score.z:
		Layout.PAIR: count = 2
		Layout.TRAIL, Layout.ARCH: count = 3
		Layout.CROWN: count = 5
	for i in range(count):
		var phase := maxf(0.0,u-i*0.12) if score.z==Layout.TRAIL else u
		var offset := stroke(score.y,phase)
		var angle := TAU*float(i)/count
		var spread := 0.16+0.16*sin(phase*PI)
		var local_side := side
		var local_axis := axis
		match score.z:
			Layout.PAIR:
				if i==1: local_side = -side
				offset.x += spread
			Layout.CROWN:
				local_side = side*cos(angle)+axis*sin(angle)
				local_axis = axis*cos(angle)-side*sin(angle)
				offset.x += spread
			Layout.ARCH:
				offset.x += float(i-1)*spread
				offset.y += spread*(1.0-absf(float(i-1)))
			Layout.TRAIL: offset.z -= 0.14*i
		var center := origin + local_side*offset.x + Vector3.UP*(offset.y+0.10) + local_axis*offset.z
		var width := size * (1.0-0.15*i if score.z==Layout.TRAIL else 1.0)
		if score.y==Motion.PULSE: width *= 0.75+0.55*sin(PI*phase)
		var roll := angle + (TAU*phase if score.y in [Motion.ROLL,Motion.ORBIT,Motion.SPIRAL] else 0.8*phase)
		draw_shape(r,score.x,center,local_axis,local_side,width,roll,color)

# A folded four-sided blade gives thin motifs a lit ridge at an oblique camera angle.
static func vane(r, base: Vector3, tip: Vector3, span: Vector3, ridge: Vector3, color: Color) -> void:
	var waist := base.lerp(tip,0.4)
	for sign_value in [-1.0,1.0]:
		var edge := waist+float(sign_value)*span
		var tint := color.lightened(0.18) if sign_value>0 else color.darkened(0.18)
		r._tri(base,edge,waist+ridge,tint)
		r._tri(edge,tip,waist+ridge,tint)
		r._tri(base,waist-ridge,edge,color)
		r._tri(edge,waist-ridge,tip,color)

static func draw_shape(r, shape: int, c: Vector3, axis: Vector3, side: Vector3, size: float, roll: float, color: Color) -> void:
	var up := Vector3.UP
	var raised := (axis*0.72+up*0.69).normalized()
	var p := size
	match shape:
		Shape.FLAME:
			r._flame(c-up*p*0.4,raised,p*2.3,p*0.52,roll,color.a)
		Shape.NEEDLE, Shape.THORN, Shape.SHARD:
			var dir := raised if shape==Shape.THORN else axis
			var half_width := p*(0.20 if shape==Shape.NEEDLE else 0.43)
			if shape==Shape.SHARD: dir = (raised+side*0.35).normalized()
			vane(r,c-dir*p,c+dir*p*1.8,side*half_width,up*half_width*0.65,color)
		Shape.FANG, Shape.CLAW:
			var teeth := 3 if shape==Shape.CLAW else 1
			for j in range(teeth):
				var root := c+side*p*(j-(teeth-1)*0.5)*0.8
				var bend := root+axis*p*0.64
				vane(r,root-up*p*0.2,bend+up*p,side*p*0.36,axis*p*0.24,color)
				vane(r,bend+up*p,bend+axis*p*0.72-up*p*0.32,side*p*0.19,up*p*0.14,color)
		Shape.FEATHER, Shape.LEAF, Shape.PETAL:
			var tip := c+raised*p*1.55
			var base := c-raised*p
			vane(r,base,tip,side*p*(0.76 if shape==Shape.PETAL else 0.50),up*p*0.22,color)
			if shape==Shape.FEATHER:
				for j in range(3):
					var quill := base.lerp(tip,0.25+j*0.19)
					vane(r,quill,quill+side*p*0.85+raised*p*0.5,up*p*0.14,axis*p*0.1,color)
			elif shape==Shape.LEAF:
				var midrib: Array[Vector3] = [base,tip]
				r._tube(midrib,p*0.095,color.lightened(0.28),true,3)
		Shape.BLADE, Shape.RIBBON, Shape.VEIL:
			var previous := c-side*p
			var segments := 6
			for j in range(1,segments+1):
				var v := float(j)/segments
				var height := sin(PI*v) if shape==Shape.BLADE else sin(TAU*v+roll)
				var next := c+side*(2.0*v-1.0)*p+up*height*p*0.6+axis*p*v*0.66
				var depth := axis*p*(0.78 if shape==Shape.VEIL else 0.35)
				r._quad(previous,next,next+depth,previous+depth,color)
				r._quad(previous+depth,next+depth,next+up*p*0.13,previous+up*p*0.13,color.lightened(0.18))
				previous = next
		Shape.RING:
			r._arc(c,p,p*0.26,raised,roll,TAU,color,16)
		Shape.PLATE:
			for j in range(6):
				var a := TAU*float(j)/6.0+roll*0.24
				var b := a+TAU/6.0
				var rim_a := c+p*(side*cos(a)+up*sin(a))
				var rim_b := c+p*(side*cos(b)+up*sin(b))
				r._tri(rim_a,rim_b,c+axis*p*0.45,color)
				r._tri(rim_b,rim_a,c-axis*p*0.28,color.darkened(0.22))
		Shape.SEED, Shape.DROP, Shape.SPORE:
			var stretch := Vector3(0.62,0.85,0.62) if shape==Shape.DROP else Vector3(0.82,0.57,0.70)
			r._globe(c,p*stretch,color,roll,6)
			if shape==Shape.DROP: vane(r,c,c+up*p*1.55,side*p*0.29,axis*p*0.27,color)
			elif shape==Shape.SPORE:
				r._globe(c+up*p*0.6+side*p*0.84,Vector3.ONE*p*0.36,color,roll,6)
				r._globe(c-up*p*0.45-side*p*0.9,Vector3.ONE*p*0.28,color,roll,6)
			else: vane(r,c+up*p*0.3,c+up*p*0.8+axis*p,side*p*0.18,up*p*0.12,color)
		Shape.BOLT:
			var channel: Array[Vector3] = [c-side*p,c-side*p*0.2+up*p*0.4,c+side*p*0.16-up*p*0.2,c+side*p]
			r._tube(channel,p*0.16,color,true,4)
		Shape.NOTE:
			r._globe(c,Vector3(0.65,0.43,0.48)*p,color,roll,6)
			var stem: Array[Vector3] = [c+side*p*0.35,c+side*p*0.35+up*p*1.65,c+side*p+up*p*1.25]
			r._tube(stem,p*0.13,color,false,4)
		Shape.STAR, Shape.SPARK:
			var rays := 5 if shape==Shape.STAR else 4
			for j in range(rays):
				var a := roll+TAU*float(j)/rays
				var dir := side*cos(a)+up*sin(a)
				vane(r,c,c+dir*p*1.22,(side*sin(a)-up*cos(a))*p*0.28,axis*p*0.28,color)
