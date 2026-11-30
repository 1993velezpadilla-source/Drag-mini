extends "res://combat_vfx_phenomena.gd"
# Individual compositions for the remaining fourteen families. Shares bounded
# surface builders with the phenomena pass, not a palette-swap launch recipe.
const SCULPTED_IDS: Array[String] = ["eos_537","eos_093","eos_259","eos_270","eos_008","eos_332","eos_353","eos_241","eos_508","eos_530","eos_216","eos_436","eos_475","lib_fairy_3"]
const SCULPTED_DESIGNS: Dictionary = {"eos_537":"veined_leaf_squall", "eos_093":"engraved_stone_orbit", "eos_259":"segmented_arcane_canopy", "eos_270":"crystal_whiteout", "eos_008":"burrowing_furrow", "eos_332":"caustic_teardrop", "eos_353":"compressed_air_drill", "eos_241":"resonant_pressure_bells", "eos_508":"folded_aura_core", "eos_530":"membrane_resonance", "eos_216":"spectral_echo_ribbons", "eos_436":"eclipsing_pulse", "eos_475":"articulated_gyroscope", "lib_fairy_3":"orbiting_moon_prism"}

func draw(owner, burst: Dictionary, clock: float, peak: float, confirmed: Array) -> void:
	super.draw(owner,burst,clock,peak,confirmed)
	match str(burst.id):
		"eos_537": leaf_storm()
		"eos_093": ancient_power()
		"eos_259": arcane_ward()
		"eos_270": blizzard()
		"eos_008": burrow_strike()
		"eos_332": acid()
		"eos_353": aeroblast()
		"eos_241": hyper_voice()
		"eos_508": aura_sphere()
		"eos_530": bug_buzz()
		"eos_216": night_echo()
		"eos_436": dark_pulse()
		"eos_475": gyro_ball()
		"lib_fairy_3": moon_prism()
	r.cast_layer = 1.0

func leaf(center: Vector3, direction: Vector3, length_value: float, width: float, roll: float, opacity: float) -> void:
	var forward: Vector3 = direction.normalized()
	var lateral: Vector3 = r._side(forward).rotated(forward,roll)
	var bend: Vector3 = forward.cross(lateral)
	var rows: int = 6
	for i in range(rows):
		var u: float = float(i)/float(rows)
		var v: float = float(i+1)/float(rows)
		var a: Vector3 = center+forward*(u-0.5)*length_value+bend*sin(u*PI)*0.05
		var b: Vector3 = center+forward*(v-0.5)*length_value+bend*sin(v*PI)*0.05
		var wa: float = sin(u*PI)*width
		var wb: float = sin(v*PI)*width
		r._quad(a-lateral*wa,a+bend*0.025,b+bend*0.025,b-lateral*wb,tint("#387d50",opacity))
		r._quad(a+bend*0.025,a+lateral*wa,b+lateral*wb,b+bend*0.025,tint("#a4d55e",opacity))
	var vein: Array[Vector3] = [center-forward*length_value*0.43,center+bend*0.07,center+forward*length_value*0.48]
	tube(vein,0.005,tint("#d9ed8c",opacity),3)

func crystal(center: Vector3, direction: Vector3, length_value: float, width: float, opacity: float, color: String = "#8bd9f2") -> void:
	var forward: Vector3 = direction.normalized()
	var lateral: Vector3 = r._side(forward)
	var up: Vector3 = forward.cross(lateral)
	var tip: Vector3 = center+forward*length_value*0.65
	var base: Vector3 = center-forward*length_value*0.35
	for i in range(5):
		var a: float = TAU*float(i)/5.0
		var b: float = TAU*float(i+1)/5.0
		var p: Vector3 = center+(lateral*cos(a)+up*sin(a))*width
		var q: Vector3 = center+(lateral*cos(b)+up*sin(b))*width
		r._tri(tip,p,q,tint(color,opacity*(0.65+0.35*float(i%2))))
		r._tri(base,q,p,tint("#d9f5ff",opacity*0.65))

