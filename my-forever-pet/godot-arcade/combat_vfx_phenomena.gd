extends RefCounted
# Editable, deterministic surfaces evaluated from the existing cast clock.
# No physics, gameplay RNG, actor transforms, lights or child nodes are created.
const IDS: Array[String] = ["eos_053", "eos_308", "eos_129", "eos_219", "eos_162", "eos_291", "eos_262", "eos_157", "eos_278", "eos_230", "eos_292", "eos_276", "eos_522", "eos_517", "eos_272", "eos_041", "eos_519", "eos_524", "lib_fire_2", "alt_nova_wisp", "lib_fire_3", "lib_fire_1", "nova_bolt", "eos_052", "eos_149", "eos_047", "eos_223"]
const ART_DESIGNS: Dictionary = {"eos_053":"furnace_jet", "eos_308":"pressure_jet", "eos_129":"lightning_tree", "eos_219":"curling_surf", "eos_162":"turbulent_funnel", "eos_291":"burning_funnel", "eos_262":"sparking_ember_comet", "eos_157":"five_lobed_fireburst", "eos_278":"fractured_vent_columns", "eos_230":"rolling_heat_front", "eos_292":"forged_knuckle_burst", "eos_276":"sweeping_heel_inferno", "eos_522":"closing_ember_fangs", "eos_517":"comet_body_charge", "eos_272":"radial_fire_dome", "eos_041":"white_hot_thermal_release", "eos_519":"molten_floor_spatter", "eos_524":"orbiting_magma_cage", "lib_fire_2":"braided_fire_torrent", "alt_nova_wisp":"orbital_cinder_halo", "lib_fire_3":"inward_cinder_whirlpool", "lib_fire_1":"needle_ember_dart", "nova_bolt":"stellar_flare_lance", "eos_052":"rolling_flame_tire", "eos_149":"sacred_flame_wings", "eos_047":"closing_cinder_seal", "eos_223":"ascending_solar_corona"}
var r
var points: Array
var targets: Array
var t: float
var impact: float
var head: float
var after: float
var tail: float
var axis: Vector3
var side: Vector3
var source: Vector3
var destination: Vector3
var impact_only: bool

func draw(owner, burst: Dictionary, clock: float, peak: float, confirmed: Array) -> void:
	r = owner
	points = burst.points
	targets = [] if bool(burst.get("mesh_launch_only", false)) else confirmed
	t = clock; impact = peak
	head = r._travel(t, impact); after = r._after(t, impact); tail = r._tail(t, impact)
	axis = r._axis(points); side = r._side(axis)
	source = points[0]; destination = points[-1]
	impact_only = bool(burst.get("mesh_impact_only", false))
	match str(burst.id):
		"eos_053": furnace_jet()
		"eos_308": pressure_jet()
		"eos_129": lightning_tree()
		"eos_219": surf()
		"eos_162": tornado(false)
		"eos_291": tornado(true)
		"eos_262": ember_comet()
		"eos_157": fireburst()
		"eos_278": eruption_vents()
		"eos_230": heat_front()
		"eos_292": forged_knuckles()
		"eos_276": sweeping_heel()
		"eos_522": ember_fangs()
		"eos_517": comet_charge()
		"eos_272": blast_dome()
		"eos_041": thermal_release()
		"eos_519": molten_spatter()
		"eos_524": magma_cage()
		"lib_fire_2": braided_torrent()
		"alt_nova_wisp": cinder_halo()
		"lib_fire_3": cinder_whirlpool()
		"lib_fire_1": ember_dart()
		"nova_bolt": nova_lance()
		"eos_052": flame_wheel()
		"eos_149": sacred_flame()
		"eos_047": cinder_seal()
		"eos_223": solar_corona()

func tint(hex: String, opacity: float) -> Color:
	return r._fade(Color(hex), opacity)

func tube(path: Array[Vector3], radius: float, color: Color, sides: int = 5) -> void:
	r._tube(path, radius, color, true, sides)

func bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float) -> Vector3:
	var v: float = 1.0 - u
	return a*v*v*v + b*3.0*v*v*u + c*3.0*v*u*u + d*u*u*u

# A changing section swept around a curved centreline; continuous silhouette,
# smooth radial normals, multiple lobes and tapered tips replace chained globes.
func plume(path: Array[Vector3], radius: float, color: Color, seed_value: float, lobes: float = 3.0) -> void:
	if path.size() < 2: return
	var sides: int = maxi(5, roundi(12.0 * r.active_quality_scale))
	for row in range(path.size()-1):
		var u: float = float(row) / float(path.size()-1)
		var v: float = float(row+1) / float(path.size()-1)
		var tangent: Vector3 = (path[row+1]-path[row]).normalized()
		if tangent.length_squared() < 0.01: tangent = axis
		var lateral: Vector3 = r._side(tangent)
		var up: Vector3 = tangent.cross(lateral).normalized()
		var ra: float = radius * (0.28 + sin(u*PI)*0.65) * (1.0-u*0.84)
		var rb: float = radius * (0.28 + sin(v*PI)*0.65) * (1.0-v*0.84)
		for j in range(sides):
			var a: float = TAU * float(j) / float(sides)
			var b: float = TAU * float(j+1) / float(sides)
			var na: Vector3 = lateral*cos(a)+up*sin(a)
			var nb: Vector3 = lateral*cos(b)+up*sin(b)
			var wa: float = 1.0+0.19*sin(a*lobes+u*11.0-t*27.0+seed_value)
			var wb: float = 1.0+0.19*sin(b*lobes+u*11.0-t*27.0+seed_value)
			var wc: float = 1.0+0.19*sin(b*lobes+v*11.0-t*27.0+seed_value)
			var wd: float = 1.0+0.19*sin(a*lobes+v*11.0-t*27.0+seed_value)
			r._smooth_quad(path[row]+na*ra*wa, path[row]+nb*ra*wb,
				path[row+1]+nb*rb*wc, path[row+1]+na*rb*wd,
				na,nb,nb,na,color,u,v)

