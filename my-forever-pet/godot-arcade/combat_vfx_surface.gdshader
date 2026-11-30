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
	} else if (family == 4 || family == 7) {
		float light = max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.4,1.0,0.6))));
		float grain = turbulence(local_position*6.0);
		base *= (0.5 + light*0.7)*(0.84+grain*0.22);
	}
	if (family == 6) {
		float plane=pow(max(0.0,dot(reflect(-normalize(VIEW),normalize(NORMAL)),normalize(vec3(-0.4,0.8,0.7)))),25.0);
		base=COLOR.rgb*(0.72+facing*0.24)+vec3(0.3,0.5,0.6)*rim+vec3(plane*0.65);
	} else if (family == 8) {
		float pulse=0.5+0.5*sin(local_position.y*17.0+local_position.x*9.0-phase*15.0);
		base=COLOR.rgb*(0.65+facing*0.25+pulse*0.12);
		base+=vec3(0.20,0.17,0.13)*pow(rim,3.0);
	} else if (family == 9) {
		base=COLOR.rgb+vec3(0.08,0.12,0.13)*rim;
		opacity*=0.5+facing*0.5;
	} else if (family == 10 || family == 11 || family == 12) {
		float light=max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.35,1.0,0.6))));
		base=COLOR.rgb*(0.58+light*0.55);
		if (family==12) base+=vec3(0.12,0.16,0.05)*rim;
	} else if (family == 14) {
		float iridescence=0.5+0.5*sin(local_position.y*9.0-phase*8.0);
		base=COLOR.rgb+vec3(0.13,0.09,0.18)*rim*iridescence;
	} else if (family == 15) {
		base=COLOR.rgb*(0.65+facing*0.25)+vec3(0.06,0.035,0.10)*rim;
	} else if (family == 16) {
		float light=max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.4,1.0,0.5))));
		float gleam=pow(max(0.0,dot(reflect(-normalize(VIEW),normalize(NORMAL)),normalize(vec3(-0.4,0.8,0.7)))),18.0);
		base=COLOR.rgb*(0.50+light*0.65)+vec3(0.9,0.95,1.0)*gleam*0.55+vec3(0.13,0.18,0.22)*rim;
	} else if (family == 17) {
		base=COLOR.rgb+vec3(0.15,0.07,0.14)*rim;
	}
	if (family == 14 && UV2.y > 3.5 && UV2.y < 4.5) {
		// Twister sheets: coherent advected density, dark interior and lit folds.
		// Vertex deformation supplies volume; the material breaks up the sheets.
		float density=turbulence(local_position*1.8+vec3(phase*0.8,-phase*3.8,phase*0.5));
		float fold=max(0.0,dot(normalize(NORMAL),normalize(vec3(-0.45,0.85,0.3))));
		base=mix(vec3(0.18,0.28,0.31),COLOR.rgb,0.50+fold*0.42);
		base+=vec3(0.08,0.10,0.10)*rim;
		opacity*=(0.45+0.55*smoothstep(0.14,0.54,density))*(0.70+fold*0.30);
	} else if (family == 17 && UV2.y > 4.5) {
		// Moonstone cut faces retain their plane normals and pearlescent body.
		vec3 n=normalize(NORMAL);
		float light=max(0.0,dot(n,normalize(vec3(-0.4,0.9,0.5))));
		float spec=pow(max(0.0,dot(reflect(-normalize(VIEW),n),normalize(vec3(-0.3,0.8,0.6)))),28.0);
		float pearl=0.5+0.5*sin(n.x*3.8+n.z*2.6+phase*1.8);
		base=COLOR.rgb*(0.64+light*0.44);
		base+=mix(vec3(0.06,0.11,0.16),vec3(0.16,0.05,0.13),pearl)*rim;
		base+=vec3(0.95,0.94,0.85)*spec*0.46;
	} else if (UV2.y > 1.5) {
		// Matte smoke/dust and solid ember streaks keep their own values.
		base = COLOR.rgb;
	}
	ALBEDO = clamp(base,vec3(0.0),vec3(1.0));
	ALPHA = clamp(opacity,0.0,1.0);
}
