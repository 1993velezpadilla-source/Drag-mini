extends RefCounted
# Original procedural fire Foley. Each cue is composed per move and phase;
# only the filtered combustion noise and deterministic PCM writer are shared.
const CUE_DURATIONS: Dictionary = {
	"eos_053": Vector2(0.29,0.34), # pressurized flame jet / expanding combustion
	"eos_291": Vector2(0.28,0.38), # spinning air / persistent rotating fire
	"eos_262": Vector2(0.13,0.22), # small ignition / sharp spark scatter
	"eos_157": Vector2(0.26,0.40), # accelerating five-lobe burst / heavy detonation
	"eos_278": Vector2(0.32,0.44), # subterranean rumble / multiple vents
	"eos_230": Vector2(0.30,0.36),
	"eos_292": Vector2(0.18,0.28),
	"eos_276": Vector2(0.24,0.32),
	"eos_522": Vector2(0.19,0.26),
	"eos_517": Vector2(0.31,0.42), # hot air front / spreading dry hiss
}

static func has_cue(id: String, phase: String) -> bool:
	return CUE_DURATIONS.has(id) and phase in ["launch","impact"]

static func pulse(p: float, center: float, width: float) -> float:
	return exp(-pow((p-center)/width,2.0))

static func render(id: String, phase: String, variant: int, rate: int = 22050) -> PackedByteArray:
	var durations: Vector2 = CUE_DURATIONS[id]
	var contact: bool = phase == "impact"
	var duration: float = durations.y if contact else durations.x
	var count: int = maxi(2,roundi(duration*rate))
	var pcm := PackedByteArray()
	pcm.resize(count*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = posmod(hash(id+":"+phase+":"+str(variant)),2147483647)
	var low: float = 0.0
	var mid: float = 0.0
	var crack: float = 0.0
	var tuning: float = 1.0+float(variant-1)*0.025
	for i in range(count):
		var t: float = float(i)/float(rate)
		var p: float = float(i)/float(count-1)
		var n: float = rng.randf_range(-1.0,1.0)
		low = lerpf(low,n,0.035)
		mid = lerpf(mid,n,0.20)
		var hiss: float = n-mid
		crack = crack*0.88
		if absf(n)>0.986: crack = n
		var value: float = 0.0
		match id:
			"eos_053":
				if contact:
					value = (mid*0.72+low*0.95+sin(TAU*t*74.0*tuning)*0.24)*pulse(p,0.15,0.28)+crack*0.22*(1.0-p)
				else:
					value = (mid*0.96+hiss*0.30)*(0.52+0.48*smoothstep(0.0,0.36,p))*(0.86+0.14*sin(TAU*t*27.0))+low*0.40
			"eos_291":
				var rotation: float = 0.22+0.78*pow(absf(sin(PI*p*(5.0 if contact else 3.0))),2.0)
				value = (mid*0.68+low*0.54+hiss*0.24+sin(TAU*t*tuning*(114.0-38.0*p))*0.13)*rotation
				if contact: value += crack*0.22*(1.0-p)
			"eos_262":
				if contact:
					value = (hiss*0.80+crack*0.42)*pulse(p,0.13,0.11)+crack*0.32*pulse(p,0.52,0.28)
				else:
					value = (hiss*0.54+mid*0.45+sin(TAU*t*tuning*(850.0-530.0*p))*0.17)*pulse(p,0.32,0.28)
			"eos_157":
				if contact:
					value = (low*1.10+mid*0.78+sin(TAU*t*tuning*(86.0-42.0*p))*0.50)*pulse(p,0.12,0.24)
					value += (hiss*0.38+crack*0.34)*pulse(p,0.46,0.32)
				else:
					value = (mid*0.68+low*0.66+sin(TAU*t*tuning*(130.0+180.0*p))*0.22)*smoothstep(0.0,0.75,p)
			"eos_278":
				var rumble: float = low*1.15+sin(TAU*t*tuning*(55.0-18.0*p))*0.30
				if contact:
					var vents: float = pulse(p,0.14,0.13)+pulse(p,0.36,0.11)*0.84+pulse(p,0.57,0.12)*0.66
					value = rumble*vents+mid*0.65*vents+crack*0.34*(1.0-p)
				else:
					value = rumble*smoothstep(0.0,0.65,p)+crack*0.25*pulse(p,0.76,0.20)
			"eos_230":
				var sweep: float = pulse(p,0.46,0.34) if not contact else pulse(p,0.32,0.38)
				value = (hiss*0.56+mid*0.70+low*0.28)*sweep*(0.83+0.17*sin(TAU*t*12.0))
				if contact: value += crack*0.18*pulse(p,0.65,0.28)
			"eos_292":
				if contact:
					value = (sin(TAU*t*tuning*(132.0-69.0*p))*0.58+mid*0.70)*pulse(p,0.10,0.13)+crack*0.34*pulse(p,0.30,0.20)
				else:
					value = (hiss*0.40+mid*0.76)*pulse(p,0.63,0.24)
			"eos_276":
				if contact:
					value = (sin(TAU*t*tuning*(89.0-30.0*p))*0.53+low*0.70)*pulse(p,0.17,0.18)+hiss*0.48*pulse(p,0.39,0.33)
				else:
					value = (hiss*0.68+sin(TAU*t*tuning*(370.0+420.0*p))*0.17)*pulse(p,0.48,0.33)+mid*0.35*pulse(p,0.75,0.20)
			"eos_522":
				if contact:
					var bite: float = pulse(p,0.12,0.065)+pulse(p,0.27,0.075)*0.72
					value = (hiss*0.72+sin(TAU*t*tuning*220.0)*0.27)*bite+crack*0.45*pulse(p,0.58,0.27)
				else:
					value = (hiss*0.36+mid*0.51)*pulse(p,0.23,0.18)+crack*0.31*pulse(p,0.66,0.17)
			"eos_517":
				if contact:
					value = (low*1.14+sin(TAU*t*tuning*(68.0-32.0*p))*0.56+mid*0.62)*pulse(p,0.13,0.22)+crack*0.39*pulse(p,0.50,0.34)
				else:
					value = (low*0.88+mid*0.83+hiss*0.24)*smoothstep(0.0,0.72,p)+sin(TAU*t*tuning*(85.0+95.0*p))*0.25*p
		var edge: float = smoothstep(0.0,0.045,p)*(1.0-smoothstep(0.75,1.0,p))
		var signal_value: float = value*edge*0.86
		pcm.encode_s16(i*2,roundi(clampf(signal_value/(1.0+absf(signal_value)*0.38),-0.95,0.95)*32767.0))
	return pcm