# A19 / Fire: continuous turbulent jet, distinct ignition, rolling flame front,
# hot filaments and rising embers. Confirmed dissipation is independent of turns.
func furnace_jet() -> void:
	if not impact_only:
		var rows: int = maxi(9, roundi(16.0*r.active_quality_scale))
		var ignition: float = smoothstep(0.0,0.16,head)
		for layer in range(3):
			var path: Array[Vector3] = []
			for i in range(rows+1):
				var u: float = float(i)/float(rows)
				var f: float = u*head
				var twist: float = u*8.0-t*13.0+float(layer)*2.1
				path.append(r._point(points,f)+side*sin(twist)*(0.02+u*0.12)+Vector3.UP*(sin(twist*1.3)*u*0.08+u*u*0.17))
			r.cast_layer = 0.5 if layer==0 else 1.0 if layer==1 else 1.25
			plume(path, (0.44 if layer==0 else 0.32 if layer==1 else 0.13)*ignition,
				tint("#ea4114" if layer==0 else "#ff972a" if layer==1 else "#fff5c9",tail*(0.76 if layer==0 else 0.95)),float(layer), 3.0+float(layer))
		r.cast_layer = 1.0
		for i in range(4):
			var f: float = (float(i)+0.5)/4.0*head
			var base: Vector3 = r._point(points,f)
			var tongue: Array[Vector3] = []
			for j in range(6):
				var u: float = float(j)/5.0
				tongue.append(base+axis*u*0.38+side*sin(u*4.0+t*11.0+float(i))*u*0.19+Vector3.UP*u*u*0.35)
			plume(tongue,0.16*ignition,tint("#ffd278",tail*0.82),float(i)+4.0)
		r.cast_layer = 2.0
		for i in range(8):
			var f: float = fposmod(float(i)*0.173+t*1.4,1.0)*head
			var p: Vector3 = r._point(points,f)+side*sin(float(i)*2.4)*0.27*f+Vector3.UP*(0.08+f*0.30)
			tube([p-axis*0.13-Vector3.UP*0.05,p],0.012,tint("#ffdb8b",tail*ignition),3)
	if t >= impact:
		for center in targets.slice(0,3):
			var heat: float = 1.0-smoothstep(0.20,1.0,after)
			# The impact has height and direction, not just a flat floor ring.
			r.cast_layer = 1.0
			for i in range(5):
				var a: float = float(i)*TAU/5.0+after*1.7
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var path: Array[Vector3] = [center+radial*0.08, center+radial*(0.19+after*0.23)+Vector3.UP*0.32, center+radial*(0.36+after*0.38)+Vector3.UP*(0.72+after*0.18)]
				plume(path,0.21*heat,tint("#ff9d2d",heat),a,4.0)
			r.cast_layer = 2.0
			ground_ring(center,0.20+after*0.53,0.045,tint("#f39839",heat*0.62))
			for i in range(8):
				var a: float = float(i)*TAU/8.0+after*0.8
				var p: Vector3 = center+Vector3(cos(a),0.35+after*0.65,sin(a))*(0.23+after*0.55)
				tube([p-Vector3.UP*0.13,p],0.014*heat,tint("#ffd48a",heat),3)
	r.cast_layer = 1.0

func pressure_jet() -> void:
	if not impact_only:
		var path: Array[Vector3] = []
		var rows: int = maxi(10, roundi(26.0*r.active_quality_scale))
		for i in range(rows+1):
			var u: float = float(i)/float(rows)
			path.append(r._point(points,u*head)+side*sin(u*21.0-t*23.0)*0.016+Vector3.UP*cos(u*17.0-t*19.0)*0.014)
		r.cast_layer = 1.0
		# Smooth pressure tube: asymmetric ellipse, no disconnected solid balls.
		water_tube(path,0.085,tail)
		r.cast_layer = 2.0
		for strand in range(2):
			var foam: Array[Vector3] = []
			for i in range(rows+1):
				var u: float = float(i)/float(rows)
				var a: float = u*8.0-t*15.0+float(strand)*PI
				foam.append(path[i]+(side*cos(a)+axis.cross(side)*sin(a))*0.08)
			tube(foam,0.006,tint("#dcffff",tail*0.65),3)
	if t >= impact:
		for target in targets.slice(0,3):
			water_impact(target,0.70)
	r.cast_layer = 1.0

func water_tube(path: Array[Vector3], radius: float, opacity: float) -> void:
	var slices: int = maxi(8, roundi(16.0*r.active_quality_scale))
	for row in range(path.size()-1):
		var u: float = float(row)/float(path.size()-1)
		var v: float = float(row+1)/float(path.size()-1)
		var tangent: Vector3 = (path[row+1]-path[row]).normalized()
		if tangent.length_squared()<0.01: tangent=axis
		var lateral: Vector3 = r._side(tangent)
		var up: Vector3 = tangent.cross(lateral)
		for j in range(slices):
			var a: float = TAU*float(j)/float(slices)
			var b: float = TAU*float(j+1)/float(slices)
			var na: Vector3 = lateral*cos(a)+up*sin(a)
			var nb: Vector3 = lateral*cos(b)+up*sin(b)
			var ra: float = radius*(1.0+0.065*sin(u*28.0-t*22.0))
			var rb: float = radius*(1.0+0.065*sin(v*28.0-t*22.0))
			r._smooth_quad(path[row]+na*ra,path[row]+nb*ra,path[row+1]+nb*rb,path[row+1]+na*rb,na,nb,nb,na,tint("#21afd1",opacity*0.88),u,v)

func wave_point(u: float, v: float, center: Vector3, swell: float) -> Vector3:
	var cross_section: Vector3
	if v < 0.65:
		cross_section = bezier(Vector3(-0.80,0.01,0),Vector3(-0.30,0.02,0),Vector3(-0.50,0.95,0),Vector3(0.10,0.98,0),v/0.65)
	else:
		cross_section = bezier(Vector3(0.10,0.98,0),Vector3(0.53,1.02,0),Vector3(0.68,0.77,0),Vector3(0.40,0.62,0),(v-0.65)/0.35)
	var edge: float = 0.76+0.24*cos(u*PI*0.5)
	var ripple: float = sin(u*11.0+v*7.0-t*18.0)*0.025*sin(v*PI)
	return center+side*u*0.57+axis*(cross_section.x*0.70+ripple)+Vector3.UP*(cross_section.y*swell*edge+ripple)

func wave_normal(u: float, v: float, center: Vector3, swell: float) -> Vector3:
	var lateral: Vector3 = wave_point(u+0.006,v,center,swell)-wave_point(u-0.006,v,center,swell)
	var vertical: Vector3 = wave_point(u,v+0.006,center,swell)-wave_point(u,v-0.006,center,swell)
	return lateral.cross(vertical).normalized()

func wave_inner_point(u: float, v: float, center: Vector3, swell: float, outer: Vector3, normal: Vector3) -> Vector3:
	if v>=0.65:
		return outer-normal*0.035*swell
	# A filled lower wedge supports the thin curling lip; the previous whole
	# wave was just two nearly parallel skins, so its side silhouette read flat.
	var section: Vector3 = bezier(Vector3(-0.80,0.015,0),Vector3(0.15,0.015,0),Vector3(0.11,0.73,0),Vector3(0.12,0.94,0),v/0.65)
	var edge: float = 0.76+0.24*cos(u*PI*0.5)
	var ripple: float = sin(u*11.0+v*7.0-t*18.0)*0.025*sin(v*PI)
	var filled: Vector3 = center+side*u*0.57+axis*(section.x*0.70+ripple)+Vector3.UP*(section.y*swell*edge+ripple)
	return filled.lerp(outer-normal*0.035*swell,smoothstep(0.58,0.65,v))