func helix(center: Vector3, direction: Vector3, radius: float, length_value: float, turns: float, opacity: float, color: String, width: float = 0.014) -> void:
	var forward: Vector3 = direction.normalized()
	var lateral: Vector3 = r._side(forward)
	var up: Vector3 = forward.cross(lateral)
	var path: Array[Vector3] = []
	var count: int = maxi(10,roundi(30.0*r.active_quality_scale))
	for i in range(count+1):
		var u: float = float(i)/float(count)
		var a: float = u*TAU*turns+t*9.0
		path.append(center+forward*(u-0.5)*length_value+(lateral*cos(a)+up*sin(a))*radius*(0.2+sin(u*PI)*0.8))
	tube(path,width,tint(color,opacity),4)

func leaf_storm() -> void:
	if not impact_only:
		for i in range(maxi(6,roundi(14.0*r.active_quality_scale))):
			var f: float = fposmod(float(i)*0.079+t*0.4,1.0)*head
			var a: float = float(i)*2.39+t*13.0
			var orbit: Vector3 = side*cos(a)*0.25+Vector3.UP*sin(a)*0.22
			var p: Vector3 = r._point(points,f)+orbit
			leaf(p,axis+side*sin(a)*0.6+Vector3.UP*cos(a)*0.4,0.24+f*0.12,0.055,a,tail)
			r.cast_layer=2.0
			tube([p-axis*0.15-orbit*0.1,p],0.004,tint("#c4e9a0",tail*0.45),3)
			r.cast_layer=1.0
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(7):
				var a: float = float(i)*TAU/7.0+after*3.0
				var radial: Vector3 = Vector3(cos(a),0.35,sin(a))
				leaf(target+radial*(0.12+after*0.6),radial,0.27,0.06,a+t*4.0,1.0-after)
			ground_ring(target,0.14+after*0.4,0.017,tint("#bed889",(1.0-after)*0.45))

func ancient_power() -> void:
	if not impact_only:
		for i in range(5):
			var a: float = float(i)*TAU/5.0+t*3.0
			var center: Vector3 = source.lerp(r._point(points,head),head)+side*cos(a)*0.26+Vector3.UP*(sin(a)*0.20+0.07)
			r._boulder(center,0.11+float(i%3)*0.023,t*3.0+a,tail)
			r.cast_layer=2.0
			r._arc(center,0.12,0.009,Vector3.UP.rotated(axis,a),a,PI*1.7,tint("#e9ce92",tail*0.85),12)
			r.cast_layer=1.0
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(6):
				var a: float = float(i)*TAU/6.0
				var p: Vector3 = target+Vector3(cos(a),sin(after*PI)*0.6,sin(a))*(0.16+after*0.55)
				r._boulder(p,0.065+float(i%2)*0.04,t*4.0+a,1.0-after)
			ground_ring(target,0.17+after*0.44,0.025,tint("#cfb58e",1.0-after))

func ward_panel(center: Vector3, radius: float, opacity: float, rotation: float) -> void:
	for band in range(5):
		var p: float = float(band)*PI*0.42/5.0
		var q: float = float(band+1)*PI*0.42/5.0
		for i in range(12):
			var a: float = float(i)*TAU/12.0+rotation
			var b: float = float(i+1)*TAU/12.0+rotation-0.025
			var na: Vector3 = Vector3(cos(a)*sin(p),cos(p),sin(a)*sin(p))
			var nb: Vector3 = Vector3(cos(b)*sin(p),cos(p),sin(b)*sin(p))
			var nc: Vector3 = Vector3(cos(b)*sin(q),cos(q),sin(b)*sin(q))
			var nd: Vector3 = Vector3(cos(a)*sin(q),cos(q),sin(a)*sin(q))
			r._smooth_quad(center+na*radius,center+nb*radius,center+nc*radius,center+nd*radius,na,nb,nc,nd,tint("#bcabf0",opacity*0.27),p,q)
			if band==4:
				tube([center+nd*radius,center+nc*radius],0.012,tint("#e8ddff",opacity*0.8),3)

