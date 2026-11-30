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
	"eos_517": Vector2(0.31,0.42), # comet charge
	"eos_272": Vector2(0.36,0.48),
	"eos_041": Vector2(0.32,0.40),
	"eos_519": Vector2(0.24,0.46),
	"eos_524": Vector2(0.33,0.48),
	"lib_fire_2": Vector2(0.34,0.43),
	"alt_nova_wisp": Vector2(0.28,0.36),
	"lib_fire_3": Vector2(0.30,0.44),
	"lib_fire_1": Vector2(0.11,0.19),
	"nova_bolt": Vector2(0.22,0.33),
	"eos_052": Vector2(0.25,0.31),
	"eos_149": Vector2(0.28,0.37),
	"eos_047": Vector2(0.23,0.36),
	"eos_223": Vector2(0.35,0.48),
}

const STATUS_IDS: Array[String] = ["eos_047","eos_223"]

static func finish_phase(id: String) -> String:
	return "status" if id in STATUS_IDS else "impact"

static func has_cue(id: String, phase: String) -> bool:
	return CUE_DURATIONS.has(id) and (phase == "launch" or phase == finish_phase(id))

static func pulse(p: float, center: float, width: float) -> float:
	return exp(-pow((p-center)/width,2.0))

static func render(id: String, phase: String, variant: int, rate: int = 22050) -> PackedByteArray:
	var durations: Vector2 = CUE_DURATIONS[id]
	var contact: bool = phase == finish_phase(id)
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
			"eos_272":
				if contact:
					var blast: float = pulse(p,0.10,0.13)+pulse(p,0.29,0.22)*0.48
					value = (low*1.28+mid*0.76+sin(TAU*t*tuning*(59.0-24.0*p))*0.62)*blast+crack*0.34*pulse(p,0.50,0.30)
				else:
					value = (low*0.66+mid*0.80+sin(TAU*t*tuning*(92.0+190.0*p))*0.31)*smoothstep(0.0,0.85,p)
			"eos_041":
				if contact:
					value = (hiss*0.78+mid*0.57)*pulse(p,0.20,0.30)+sin(TAU*t*tuning*(570.0-430.0*p))*0.22*pulse(p,0.16,0.20)
				else:
					value = (hiss*0.48+sin(TAU*t*tuning*(280.0+680.0*p))*0.24)*smoothstep(0.0,0.80,p)+mid*0.35*p
			"eos_519":
				var bubble: float = pulse(p,0.14,0.08)+pulse(p,0.39,0.10)*0.8+pulse(p,0.67,0.12)*0.65
				if contact:
					value = (sin(TAU*t*tuning*(106.0-54.0*p))*0.38+low*0.78)*bubble+crack*0.48*(1.0-p)+mid*0.24
				else:
					value = (low*0.76+mid*0.51)*bubble+crack*0.23
			"eos_524":
				var coil: float = 0.32+0.68*pow(absf(sin(PI*p*(4.0 if contact else 2.5))),2.0)
				if contact:
					value = (low*0.83+mid*0.72+sin(TAU*t*tuning*(143.0-53.0*p))*0.23)*coil+crack*0.37*(1.0-p)
				else:
					value = (mid*0.73+hiss*0.23+sin(TAU*t*tuning*(110.0+105.0*p))*0.21)*coil
			"lib_fire_2":
				var braid: float = 0.60+0.40*pow(absf(sin(TAU*t*15.0)),2.0)
				if contact:
					value = (mid*0.86+low*0.72)*pulse(p,0.16,0.25)+hiss*0.42*braid*(1.0-p)
				else:
					value = (mid*0.78+hiss*0.38+sin(TAU*t*tuning*(165.0+70.0*p))*0.19)*braid
			"alt_nova_wisp":
				var orbit: float = 0.34+0.66*pow(absf(sin(PI*p*7.0)),3.0)
				if contact:
					value = (crack*0.39+hiss*0.46+sin(TAU*t*tuning*(760.0-360.0*p))*0.16)*orbit*(1.0-p)
				else:
					value = (mid*0.36+sin(TAU*t*tuning*(440.0+130.0*p))*0.22+crack*0.32)*orbit
			"lib_fire_3":
				var suction: float = pow(p,1.4)
				if contact:
					value = (low*0.82+sin(TAU*t*tuning*(190.0-130.0*p))*0.33)*pulse(p,0.29,0.23)+crack*0.26*(1.0-p)
				else:
					value = (mid*0.66+hiss*0.34)*suction+sin(TAU*t*tuning*(90.0+290.0*p))*0.24*suction
			"lib_fire_1":
				if contact:
					value = (hiss*0.70+crack*0.38)*pulse(p,0.13,0.10)+mid*0.32*pulse(p,0.35,0.20)
				else:
					value = (hiss*0.47+sin(TAU*t*tuning*(1300.0-950.0*p))*0.30)*pulse(p,0.38,0.30)
			"nova_bolt":
				if contact:
					value = (low*0.68+mid*0.60)*pulse(p,0.10,0.18)+sin(TAU*t*tuning*(810.0-420.0*p))*0.26*pulse(p,0.37,0.24)+crack*0.24*(1.0-p)
				else:
					value = (sin(TAU*t*tuning*(380.0+360.0*p))*0.31+sin(TAU*t*tuning*(570.0+540.0*p))*0.14+mid*0.48)*pulse(p,0.58,0.32)
			"eos_052":
				var rotation: float = 0.30+0.70*pow(absf(sin(PI*p*6.0)),2.0)
				if contact:
					value = (sin(TAU*t*tuning*(101.0-48.0*p))*0.43+low*0.65)*pulse(p,0.14,0.15)+crack*0.36*rotation*(1.0-p)
				else:
					value = (mid*0.76+hiss*0.39+low*0.36)*rotation
			"eos_149":
				if contact:
					value = (mid*0.52+sin(TAU*t*tuning*(520.0-220.0*p))*0.29+sin(TAU*t*tuning*(780.0-330.0*p))*0.13)*pulse(p,0.23,0.28)+crack*0.22*(1.0-p)
				else:
					value = (hiss*0.32+mid*0.48+sin(TAU*t*tuning*(310.0+210.0*p))*0.26)*pulse(p,0.48,0.34)
			"eos_047":
				var seal: float = pulse(p,0.18,0.085)+pulse(p,0.42,0.085)*0.75+pulse(p,0.66,0.085)*0.55
				if contact:
					value = (sin(TAU*t*tuning*(215.0-85.0*p))*0.29+crack*0.40+mid*0.29)*seal
				else:
					value = (hiss*0.23+sin(TAU*t*tuning*(430.0-170.0*p))*0.28)*seal
			"eos_223":
				var rise: float = pulse(p,0.58,0.36)
				if contact:
					value = (sin(TAU*t*tuning*392.0)*0.26+sin(TAU*t*tuning*588.0)*0.17+sin(TAU*t*tuning*784.0)*0.09+mid*0.18)*pulse(p,0.35,0.37)
				else:
					value = (sin(TAU*t*tuning*(260.0+130.0*p))*0.26+sin(TAU*t*tuning*(390.0+195.0*p))*0.15+hiss*0.18)*rise
		var edge: float = smoothstep(0.0,0.045,p)*(1.0-smoothstep(0.75,1.0,p))
		var signal_value: float = value*edge*0.86
		pcm.encode_s16(i*2,roundi(clampf(signal_value/(1.0+absf(signal_value)*0.38),-0.95,0.95)*32767.0))
	return pcm