func surf_body(center: Vector3, swell: float, opacity: float) -> void:
	var across: int = maxi(7,roundi(14.0*r.active_quality_scale))
	var rows: int = maxi(9,roundi(18.0*r.active_quality_scale))
	# Evaluate each shared grid vertex/normal once, rather than repeating all
	# Bezier/finite-difference work for every face touching that vertex.
	var grid: Array[Array] = []
	var normal_grid: Array[Array] = []
	var inner_grid: Array[Array] = []
	for x in range(across+1):
		var u: float = -1.0+2.0*float(x)/float(across)
		var column: Array[Vector3] = []
		var normal_column: Array[Vector3] = []
		var inner_column: Array[Vector3] = []
		for y in range(rows+1):
			var v: float = float(y)/float(rows)
			var point: Vector3 = wave_point(u,v,center,swell)
			var normal: Vector3 = wave_normal(u,v,center,swell)
			column.append(point);normal_column.append(normal)
			inner_column.append(wave_inner_point(u,v,center,swell,point,normal))
		grid.append(column);normal_grid.append(normal_column);inner_grid.append(inner_column)
	var inner_normals: Array[Array]=[]
	for x in range(across+1):
		var column: Array[Vector3]=[]
		for y in range(rows+1):
			var dx: Vector3=inner_grid[mini(x+1,across)][y]-inner_grid[maxi(x-1,0)][y]
			var dy: Vector3=inner_grid[x][mini(y+1,rows)]-inner_grid[x][maxi(y-1,0)]
			var normal: Vector3=-dx.cross(dy).normalized()
			column.append(normal if normal.length_squared()>0.5 else -normal_grid[x][y])
		inner_normals.append(column)
	r.cast_layer = 1.0
	for x in range(across):
		var u: float = -1.0+2.0*float(x)/float(across)
		var w: float = -1.0+2.0*float(x+1)/float(across)
		for y in range(rows):
			var v: float = float(y)/float(rows)
			var z: float = float(y+1)/float(rows)
			r._smooth_quad(grid[x][y],grid[x+1][y],grid[x+1][y+1],grid[x][y+1],normal_grid[x][y],normal_grid[x+1][y],normal_grid[x+1][y+1],normal_grid[x][y+1],tint("#168fbb" if v<0.60 else "#67dfed",opacity*0.91),v,z)
			# Inner liquid skin and end caps give the curl actual thickness.
			var na: Vector3 = inner_normals[x][y]
			var nb: Vector3 = inner_normals[x+1][y]
			var nc: Vector3 = inner_normals[x+1][y+1]
			var nd: Vector3 = inner_normals[x][y+1]
			var pa: Vector3 = inner_grid[x][y]
			var pb: Vector3 = inner_grid[x+1][y]
			var pc: Vector3 = inner_grid[x+1][y+1]
			var pd: Vector3 = inner_grid[x][y+1]
			r._smooth_quad(pd,pc,pb,pa,nd,nc,nb,na,tint("#238eb3",opacity*0.66),z,v)
			if x==0:r._quad(grid[x][y],pa,pd,grid[x][y+1],tint("#69dce4",opacity*0.78))
			if x==across-1:r._quad(pb,grid[x+1][y],grid[x+1][y+1],pc,tint("#46c4dc",opacity*0.78))
	# Several broken foam lips follow the curled surface instead of a hard rim.
	r.cast_layer = 2.0
	for strand in range(3):
		var foam: Array[Vector3] = []
		for x in range(across+1):
			var u: float = -1.0+2.0*float(x)/float(across)
			foam.append(wave_point(u,0.77+float(strand)*0.07+sin(u*9.0-t*15.0)*0.025,center,swell)+Vector3.UP*0.007)
		tube(foam,0.018-float(strand)*0.004,tint("#e6ffff",opacity*0.83),4)
	ground_ring(center,0.36,0.035,tint("#64dce7",opacity*0.38))

func surf() -> void:
	if not impact_only and t<impact:
		var center: Vector3 = r._point(points,head)
		center.y = 0.055
		surf_body(center,0.18+smoothstep(0.0,0.38,head)*0.82,tail)
	if t>=impact:
		# The crest folds down into the confirmed tile rather than blinking out.
		for target in targets.slice(0,1):
			var center: Vector3 = Vector3(target.x,0.055,target.z)+axis*after*0.12
			surf_body(center,maxf(0.015,pow(1.0-after,1.6)),1.0-after)
		for target in targets.slice(0,4): water_impact(target,1.0)
	r.cast_layer=1.0

func water_impact(target: Vector3, strength: float) -> void:
	var opacity: float = 1.0-after
	var ground: Vector3 = Vector3(target.x,0.055,target.z)
	r.cast_layer = 1.0
	for i in range(5):
		var angle: float = TAU*float(i)/5.0
		var radial: Vector3 = Vector3(cos(angle),0,sin(angle))
		var path: Array[Vector3] = []
		for j in range(6):
			var u: float = float(j)/5.0
			path.append(ground+radial*(0.10+u*(0.22+after*0.37))*strength+Vector3.UP*sin(u*PI*0.7)*(0.12+sin(after*PI)*0.34)*strength)
		plume(path,0.045*strength,tint("#8cecf3",opacity*0.78),angle,2.0)
		r.cast_layer = 2.0
		tube([path[-2],path[-1]],0.014,tint("#f0ffff",opacity),4)
		r.cast_layer = 1.0
	r.cast_layer = 2.0
	ground_ring(ground,0.15+after*0.46,0.022,tint("#b8f8ff",opacity*0.62))
	ground_ring(ground,0.07+after*0.32,0.014,tint("#62d4e8",opacity*0.45))

func funnel_point(u: float, a: float, center: Vector3, growth: float, layer: int) -> Vector3:
	var radius: float = (0.075+pow(u,1.65)*0.43)*(1.0+float(layer)*0.16)
	var turbulence: float = sin(a*3.0+u*16.0-t*22.0)*0.09+sin(a*5.0-u*9.0+t*13.0)*0.04
	var sway: Vector3 = side*sin(u*3.8-t*9.0)*u*0.11+axis*cos(u*4.6-t*7.0)*u*0.06
	return center+sway+Vector3(cos(a),0,sin(a))*radius*(1.0+turbulence)*growth+Vector3.UP*u*1.55*growth