func arcane_ward() -> void:
	var amount: float = 0.4+head*0.6
	if not impact_only:
		ward_panel(source-Vector3.UP*0.20,amount*0.61,tail,t*0.35)
		ground_ring(source,0.32+head*0.14,0.024,tint("#dec6fa",tail*0.65))
	if t>=impact:
		for target in targets.slice(0,4):
			ward_panel(target-Vector3.UP*0.20,0.58+after*0.10,1.0-after,-t*0.18)
			for i in range(4):
				var a: float = float(i)*TAU/4.0
				r._thought_glint(target+Vector3(cos(a),0.25,sin(a))*0.43,0.055,a,1.0-after)

func blizzard() -> void:
	if not impact_only:
		for i in range(maxi(8,roundi(18.0*r.active_quality_scale))):
			var f: float = fposmod(float(i)*0.071+t*0.5,1.0)*head
			var a: float = float(i)*2.4+t*8.0
			var p: Vector3 = r._point(points,f)+side*cos(a)*(0.15+f*0.32)+Vector3.UP*sin(a)*0.27
			crystal(p,axis+side*0.23,0.16+float(i%4)*0.035,0.024,tail)
			r.cast_layer=2.0
			tube([p-axis*0.16,p],0.006,tint("#d6f8ff",tail*0.5),3)
			r.cast_layer=1.0
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(7):
				var a: float = float(i)*TAU/7.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var p: Vector3 = Vector3(target.x,0.10,target.z)+radial*(0.16+after*0.24)
				crystal(p,Vector3.UP+radial*0.5,0.25+float(i%3)*0.07,0.045,1.0-after)
			ground_ring(target,0.20+after*0.31,0.023,tint("#c5f7ff",1.0-after))

func burrow_strike() -> void:
	if not impact_only:
		for i in range(7):
			var f: float = float(i+1)/7.0*head
			var p: Vector3 = r._point(points,f);p.y=0.08
			var rise: float = sin(f*PI)*0.10
			for sign_value in [-1.0,1.0]:
				var d: Vector3 = side*float(sign_value)
				for row in range(5):
					var u: float = float(row)/5.0
					var v: float = float(row+1)/5.0
					var a: Vector3 = p-axis*0.13+d*(0.03+u*0.21)+Vector3.UP*sin(u*PI)*(0.08+rise)
					var b: Vector3 = p+axis*0.13+d*(0.03+u*0.21)+Vector3.UP*sin(u*PI)*(0.06+rise)
					var c: Vector3 = p+axis*0.13+d*(0.03+v*0.21)+Vector3.UP*sin(v*PI)*(0.06+rise)
					var e: Vector3 = p-axis*0.13+d*(0.03+v*0.21)+Vector3.UP*sin(v*PI)*(0.08+rise)
					r._quad(a,b,c,e,tint("#9c7a59" if row%2==0 else "#ae906d",tail))
				r._tri(p-axis*0.10-d*0.02,p+axis*0.11+d*0.04,p+d*0.13,tint("#493e35",tail*0.8))
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(6):
				var a: float = float(i)*TAU/6.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var p: Vector3 = Vector3(target.x,0.07,target.z)+radial*(0.16+after*0.45)+Vector3.UP*sin(after*PI)*0.35
				r._boulder(p,0.10,t*6.0+a,1.0-after)
			ground_ring(target,0.17+after*0.45,0.038,tint("#b89672",(1.0-after)*0.65))

