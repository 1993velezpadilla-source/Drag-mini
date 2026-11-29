shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform int family = 0;
varying vec3 local_position;
void vertex() {
	local_position = VERTEX;
}
float turbulence(vec3 p) {
	return 0.5 + 0.25*sin(p.x*8.7 + sin(p.y*9.1)) + 0.25*sin(p.z*11.3 + p.y*7.6);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float opacity = COLOR.a;
	float phase = UV2.x;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0-facing, 2.0);
	if (family == 0 && UV2.y < 1.5) {
		float gas = turbulence(local_position*1.3 + vec3(-phase*5.0,-phase*3.0,phase));
		float hot = smoothstep(0.28,0.9,gas + (1.0-UV.x)*0.28);
		base = mix(base*vec3(0.8,0.35,0.2), vec3(1.0,0.84,0.32), hot*0.9);
		opacity *= smoothstep(0.18,0.64,gas-UV.x*0.15) * mix(0.16,0.95,pow(facing,0.65));
		opacity *= smoothstep(0.0,0.12,UV.x) * (1.0-smoothstep(0.72,1.0,UV.x));
	} else if (family == 1) {
		float flow = sin(UV.x*58.0-phase*72.0 + sin(local_position.y*12.0))*0.5+0.5;
		float sheen = pow(max(0.0,dot(reflect(-normalize(VIEW),normalize(NORMAL)),normalize(vec3(-0.4,0.8,0.7)))),18.0);
		base = mix(base*0.68,base*1.22, facing*0.6+flow*0.2);
		base += vec3(0.3,0.65,0.7)*rim*0.5 + vec3(sheen*0.8);
	} else if (family == 2) {
		base *= 0.85 + 0.15*sin(phase*120.0);
	} else if (family == 3) {
		float light = max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.35,1.0,0.4))));
		base *= 0.55 + 0.55*light;
		base += vec3(0.09,0.14,0.02)*rim;
	} else if (family == 4) {
		float light = max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.4,1.0,0.6))));
		float grain = turbulence(local_position*6.0);
		base *= (0.5 + light*0.7)*(0.84+grain*0.22);
	}
	if (UV2.y > 1.5) {
		// Matte smoke/dust and solid ember streaks keep their own values.
		base = COLOR.rgb;
	}
	ALBEDO = clamp(base,vec3(0.0),vec3(1.0));
	ALPHA = clamp(opacity,0.0,1.0);
}