func tornado(burning: bool) -> void:
	if not impact_only or not targets.is_empty():
		var center: Vector3 = targets[0] if impact_only else r._point(points,head*0.88)
		center.y = 0.06
		var fade: float = 1.0-smoothstep(0.15,1.0,after) if impact_only else tail
		var growth: float = (1.05 if burning else 0.96)*(1.0-after*0.55) if impact_only else (0.12+smoothstep(0.0,0.32,head)*0.88)*maxf(0.06,tail)
		var rows: int = maxi(7,roundi(17.0*r.active_quality_scale))
		var sides: int = maxi(9,roundi(22.0*r.active_quality_scale))
		# Broken helicoidal sheets make gaps into the interior, so the funnel reads
		# as a layered volume rather than a solid rotating cylinder.
		for layer in range(2):
			r.cast_layer = 0.5 if burning else 4.0
			for y in range(rows):
				var u: float = float(y)/float(rows)
				var v: float = float(y+1)/float(rows)
				for j in range(sides):
					if posmod(j+y*2+layer*3,9) < 2: continue
					var a: float = TAU*float(j)/float(sides)+u*8.0-t*13.0+float(layer)*1.8
					var b: float = a+TAU/float(sides)
					var c: float = b+(v-u)*8.0
					var d: float = a+(v-u)*8.0
					var ca: Vector3 = funnel_point(u,a,center,growth,layer)
					var cb: Vector3 = funnel_point(u,b,center,growth,layer)
					var cc: Vector3 = funnel_point(v,c,center,growth,layer)
					var cd: Vector3 = funnel_point(v,d,center,growth,layer)
					var color: Color = tint("#ff732d" if burning else "#d0e4e7",fade*(0.84 if burning else 0.80)*(0.55+sin(u*PI)*0.45))
					r._smooth_quad(ca,cb,cc,cd,Vector3(cos(a),0.2,sin(a)).normalized(),Vector3(cos(b),0.2,sin(b)).normalized(),Vector3(cos(c),0.2,sin(c)).normalized(),Vector3(cos(d),0.2,sin(d)).normalized(),color,u,v)
		# Curved streaks orbit at several heights with independently shifting widths.
		for band in range(4):
			var path: Array[Vector3] = []
			for j in range(15):
				var f: float = float(j)/14.0
				var u: float = (float(band)+f*0.65)/4.0
				var angle: float = f*TAU*0.82+float(band)*1.8-t*15.0
				path.append(funnel_point(u,angle,center,growth,1))
			r.cast_layer = 1.0 if burning else 2.0
			tube(path,0.024 if burning else 0.015,tint("#ffe3a1" if burning else "#e0eff1",fade*(0.77 if burning else 0.86)),4)
		r.cast_layer = 2.0
		ground_ring(center,0.25+growth*0.27,0.035,tint("#dba27a" if burning else "#b6b99b",fade*0.48))
		for i in range(7):
			var f: float = fposmod(float(i)*0.17+t*0.9,1.0)
			var a: float = t*21.0+float(i)*2.4
			var p: Vector3 = funnel_point(f,a,center,growth,1)
			var tangent: Vector3 = Vector3(-sin(a),0.25,cos(a))*0.07
			r._tri(p-tangent,p+tangent,p+Vector3.UP*0.045,tint("#ffc463" if burning else "#a7be78",fade*0.9))
	if t >= impact:
		for target in targets.slice(0,4):
			ground_ring(target,0.18+after*0.40,0.04,tint("#ffbf63" if burning else "#b7dae2",1.0-after))
			for i in range(3):
				var a: float = float(i)*TAU/3.0+t*8.0
				var p: Vector3 = target+Vector3(cos(a),0.1,sin(a))*(0.13+after*0.3)
				tube([p,p+Vector3.UP*(0.15+after*0.3)],0.016,tint("#f9bf6b" if burning else "#e0f3ee",1.0-after),3)
	r.cast_layer = 1.0

# Lightning is a swept 3D branching path with thin cool sheath and hot core.
# Both jitter axes change with the original cast clock; no gameplay RNG calls.
func branch(start: Vector3, finish: Vector3, seed_value: float, width: float, opacity: float, forks: int) -> void:
	var forward: Vector3 = (finish-start).normalized()
	var tangent: Vector3 = r._side(forward)
	var up: Vector3 = forward.cross(tangent)
	var path: Array[Vector3] = []
	var steps: int = maxi(6,roundi(12.0*r.active_quality_scale))
	var pulse: float = floorf(t*44.0)
	for i in range(steps+1):
		var u: float = float(i)/float(steps)
		var wobble: Vector3 = tangent*sin(float(i)*19.1+seed_value+pulse*4.7)+up*cos(float(i)*13.7+seed_value*1.3+pulse*3.2)
		path.append(start.lerp(finish,u)+wobble*sin(u*PI)*0.12)
	r._tube(path,width*1.8,tint("#658bef",opacity*0.32),false,4)
	r._tube(path,width*0.52,tint("#e9ffff",opacity),false,4)
	for i in range(forks):
		var index: int = clampi(2+i*2,1,path.size()-2)
		var end: Vector3 = path[index]+(tangent*cos(float(i)*2.4)+up*sin(float(i)*2.4))*0.35+forward*0.23
		var fork: Array[Vector3] = [path[index],path[index].lerp(end,0.5)+up*0.06,end]
		tube(fork,width*0.35,tint("#b2cfff",opacity*0.75),3)

func lightning_tree() -> void:
	if not impact_only:
		for i in range(2):
			var a: float = t*12.0+float(i)*PI
			branch(source+side*cos(a)*0.19,source+Vector3.UP*0.36+axis*sin(a)*0.14,float(i)*11.0,0.012,tail*head,1)
	if t >= impact:
		var opacity: float = (1.0-after)*(0.65+absf(sin(after*23.0))*0.35)
		for target in targets.slice(0,5):
			branch(target+Vector3(0.07,2.0,-0.04),target,17.0,0.031,opacity,3)
			branch(target+Vector3(-0.33,1.2,0.31),target+Vector3.UP*0.24,61.0,0.012,opacity*0.64,2)
			for i in range(4):
				var a: float = TAU*float(i)/4.0+0.4
				var end: Vector3 = Vector3(target.x,0.075,target.z)+Vector3(cos(a),0,sin(a))*(0.28+after*0.28)
				branch(target,end,float(i)*5.0,0.011,opacity*0.72,1)
			r.cast_layer = 2.0
			ground_ring(target,0.09+after*0.24,0.018,tint("#bde8ff",opacity*0.45))
	r.cast_layer = 1.0

func ground_ring(target: Vector3, radius: float, width: float, color: Color) -> void:
	var center: Vector3 = Vector3(target.x,0.065,target.z)
	r._arc(center,radius,width,Vector3.UP,t*0.8,TAU,color,24)


# Four distinct fire silhouettes. All contacts use only confirmed targets.
func ember_comet() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)+Vector3.UP*sin(head*PI)*0.15
		r.cast_layer = 1.25
		r._globe(center,Vector3(0.095,0.095,0.095),tint("#fff1a4",tail),0.0,8)
		r.cast_layer = 1.0
		var trail: Array[Vector3] = [center-axis*0.28,center-axis*0.13,center]
		plume(trail,0.14,tint("#ff6921",tail),1.3,4.0)
		r.cast_layer = 2.0
		for i in range(5):
			var q: float = float(i)/5.0
			var p: Vector3 = center-axis*(0.14+q*0.28)+side*sin(q*15.0+t*5.0)*0.09
			tube([p-axis*0.05,p],0.009,tint("#ffd17b",tail*(1.0-q)),3)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 2.0
			for i in range(8):
				var a: float = float(i)*TAU/8.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var p: Vector3 = target+radial*(0.08+after*0.34)+Vector3.UP*sin(after*PI)*0.28
				tube([p-radial*0.08,p],0.01,tint("#ffbd58",1.0-after),3)
	r.cast_layer = 1.0