func acid() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)+Vector3.UP*sin(head*PI)*0.20
		var path: Array[Vector3] = []
		for i in range(13):
			var u: float = float(i)/12.0
			path.append(center-axis*(0.42*(1.0-u))+Vector3.UP*sin(u*PI)*0.025+side*sin(u*8.0-t*15.0)*0.015)
		plume(path,0.17,tint("#b58ac9",tail),1.7,2.0)
		for i in range(3):
			var p: Vector3 = center-axis*(0.28+float(i)*0.09)+Vector3.UP*sin(float(i)+t*12.0)*0.04
			r._globe(p,Vector3(0.045,0.035,0.035),tint("#d4eba3",tail*0.8),float(i),7)
	if t>=impact:
		for target in targets.slice(0,4):
			var ground: Vector3 = Vector3(target.x,0.07,target.z)
			r.cast_layer=2.0
			r._soft_disc(ground,0.22+after*0.30,tint("#6a4d81",(1.0-after)*0.62))
			r.cast_layer=1.0
			for i in range(6):
				var a: float = float(i)*TAU/6.0
				var radial: Vector3 = Vector3(cos(a),0,sin(a))
				var path: Array[Vector3] = [ground,ground+radial*0.20+Vector3.UP*0.18,ground+radial*(0.27+after*0.25)+Vector3.UP*sin(after*PI)*0.2]
				plume(path,0.045,tint("#baa1d4",1.0-after),a,2.0)

func aeroblast() -> void:
	if not impact_only:
		var center: Vector3 = source.lerp(destination,head*0.5)
		var length_value: float = maxf(0.2,source.distance_to(destination)*head)
		for i in range(3):
			helix(center,axis,0.15+float(i)*0.07,length_value,1.2+float(i)*0.25,tail*(0.8-float(i)*0.16),"#d6e9df",0.013)
		var path: Array[Vector3] = [source,r._point(points,head*0.5),r._point(points,head)]
		tube(path,0.026,tint("#e3ffff",tail*0.75),5)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(3):
				var normal: Vector3 = (axis+side*(float(i)-1.0)*0.38).normalized()
				r._arc(target+axis*after*0.16,0.19+after*0.45+float(i)*0.07,0.028,normal,t*3.0+float(i),PI*1.5,tint("#d1e9ef",1.0-after),23)

func pressure_shell(center: Vector3, radius: float, opacity: float, tone: float) -> void:
	var normal: Vector3 = axis
	var lateral: Vector3 = r._side(normal)
	var up: Vector3 = normal.cross(lateral)
	var count: int = maxi(10,roundi(28.0*r.active_quality_scale))
	for i in range(count):
		var a: float = TAU*float(i)/float(count)
		var b: float = TAU*float(i+1)/float(count)
		var ra: Vector3 = lateral*cos(a)+up*sin(a)
		var rb: Vector3 = lateral*cos(b)+up*sin(b)
		var p: Vector3 = center+ra*radius+normal*sin(a*3.0+t*17.0)*0.018
		var q: Vector3 = center+rb*radius+normal*sin(b*3.0+t*17.0)*0.018
		r._quad(p,q,q-rb*0.036-normal*0.08,p-ra*0.036-normal*0.08,tint("#e4cf91" if tone<0.5 else "#f7edc4",opacity))

func hyper_voice() -> void:
	if not impact_only:
		for i in range(4):
			var f: float = fposmod(t*1.1+float(i)*0.23,1.0)*head
			pressure_shell(r._point(points,f),0.10+f*0.30,tail*(0.4+f*0.4),float(i%2))
	if t>=impact:
		for target in targets.slice(0,4):
			pressure_shell(target+axis*after*0.28,0.22+after*0.35,1.0-after,1.0)
			for i in range(3):
				r._arc(target,0.17+after*0.31+float(i)*0.045,0.014,Vector3.UP,after*3.0+float(i),PI*1.2,tint("#f5dfa3",(1.0-after)*0.65),16)

