extends RefCounted
# Local device-clock lighting; pure samples for all world scenes.
# Interpolated keyframes: hour, sunlight, ambient, fill, solar elevation.
# Midnight endpoints are identical. Daytime at noon retains the authored look.
const DAYLIGHT_HOURS=[0.0,4.0,5.0,6.0,7.0,8.0,11.0,14.0,16.0,17.5,18.5,19.5,21.0,24.0]
const DAYLIGHT_ENERGIES=[
	Vector4(.30,1.40,1.38,-42),Vector4(.27,1.35,1.35,-39),Vector4(.32,1.38,1.35,-34),
	Vector4(.61,1.12,1.15,-29),Vector4(.86,1.04,1.05,-35),Vector4(.97,1.0,1.0,-42),
	Vector4(1.0,1.0,1.0,-48),Vector4(1.0,1.0,1.0,-48),Vector4(.94,1.02,1.06,-40),
	Vector4(.80,1.08,1.12,-32),Vector4(.58,1.19,1.22,-29),Vector4(.33,1.38,1.37,-36),
	Vector4(.30,1.40,1.38,-42),Vector4(.30,1.40,1.38,-42)]
const DAYLIGHT_SUN_TINT=[
	Color("#8dafff"),Color("#829ff4"),Color("#a1b1ed"),Color("#ffc0a0"),Color("#ffdfae"),Color("#fff0d7"),
	Color.WHITE,Color.WHITE,Color("#ffe7bd"),Color("#ffcb8d"),Color("#ffa489"),Color("#a7b6f4"),Color("#8dafff"),Color("#8dafff")]
const DAYLIGHT_AMBIENT_TINT=[
	Color("#8da6ef"),Color("#889ee8"),Color("#9bafea"),Color("#d9c2d8"),Color("#eee0e0"),Color("#f6f0ed"),
	Color.WHITE,Color.WHITE,Color("#f4e8dd"),Color("#e7cbd6"),Color("#c3b4e3"),Color("#9aa9ee"),Color("#8da6ef"),Color("#8da6ef")]
const DAYLIGHT_BACKGROUND_TINT=[
	Color("#354674"),Color("#35426a"),Color("#4a5278"),Color("#998084"),Color("#d3bca0"),Color("#e9ddc5"),
	Color.WHITE,Color.WHITE,Color("#edd8b0"),Color("#c28d79"),Color("#88617f"),Color("#475580"),Color("#354674"),Color("#354674")]

static func profile(hour:float)->Dictionary:
	var h:float=fposmod(hour,24.0)
	var index:int=0
	while index<DAYLIGHT_HOURS.size()-2 and h>=DAYLIGHT_HOURS[index+1]:
		index+=1
	var blend:float=smoothstep(float(DAYLIGHT_HOURS[index]),float(DAYLIGHT_HOURS[index+1]),h)
	var energy:Vector4=DAYLIGHT_ENERGIES[index]
	var following:Vector4=DAYLIGHT_ENERGIES[index+1]
	var sun_tint:Color=DAYLIGHT_SUN_TINT[index]
	var ambient_tint:Color=DAYLIGHT_AMBIENT_TINT[index]
	var background_tint:Color=DAYLIGHT_BACKGROUND_TINT[index]
	return {"energy":energy.lerp(following,blend),"sun":sun_tint.lerp(DAYLIGHT_SUN_TINT[index+1],blend),"ambient":ambient_tint.lerp(DAYLIGHT_AMBIENT_TINT[index+1],blend),"background":background_tint.lerp(DAYLIGHT_BACKGROUND_TINT[index+1],blend)}

# x: nocturnal life; y: daylight insects/pollen; z: dawn mist; w: canopy sunlight.
# All weights are continuous at midnight and are purely presentational.
static func atmosphere(hour:float)->Vector4:
	var h:float=fposmod(hour,24.0)
	var day:float=smoothstep(5.0,7.5,h)*(1.0-smoothstep(17.0,19.5,h))
	var night:float=1.0-day
	var dawn:float=smoothstep(2.0,4.5,h)*(1.0-smoothstep(6.0,8.5,h))
	return Vector4(night,day,dawn,day)

# Whisperwood-specific continuous key direction and cinematic contrast.
# Keep the public energy profile unchanged for the other two biomes.
static func woods_lighting(hour:float)->Vector4:
	var h:float=fposmod(hour,24.0)
	var azimuth:float=0.0
	if h>=5.0 and h<=19.0:
		azimuth=lerpf(-78.0,43.0,smoothstep(5.0,19.0,h))
	else:
		var wrapped:float=h+24.0 if h<5.0 else h
		azimuth=lerpf(43.0,-78.0,smoothstep(19.0,29.0,wrapped))
	var daylight:float=atmosphere(h).w
	var golden:float=maxf(1.0-smoothstep(6.0,9.0,h),smoothstep(15.0,18.0,h)) * daylight
	# x azimuth; y key scale; z ambient scale; w soft canopy sun strength.
	return Vector4(azimuth,lerpf(1.0,1.08,golden),lerpf(1.12,.94,daylight),clampf(daylight*(1.0+.13*golden),0.0,1.0))

# x real shadow opacity, y depth bias, z normal bias, w dapple contrast.
# Keep softer moonlight and low-angle keys readable; preserve actual shadow
# casting geometry and keep the cosmetic overlay subordinate to the sun.
static func woods_shadow_profile(hour:float)->Vector4:
	var h:float=fposmod(hour,24.0)
	var air:=atmosphere(h)
	var elevation:float=absf(float(profile(h).energy.w))
	var low_sun:float=air.y*(1.0-smoothstep(29.0,48.0,elevation))
	return Vector4(lerpf(.46,.88,air.y)-.10*low_sun,lerpf(.065,.045,air.y)+.015*low_sun,lerpf(.38,.28,air.y)+.08*low_sun,lerpf(.48,1.0,air.y)-.12*low_sun)

static func local_hour()->float:
	if OS.is_debug_build():
		var value:String=OS.get_environment("KINDRIA_TEST_LOCAL_HOUR")
		if value.is_valid_float() and float(value)>=0.0 and float(value)<24.0:
			return float(value)
	var clock:Dictionary=Time.get_time_dict_from_system(false)
	return float(clock.hour)+float(clock.minute)/60.0+float(clock.second)/3600.0