func fireburst() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		var forward: Vector3 = r.readable_axis(center,axis)
		var lateral: Vector3 = r._side(forward)
		var vertical: Vector3 = forward.cross(lateral).normalized()
		r.cast_layer = 1.25
		r._globe(center,Vector3.ONE*0.15,tint("#fff2a0",tail),0.0,8)
		r.cast_layer = 1.0
		for i in range(5):
			var a: float = float(i)*TAU/5.0+t*0.7
			var radial: Vector3 = lateral*cos(a)+vertical*sin(a)
			var path: Array[Vector3] = [center-forward*0.07,center+radial*0.25,center+radial*(0.38+0.14*head)-forward*0.14]
			plume(path,0.19,tint("#ff8d24",tail),a,3.0)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 1.0
			for i in range(5):
				var a: float = float(i)*TAU/5.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var path: Array[Vector3] = [target,target+radial*(0.24+after*0.22)+Vector3.UP*0.22,target+radial*(0.55+after*0.35)+Vector3.UP*0.48]
				plume(path,0.24*(1.0-after),tint("#ff7020",1.0-after),a,4.0)
			r.cast_layer = 2.0
			ground_ring(target,0.28+after*0.68,0.045,tint("#ffda7c",1.0-after))
	r.cast_layer = 1.0

func eruption_vents() -> void:
	if not impact_only:
		r.cast_layer = 2.0
		for i in range(5):
			var p: Vector3 = r._point(points,head*float(i+1)/5.0)
			p.y = 0.07
			var crack: Vector3 = side*(0.16+0.07*sin(float(i)*3.0))
			tube([p-crack-axis*0.08,p,p+crack+axis*0.08],0.026,tint("#ff8b26",tail),4)
	if t >= impact:
		for target in targets.slice(0,2):
			var ground: Vector3 = Vector3(target.x,0.08,target.z)
			var fade: float = 1.0-smoothstep(0.25,1.0,after)
			r.cast_layer = 1.0
			for i in range(3):
				var a: float = float(i)*TAU/3.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var base: Vector3 = ground+radial*0.20
				var height: float = (0.85+float(i%2)*0.35)*sin(PI*(0.24+after*0.71))
				var path: Array[Vector3] = [base,base+Vector3.UP*height*0.55,base+radial*0.22+Vector3.UP*height]
				plume(path,0.24*fade,tint("#ffab3c",fade),a,5.0)
			r.cast_layer = 2.0
			for i in range(7):
				var a: float = float(i)*TAU/7.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var p: Vector3 = ground+radial*(0.15+after*0.65)+Vector3.UP*(0.25+sin(after*PI)*0.72)
				r._boulder(p,0.045+0.025*float(i%2),a+after*4.0,fade)
	r.cast_layer = 1.0

func heat_front() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		# Broad bowed curtain, not a jet or a circular projectile.
		for row in range(2):
			r.cast_layer = 0.5 if row==0 else 1.0
			for i in range(7):
				var u: float = float(i)/6.0*2.0-1.0
				var base: Vector3 = center+side*u*(0.40+head*0.45)-axis*u*u*0.22-Vector3.UP*0.25
				var path: Array[Vector3] = [base,base+axis*0.11+Vector3.UP*0.25,base+axis*0.26+Vector3.UP*(0.36+0.26*(1.0-absf(u)))]
				plume(path,0.14 if row==0 else 0.09,tint("#f35b19" if row==0 else "#ffd081",tail*0.72),float(i)+float(row)*1.4)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 0.0
			r._globe(target+Vector3.UP*0.12,Vector3(0.42,0.38,0.42)*(1.0+after*0.7),tint("#ffffff",(1.0-after)*0.55),0.0,8)
			r.cast_layer = 2.0
			for i in range(5):
				var p: Vector3 = target+side*(float(i)-2.0)*0.19+axis*after*0.42+Vector3.UP*(0.10+after*0.4)
				tube([p-axis*0.16,p],0.012,tint("#ffbe73",1.0-after),3)
	r.cast_layer = 1.0


# A21: anatomy-driven contact effects. The actor path and hit ledger remain
# authoritative; these are transient sculpted meshes in the shared family budget.
func forged_knuckles() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		var basis: Basis = Basis(Quaternion(Vector3.FORWARD,axis))
		r.cast_layer = 1.0
		r._globe(center-axis*0.09,Vector3(0.17,0.15,0.20),tint("#e64713",tail),0.0,8,basis)
		r.cast_layer = 1.25
		for i in range(4):
			var p: Vector3 = center+side*(float(i)-1.5)*0.085+axis*0.10
			r._globe(p,Vector3(0.061,0.075,0.07),tint("#ffdf8e",tail),0.0,6,basis)
		r.cast_layer = 1.0
		var wake: Array[Vector3] = [center-axis*0.06,center-axis*0.22,center-axis*0.46+Vector3.UP*0.13]
		plume(wake,0.20,tint("#ff7726",tail),2.2,4.0)
	if t >= impact:
		for target in targets.slice(0,3):
			var fade: float = 1.0-after
			r.cast_layer = 1.0
			for i in range(4):
				var p: Vector3 = target+side*(float(i)-1.5)*0.10
				var path: Array[Vector3] = [p,p+axis*0.12+Vector3.UP*0.09,p+axis*(0.33+after*0.25)+side*(float(i)-1.5)*0.07]
				plume(path,0.095*fade,tint("#ffb13c",fade),float(i))
			r.cast_layer = 2.0
			r._arc(target,0.14+after*0.36,0.045,axis,0.0,TAU,tint("#ffe5a5",fade),14)
	r.cast_layer = 1.0

func sweeping_heel() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)+Vector3.UP*sin(head*PI)*0.22
		var sweep: Array[Vector3] = []
		for i in range(15):
			var u: float = float(i)/14.0
			var a: float = lerpf(-1.9,0.65,u)+head*0.35
			sweep.append(center+axis*cos(a)*0.30+Vector3.UP*sin(a)*0.42+side*(1.0-u)*0.17)
		r.cast_layer = 1.0
		plume(sweep,0.19,tint("#ff691a",tail),3.1,5.0)
		r.cast_layer = 1.25
		var toe: Vector3 = sweep[-1]
		var basis: Basis = Basis(Quaternion(Vector3.FORWARD,axis))
		r._globe(toe,Vector3(0.13,0.10,0.24),tint("#ffcf67",tail),0.0,8,basis)
		r.cast_layer = 2.0
		tube(sweep,0.022,tint("#ffe5ac",tail),4)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 1.0
			var slash: Array[Vector3] = []
			for i in range(15):
				var a: float = lerpf(-0.9,1.7,float(i)/14.0)
				slash.append(target+axis*cos(a)*(0.20+after*0.45)+Vector3.UP*sin(a)*(0.35+after*0.38))
			plume(slash,0.19*(1.0-after),tint("#ff9532",1.0-after),1.0,4.0)
	r.cast_layer = 1.0