func aura_sphere() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)
		for i in range(4):
			var normal: Vector3 = (axis+side*cos(float(i)*1.6)*0.6+Vector3.UP*sin(float(i)*1.6)*0.6).normalized()
			r._arc(center,0.18+sin(t*18.0+float(i))*0.015,0.065,normal,t*12.0+float(i)*0.9,PI*1.8,tint("#b1def4",tail*0.85),24)
		crystal(center,axis,0.26,0.09,tail,"#f1e2be")
		helix(center-axis*0.18,axis,0.12,0.52,1.3,tail*0.55,"#91cce6",0.009)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(4):
				var normal: Vector3 = Vector3(cos(float(i)),0.6,sin(float(i))).normalized()
				r._arc(target,0.20+after*0.41,0.025,normal,after*4.0+float(i),PI*1.45,tint("#e6f1dd",1.0-after),18)

func wing(center: Vector3, direction: Vector3, scale_value: float, flap: float, opacity: float) -> void:
	var forward: Vector3 = direction.normalized()
	var lateral: Vector3 = r._side(forward)
	var ridge: Vector3 = forward.cross(lateral)*sin(flap)*scale_value*0.35
	for sign_value in [-1.0,1.0]:
		var d: Vector3 = lateral*float(sign_value)
		var tip: Vector3 = center+d*scale_value+ridge
		var top: Vector3 = center+forward*scale_value*0.4+d*scale_value*0.5
		var bottom: Vector3 = center-forward*scale_value*0.38+d*scale_value*0.35
		r._tri(center,top,tip,tint("#a2c66e",opacity*0.7))
		r._tri(center,tip,bottom,tint("#e0e4ad",opacity*0.52))
		var vein: Array[Vector3] = [center,tip]
		tube(vein,0.008,tint("#56704d",opacity),3)

func bug_buzz() -> void:
	if not impact_only:
		for i in range(3):
			var f: float = float(i+1)/3.0*head
			var p: Vector3 = r._point(points,f)+Vector3.UP*sin(float(i)+t*13.0)*0.10
			wing(p,axis,0.19,t*44.0+float(i),tail)
			var normal: Vector3 = (axis+Vector3.UP*0.15).normalized()
			r._arc(p,0.13+f*0.12,0.015,normal,t*2.0,TAU,tint("#d4e69c",tail*0.6),18)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(3):
				wing(target+side*(float(i)-1.0)*(0.16+after*0.25),axis,0.17*(1.0-after*0.4),t*36.0+float(i),1.0-after)
			ground_ring(target,0.18+after*0.34,0.018,tint("#b9dd7d",1.0-after))

func spectral_ribbon(center: Vector3, radius: float, opacity: float, spin: float) -> void:
	var count: int = maxi(12,roundi(28.0*r.active_quality_scale))
	for i in range(count):
		var a: float = float(i)/float(count)*TAU*1.35+spin
		var b: float = float(i+1)/float(count)*TAU*1.35+spin
		var u: float = float(i)/float(count)
		var v: float = float(i+1)/float(count)
		var p: Vector3 = center+side*cos(a)*radius+Vector3.UP*(sin(a)*radius*0.63+u*0.16)+axis*sin(a*2.0)*radius*0.3
		var q: Vector3 = center+side*cos(b)*radius+Vector3.UP*(sin(b)*radius*0.63+v*0.16)+axis*sin(b*2.0)*radius*0.3
		var width: Vector3 = axis*(0.015+sin(u*PI)*0.07)+Vector3.UP*sin(u*PI)*0.025
		r._quad(p-width,p+width,q+width,q-width,tint("#b0b5eb",opacity*sin(u*PI)))

func night_echo() -> void:
	if not impact_only:
		for i in range(3):
			var f: float = (float(i)+1.0)/3.0*head
			spectral_ribbon(r._point(points,f),0.17+f*0.12,tail*0.75,t*7.0+float(i)*1.7)
	if t>=impact:
		for target in targets.slice(0,4):
			spectral_ribbon(target,0.22+after*0.30,1.0-after,-t*6.0)
			for i in range(3):
				var p: Vector3 = target+side*(float(i)-1.0)*0.17+Vector3.UP*after*0.45
				r._thought_glint(p,0.06,t*4.0,1.0-after)

func dark_pulse() -> void:
	if not impact_only:
		for i in range(4):
			var f: float = float(i+1)/4.0*head
			var normal: Vector3 = (axis+Vector3.UP*sin(f*5.0)*0.28).normalized()
			r._arc(r._point(points,f),0.14+f*0.25,0.09,normal,t*7.0+float(i)*1.8,PI*1.55,tint("#625678",tail*0.85),24)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(3):
				var normal: Vector3 = Vector3(cos(float(i)*2.1),0.75,sin(float(i)*2.1)).normalized()
				r._arc(target,0.20+after*0.36,0.07*(1.0-after),normal,t*5.0+float(i),PI*1.6,tint("#b095c6",1.0-after),22)
			ground_ring(target,0.16+after*0.34,0.031,tint("#4d435f",(1.0-after)*0.8))

func gyro(center: Vector3, opacity: float) -> void:
	for ring in range(3):
		var basis: Basis = Basis.from_euler(Vector3(t*9.0+float(ring)*1.1,t*7.0,float(ring)*PI/3.0))
		var count: int = maxi(10,roundi(26.0*r.active_quality_scale))
		for i in range(count):
			var a: float = float(i)*TAU/float(count)
			var b: float = float(i+1)*TAU/float(count)
			var p: Vector3 = basis*Vector3(cos(a),0,sin(a))
			var q: Vector3 = basis*Vector3(cos(b),0,sin(b))
			var edge: Vector3 = basis*Vector3.UP*0.022
			r._quad(center+p*0.24-edge,center+q*0.24-edge,center+q*0.19+edge,center+p*0.19+edge,tint("#9baebc" if ring%2==0 else "#d6c291",opacity))
			r._quad(center+p*0.24-edge,center+p*0.24+edge,center+q*0.24+edge,center+q*0.24-edge,tint("#d7e3e7",opacity))
	crystal(center,Vector3.UP,0.25,0.09,opacity,"#7e9cae")

func gyro_ball() -> void:
	if not impact_only: gyro(r._point(points,head),tail)
	if t>=impact:
		for target in targets.slice(0,4):
			for i in range(5):
				var a: float = float(i)*TAU/5.0
				var d: Vector3 = (side*cos(a)+Vector3.UP*sin(a)).normalized()
				var p: Vector3 = target+d*(0.15+after*0.4)
				tube([p-d*0.10,p+d*0.07],0.012,tint("#fff0ca",1.0-after),3)
			ground_ring(target,0.15+after*0.32,0.022,tint("#c3d3dc",1.0-after))

func moonstone(center: Vector3, forward: Vector3, length_value: float, width: float, spin: float, opacity: float) -> void:
	var direction: Vector3=forward.normalized()
	var tangent: Vector3=r._side(direction).rotated(direction,spin)
	var up: Vector3=direction.cross(tangent)
	var levels: Array[float]=[-0.50,-0.25,0.16,0.40,0.48]
	var radii: Array[float]=[0.06,0.82,1.0,0.62,0.18]
	r.cast_layer=5.0
	for row in range(levels.size()-1):
		for i in range(8):
			var a: float=TAU*float(i)/8.0
			var b: float=TAU*float(i+1)/8.0
			var da: Vector3=tangent*cos(a)+up*sin(a)
			var db: Vector3=tangent*cos(b)+up*sin(b)
			var p: Vector3=center+direction*levels[row]*length_value
			var q: Vector3=center+direction*levels[row+1]*length_value
			var facet: Color=tint("#c0b2e6" if i%3==0 else "#f3cce2" if i%3==1 else "#bce3ed",opacity)
			r._quad(p+da*radii[row]*width,p+db*radii[row]*width,q+db*radii[row+1]*width,q+da*radii[row+1]*width,facet)
	# Tiny table facets close the two ends; this is a bevelled cut jewel,
	# with broad belt faces, rather than the generic pointed crystal helper.
	for cap in [0,levels.size()-1]:
		var p: Vector3=center+direction*levels[cap]*length_value
		for i in range(8):
			var a: float=TAU*float(i)/8.0
			var b: float=TAU*float(i+1)/8.0
			r._tri(p,p+(tangent*cos(a)+up*sin(a))*radii[cap]*width,p+(tangent*cos(b)+up*sin(b))*radii[cap]*width,tint("#f4e6eb",opacity))
	r.cast_layer=1.0