func ember_fangs() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		r.cast_layer = 1.0
		for jaw in range(2):
			var sign_y: float = 1.0 if jaw==0 else -1.0
			var gap: float = 0.08+0.27*(1.0-head)
			var rim: Array[Vector3] = []
			for i in range(9):
				var a: float = lerpf(-PI*0.5,PI*0.5,float(i)/8.0)
				rim.append(center+side*sin(a)*0.27+axis*cos(a)*0.15+Vector3.UP*sign_y*gap)
			plume(rim,0.12,tint("#ff6827",tail),float(jaw)+3.0)
			r.cast_layer = 1.25
			for i in range(4):
				var p: Vector3 = rim[i*2+1]
				r._flame(p,Vector3.UP*(-sign_y),0.12+0.09*float(i%2),0.055,float(i),tail)
			r.cast_layer = 1.0
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 2.0
			for i in range(6):
				var p: Vector3 = target+side*(float(i%3)-1.0)*(0.11+after*0.10)+Vector3.UP*(0.16 if i<3 else -0.12)
				tube([p,p+axis*after*0.27+Vector3.UP*after*0.20],0.015,tint("#ffd16b",1.0-after),3)
			r.cast_layer = 1.0
			r._flame(target,Vector3.UP,0.35+after*0.34,0.13,1.0,1.0-after)
	r.cast_layer = 1.0

func comet_charge() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		var basis: Basis = Basis(Quaternion(Vector3.FORWARD,axis))
		r.cast_layer = 0.5
		r._globe(center,Vector3(0.33,0.37,0.48),tint("#f04212",tail*0.80),0.0,8,basis)
		r.cast_layer = 1.0
		for i in range(5):
			var a: float = float(i)*TAU/5.0
			var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
			var path: Array[Vector3] = [center+axis*0.12+radial*0.27,center-axis*0.19+radial*0.34,center-axis*(0.56+head*0.25)+radial*0.19]
			plume(path,0.16,tint("#ff9b32",tail),a,4.0)
	if t >= impact:
		for target in targets.slice(0,2):
			var fade: float = 1.0-smoothstep(0.15,1.0,after)
			r.cast_layer = 1.0
			for i in range(5):
				var a: float = float(i)*TAU/5.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var path: Array[Vector3] = [target,target+radial*(0.22+after*0.30)+Vector3.UP*0.26,target+radial*(0.43+after*0.56)+Vector3.UP*0.46]
				plume(path,0.22*fade,tint("#ff7c24",fade),a,4.0)
			r.cast_layer = 2.0
			ground_ring(target,0.24+after*0.70,0.06,tint("#ffd987",fade))
	r.cast_layer = 1.0


# A22: four different thermodynamic silhouettes. No damage or terrain state
# is inferred from the art; surface contact remains confirmation-only.
func blast_dome() -> void:
	if not impact_only:
		var center: Vector3 = source+Vector3.UP*0.12
		var radius: float = 0.14+0.64*smoothstep(0.0,1.0,head)
		r.cast_layer = 1.25
		r._globe(center,Vector3.ONE*(0.10+head*0.15),tint("#fff4a3",tail),0.0,8)
		r.cast_layer = 1.0
		for i in range(8):
			var a: float = float(i)*TAU/8.0
			var radial: Vector3 = Vector3(cos(a),0,sin(a))
			var path: Array[Vector3] = [center,center+radial*radius*0.55+Vector3.UP*radius*0.65,center+radial*radius+Vector3.UP*radius*0.10]
			plume(path,0.18+head*0.11,tint("#ff8525",tail),a,4.0)
	if t >= impact:
		for target in targets.slice(0,2):
			var ground: Vector3 = Vector3(target.x,0.08,target.z)
			var opacity: float = 1.0-smoothstep(0.12,1.0,after)
			r.cast_layer = 1.0
			for i in range(8):
				var a: float = float(i)*TAU/8.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var spread: float = 0.30+after*0.80
				var path: Array[Vector3] = [ground+radial*spread*0.4,ground+radial*spread*0.75+Vector3.UP*(0.62+0.40*sin(after*PI)),ground+radial*spread+Vector3.UP*0.25]
				plume(path,0.22*opacity,tint("#ff661b",opacity),a,3.0)
			r.cast_layer = 2.0
			ground_ring(ground,0.30+after*0.95,0.07,tint("#ffc56c",opacity))
	r.cast_layer = 1.0

func thermal_release() -> void:
	if not impact_only:
		var center: Vector3 = source+Vector3.UP*0.12
		r.cast_layer = 0.0
		r._globe(center,Vector3(0.42,0.53,0.42)*(0.6+head*0.9),tint("#ffffff",tail*0.64),0.0,8)
		r.cast_layer = 1.25
		for i in range(6):
			var a: float = float(i)*TAU/6.0+head*1.1
			var radial: Vector3 = Vector3(cos(a),0,sin(a))
			var base: Vector3 = center+radial*(0.25-0.12*head)
			var path: Array[Vector3] = [base,center+radial*0.14+Vector3.UP*0.28,center+Vector3.UP*(0.44+head*0.34)]
			plume(path,0.14,tint("#fff1bd",tail),a,5.0)
	if t >= impact:
		for target in targets.slice(0,3):
			var opacity: float = 1.0-after
			r.cast_layer = 0.0
			r._globe(target,Vector3(0.48,0.66,0.48)*(1.0+after*1.3),tint("#ffffff",opacity*0.67),0.0,8)
			r.cast_layer = 1.25
			var height: float = 1.0+sin(after*PI)*0.35
			var path: Array[Vector3] = [target-Vector3.UP*0.12,target+Vector3.UP*height*0.45,target+Vector3.UP*height]
			plume(path,0.31*opacity,tint("#fff4d0",opacity),1.0,5.0)
			r.cast_layer = 2.0
			for i in range(6):
				var a: float = float(i)*TAU/6.0
				var p: Vector3 = target+Vector3(cos(a),0.24+after*0.60,sin(a))*(0.19+after*0.50)
				tube([p-Vector3.UP*0.14,p],0.010,tint("#ffe4a3",opacity),3)
	r.cast_layer = 1.0

func molten_spatter() -> void:
	if not impact_only:
		var ground: Vector3 = Vector3(source.x,0.08,source.z)
		r.cast_layer = 2.0
		r._soft_disc(ground,0.18+head*0.52,tint("#d84c17",tail*0.66))
		for i in range(6):
			var a: float = float(i)*TAU/6.0
			var radial: Vector3 = Vector3(cos(a),0,sin(a))
			var p: Vector3 = ground+radial*(0.12+head*0.45)+Vector3.UP*sin(head*PI)*(0.12+float(i%3)*0.09)
			r._boulder(p,0.06+0.015*float(i%2),a,tail)
	if t >= impact:
		for target in targets.slice(0,3):
			var ground: Vector3 = Vector3(target.x,0.08,target.z)
			var opacity: float = 1.0-smoothstep(0.25,1.0,after)
			r.cast_layer = 2.0
			r._soft_disc(ground,0.30+after*0.55,tint("#a53b1e",opacity*0.72))
			for i in range(7):
				var a: float = float(i)*TAU/7.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var travel: float = 0.10+after*(0.30+float(i%3)*0.12)
				var h: float = sin(after*PI)*(0.35+float(i%3)*0.22)
				var p: Vector3 = ground+radial*travel+Vector3.UP*h
				r._globe(p,Vector3(0.055,0.085,0.055),tint("#ffbd4c",opacity),a,6)
				tube([p-radial*0.09+Vector3.UP*0.07,p],0.017,tint("#ff7924",opacity),3)
			r.cast_layer = 1.0
			for i in range(3):
				var a: float = float(i)*TAU/3.0
				var p: Vector3 = ground+Vector3(cos(a),0,sin(a))*(0.15+after*0.35)
				r._flame(p,Vector3.UP,0.30+after*0.30,0.13,a,opacity)
	r.cast_layer = 1.0

func magma_cage() -> void:
	var center: Vector3 = r._point(points,head)
	if impact_only and not targets.is_empty(): center = targets[0]
	if not impact_only or not targets.is_empty():
		var opacity: float = 1.0-smoothstep(0.10,1.0,after) if impact_only else tail
		var radius: float = 0.38+head*0.12
		var height: float = 0.80+head*0.45
		# Descending interlocked lava coils around the target, not a wind funnel.
		r.cast_layer = 1.0
		for strand in range(3):
			var coil: Array[Vector3] = []
			for i in range(15):
				var u: float = float(i)/14.0
				var a: float = u*TAU*1.35+float(strand)*TAU/3.0-t*5.0
				coil.append(center+Vector3(cos(a)*radius,(u-0.45)*height,sin(a)*radius))
			plume(coil,0.14,tint("#f95a1a",opacity),float(strand),4.0)
		r.cast_layer = 2.0
		for i in range(7):
			var a: float = float(i)*TAU/7.0+t*4.0
			var p: Vector3 = center+Vector3(cos(a)*radius,0.16*sin(a*2.0),sin(a)*radius)
			r._boulder(p,0.065,a,opacity)
		if t >= impact and not targets.is_empty():
			ground_ring(center,0.35+after*0.35,0.06,tint("#ffa743",opacity))
	r.cast_layer = 1.0


# A23: signature moves use different volumes and trajectories, not palette swaps.
func braided_torrent() -> void:
	if not impact_only:
		for strand in range(3):
			var path: Array[Vector3] = []
			for i in range(15):
				var u: float = float(i)/14.0
				var a: float = u*TAU*1.8-t*9.0+float(strand)*TAU/3.0
				path.append(r._point(points,u*head)+(side*cos(a)+Vector3.UP*sin(a))*(0.09+u*0.15))
			r.cast_layer = 1.25 if strand==0 else 1.0
			plume(path,0.16+float(strand)*0.025,tint("#ffb84b",tail),float(strand),4.0)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 1.0
			for i in range(3):
				var radial: Vector3 = side*(float(i)-1.0)
				var path: Array[Vector3] = [target,target+axis*0.22+radial*0.24+Vector3.UP*0.24,target+axis*(0.45+after*0.40)+radial*0.40+Vector3.UP*0.45]
				plume(path,0.18*(1.0-after),tint("#ffae45",1.0-after),float(i),4.0)
	r.cast_layer = 1.0

func cinder_halo() -> void:
	if not impact_only:
		var center: Vector3 = source+Vector3.UP*0.25
		r.cast_layer = 2.0
		r._arc(center,0.26+head*0.38,0.045,Vector3.UP,head*2.0,TAU,tint("#ffbd50",tail),32)
		for i in range(7):
			var a: float = float(i)*TAU/7.0+t*5.0
			var p: Vector3 = center+Vector3(cos(a),sin(a*2.0)*0.11,sin(a))*(0.26+head*0.38)
			r._globe(p,Vector3.ONE*0.07,tint("#ffe2a1",tail),a,6)
			r.cast_layer = 1.0
			r._flame(p,Vector3.UP,0.20,0.07,a,tail)
			r.cast_layer = 2.0
	if t >= impact:
		for target in targets.slice(0,3):
			var opacity: float = 1.0-after
			r.cast_layer = 2.0
			r._arc(target+Vector3.UP*0.16,0.18+after*0.62,0.048,Vector3(0.2,1.0,0.3).normalized(),after*2.0,TAU,tint("#ffc968",opacity),28)
			for i in range(7):
				var a: float = float(i)*TAU/7.0+after*2.0
				var p: Vector3 = target+Vector3(cos(a),0.12+sin(after*PI)*0.35,sin(a))*(0.24+after*0.46)
				tube([p,p+Vector3.UP*0.12],0.014,tint("#ffd27c",opacity),3)
	r.cast_layer = 1.0

func cinder_whirlpool() -> void:
	var center: Vector3 = source
	if impact_only and not targets.is_empty():center=targets[0]
	if not impact_only or not targets.is_empty():
		var opacity: float = 1.0-after if impact_only else tail
		var collapse: float = after if impact_only else head*0.45
		r.cast_layer = 1.0
		for arm in range(3):
			var path: Array[Vector3] = []
			for i in range(18):
				var u: float = float(i)/17.0
				var a: float = u*TAU*1.2+float(arm)*TAU/3.0-t*7.0
				var radius: float = (0.68-u*0.50)*(1.0-collapse*0.55)
				path.append(Vector3(center.x,0.10,center.z)+Vector3(cos(a)*radius,0.08+u*u*0.37,sin(a)*radius))
			plume(path,0.14,tint("#f27125",opacity),float(arm),3.0)
		if t >= impact and not targets.is_empty():
			r.cast_layer = 1.25
			r._flame(center,Vector3.UP,0.34+sin(after*PI)*0.50,0.17,2.0,opacity)
	r.cast_layer = 1.0