func prism_ray(center: Vector3, radial: Vector3, length_value: float, opacity: float) -> void:
	var side_axis: Vector3=Vector3.UP.cross(radial).normalized()
	var tip: Vector3=center+radial*length_value+Vector3.UP*0.05
	var ridge: Vector3=center+radial*length_value*0.46+Vector3.UP*0.10
	var left: Vector3=center+radial*length_value*0.30-side_axis*0.055
	var right: Vector3=center+radial*length_value*0.30+side_axis*0.055
	r.cast_layer=5.0
	r._tri(center,left,ridge,tint("#b6dcea",opacity*0.80))
	r._tri(left,tip,ridge,tint("#f2d8e4",opacity*0.95))
	r._tri(center,ridge,right,tint("#a8b0dc",opacity*0.76))
	r._tri(ridge,tip,right,tint("#f0e6bc",opacity))
	r.cast_layer=1.0

func moon_prism() -> void:
	if not impact_only:
		var center: Vector3 = r._point(points,head)+Vector3.UP*sin(head*PI)*0.16
		var direction: Vector3 = Vector3(sin(t*6.0)*0.3,1.0,cos(t*6.0)*0.3).normalized()
		moonstone(center,direction,0.64,0.19,t*2.3,tail)
		for i in range(3):
			var normal: Vector3 = Vector3(cos(float(i)*2.1),0.8,sin(float(i)*2.1)).normalized()
			r._arc(center,0.22+float(i)*0.04,0.011,normal,t*4.0+float(i),PI*1.45,tint("#fce7b1",tail*0.8),24)
	if t>=impact:
		for target in targets.slice(0,4):
			var envelope: float=1.0-smoothstep(0.48,1.0,after)
			var unfold: float=smoothstep(0.0,0.24,after)
			# A small camera-facing bias keeps the cut faces in front of the pixel
			# actor, while the radial formation stays anchored to the actual tile.
			var center: Vector3=target+r.readable_axis(target,axis)*0.18+Vector3.UP*0.08
			moonstone(center+Vector3.UP*after*0.10,Vector3.UP,0.56*(1.0-after*0.55),0.19*(1.0-after*0.65),after*2.0,envelope)
			for i in range(6):
				var a: float=float(i)*TAU/6.0+0.26
				var radial: Vector3=Vector3(cos(a),0,sin(a))
				var p: Vector3=center+radial*(0.20+unfold*0.34+after*0.16)+Vector3.UP*(0.12+float(i%2)*0.20+sin(after*PI)*0.26)
				moonstone(p,(radial+Vector3.UP*(0.45 if i%2==0 else -0.25)).normalized(),0.34*(1.0-after*0.6),0.09,after*3.0+a,envelope)
				prism_ray(Vector3(target.x,0.075,target.z),radial,0.34+unfold*0.34,envelope*0.86)
				r._thought_glint(p+Vector3.UP*0.09,0.065,a,envelope*0.85)
			# Tilted lunar traces connect the offset fragments in depth as they unfold.
			for band in range(3):
				var normal:Vector3=Vector3(cos(float(band)*2.1),0.65,sin(float(band)*2.1)).normalized()
				r._arc(center,0.28+unfold*0.24+float(band)*0.035,0.014,normal,after*3.0+float(band),PI*1.35,tint("#f8e5c4",envelope*0.72),18)