func ember_dart() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		r.cast_layer = 1.25
		var path: Array[Vector3] = [center+axis*0.20,center,center-axis*0.40]
		plume(path,0.085,tint("#fff0a3",tail),1.0,2.0)
		r.cast_layer = 2.0
		for i in range(2):
			var fin: Vector3 = side*(1.0 if i==0 else -1.0)
			r._tri(center+axis*0.08,center-axis*0.20+fin*0.13,center-axis*0.31,tint("#ff9a32",tail))
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 2.0
			for i in range(5):
				var offset: Vector3 = side*(float(i)-2.0)*0.06+Vector3.UP*float(i%2)*0.10
				var p: Vector3 = target+axis*(0.10+after*0.43)+offset*(1.0+after*2.0)
				tube([p-axis*0.13,p],0.010,tint("#ffdf96",1.0-after),3)
	r.cast_layer = 1.0

func nova_lance() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		r.cast_layer = 1.25
		r._globe(center,Vector3.ONE*(0.11+head*0.05),tint("#fff4cb",tail),0.0,8)
		for i in range(4):
			var a: float = float(i)*PI*0.5+t*1.7
			var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
			var path: Array[Vector3] = [center,center+radial*0.24-axis*0.12,center+radial*0.11-axis*0.44]
			plume(path,0.10,tint("#ffcf75",tail),float(i),2.0)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 1.25
			for i in range(6):
				var a: float = float(i)*TAU/6.0
				var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
				var path: Array[Vector3] = [target,target+radial*(0.22+after*0.20),target+radial*(0.40+after*0.55)+axis*0.12]
				plume(path,0.11*(1.0-after),tint("#ffe4a3",1.0-after),a,2.0)
	r.cast_layer = 1.0


# A24: physical wheel, sacred wings and two non-damaging status ceremonies.
func flame_wheel() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)+Vector3.UP*0.04
		var radius: float = 0.28+head*0.15
		r.cast_layer = 1.0
		for i in range(6):
			var path: Array[Vector3] = []
			for j in range(7):
				var u: float = float(j)/6.0
				var a: float = float(i)*TAU/6.0+u*1.15-t*19.0
				path.append(center+(axis*cos(a)+Vector3.UP*sin(a))*(radius+u*0.04)+side*sin(u*PI)*0.10)
			plume(path,0.13,tint("#ff922a",tail),float(i),3.0)
		r.cast_layer = 2.0
		for i in range(5):
			var p: Vector3 = center-axis*(0.16+float(i)*0.12)-Vector3.UP*0.28+side*sin(float(i)*2.1)*0.12
			tube([p-axis*0.12,p+Vector3.UP*0.10],0.014,tint("#ffcd76",tail),3)
	if t >= impact:
		for target in targets.slice(0,3):
			var path: Array[Vector3] = []
			for i in range(15):
				var a: float = float(i)/14.0*PI*1.35-0.55
				path.append(target+(axis*cos(a)+Vector3.UP*sin(a))*(0.22+after*0.46))
			r.cast_layer = 1.0
			plume(path,0.15*(1.0-after),tint("#ff9731",1.0-after),2.0,4.0)
	r.cast_layer = 1.0

func sacred_flame() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		r.cast_layer = 1.25
		var spine: Array[Vector3] = [center-axis*0.24,center,center+axis*0.31]
		plume(spine,0.13,tint("#fff1ce",tail),0.0,3.0)
		for wing in range(2):
			var lateral: Vector3 = side*(1.0 if wing==0 else -1.0)
			for feather in range(4):
				var f: float = float(feather)/3.0
				var path: Array[Vector3] = [center-axis*f*0.16,center+lateral*(0.12+f*0.09)+Vector3.UP*(0.14+f*0.10),center-axis*(0.20+f*0.31)+lateral*(0.30+f*0.13)+Vector3.UP*(0.25+f*0.08)]
				plume(path,0.10-f*0.025,tint("#ffe3a1",tail),float(feather),2.0)
	if t >= impact:
		for target in targets.slice(0,3):
			r.cast_layer = 1.25
			var height: float = 0.68+sin(after*PI)*0.32
			var path: Array[Vector3] = [target-Vector3.UP*0.10,target+Vector3.UP*height*0.50,target+Vector3.UP*height]
			plume(path,0.18*(1.0-after),tint("#fff4ce",1.0-after),0.5,3.0)
			r.cast_layer = 2.0
			for i in range(4):
				var a: float = float(i)*TAU/4.0+after
				var p: Vector3 = target+Vector3(cos(a),0.12+after*0.55,sin(a))*(0.18+after*0.33)
				tube([p-Vector3.UP*0.10,p],0.013,tint("#fff2b6",1.0-after),3)
	r.cast_layer = 1.0

func cinder_seal() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		r.cast_layer = 2.0
		for i in range(3):
			var a: float = float(i)*TAU/3.0+head*1.8
			var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
			var p: Vector3 = center+radial*(0.37-head*0.19)
			tube([p-radial*0.12,p,p+axis*0.13],0.025,tint("#f6a443",tail),4)
	if t >= impact:
		for target in targets.slice(0,3):
			var opacity: float = 1.0-after
			var ground: Vector3 = Vector3(target.x,0.08,target.z)
			r.cast_layer = 2.0
			for i in range(3):
				var a: float = float(i)*TAU/3.0+after*0.6
				var b: float = a+TAU/3.0
				var radius: float = 0.38-after*0.10
				var p: Vector3 = ground+Vector3(cos(a),0,sin(a))*radius
				var q: Vector3 = ground+Vector3(cos(b),0,sin(b))*radius
				tube([p,q],0.025,tint("#c85a28",opacity),4)
				r._globe(p+Vector3.UP*(0.10+after*0.22),Vector3(0.045,0.11,0.045),tint("#ffb14b",opacity),a,6)
	r.cast_layer = 1.0

func solar_corona() -> void:
	if not impact_only:
		var sky: Vector3 = source+Vector3.UP*(0.25+head*0.95)
		r.cast_layer = 1.25
		r._globe(sky,Vector3.ONE*(0.12+head*0.13),tint("#fff5cf",tail),0.0,10)
		r.cast_layer = 2.0
		for i in range(8):
			var a: float = float(i)*TAU/8.0+head
			var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
			tube([sky+radial*0.21,sky+radial*(0.32+head*0.13)],0.022,tint("#ffdc88",tail),4)
	if t >= impact:
		for target in targets.slice(0,1):
			var sky: Vector3 = target+Vector3.UP*(1.10+after*0.25)
			var opacity: float = 1.0-after
			r.cast_layer = 1.25
			r._globe(sky,Vector3.ONE*(0.23+after*0.08),tint("#fff5cf",opacity),0.0,10)
			r.cast_layer = 2.0
			for i in range(8):
				var a: float = float(i)*TAU/8.0+after
				var radial: Vector3 = side*cos(a)+Vector3.UP*sin(a)
				tube([sky+radial*0.25,sky+radial*(0.42+after*0.23)],0.022,tint("#ffdc88",opacity),4)
			ground_ring(target,0.25+after*0.65,0.035,tint("#f9d28e",opacity*0.55))
	r.cast_layer = 1.0
