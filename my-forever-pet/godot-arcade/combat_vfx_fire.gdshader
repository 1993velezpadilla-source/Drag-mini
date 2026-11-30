shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D scene_colour : hint_screen_texture, repeat_disable, filter_linear;
uniform int family = 0;
varying vec3 gas_position;
void vertex() { gas_position=VERTEX; }
float gas(vec3 p) {
	vec3 q=p*7.0;
	float a=sin(q.x+sin(q.z*0.8))*cos(q.y*0.7-q.z);
	float b=sin(q.x*1.9+q.y*1.4)*cos(q.z*1.6-q.y*0.8);
	return clamp(0.5+a*0.25+b*0.18,0.0,1.0);
}
void fragment() {
	float phase=UV2.x;
	float facing=abs(dot(normalize(NORMAL),normalize(VIEW)));
	float density=gas(gas_position+vec3(-phase*2.6,-phase*1.8,phase*0.4));
	float filament=gas(gas_position*vec3(1.1,1.7,1.1)+vec3(-phase*4.0,phase*2.0,0.0));
	vec3 colour=COLOR.rgb;
	float alpha=COLOR.a;
	if (UV2.y < 0.25) {
		vec2 distortion=NORMAL.xy*sin(gas_position.y*16.0-phase*42.0)*0.006;
		colour=texture(scene_colour,SCREEN_UV+distortion*alpha).rgb;
		alpha*=pow(facing,2.0);
	} else if (UV2.y < 1.5) {
		float heat=smoothstep(0.18,0.87,density*0.72+filament*0.28);
		colour=mix(vec3(0.68,0.075,0.008),vec3(1.0,0.72,0.17),heat);
		colour=mix(colour, COLOR.rgb, 0.16);
		colour=mix(colour,vec3(1.0,0.96,0.63),pow(heat,4.0)*0.5);
		alpha*=smoothstep(0.08,0.49,density)*(0.32+0.68*pow(facing,0.65));
		if (UV2.y>1.15) colour=mix(vec3(1.0,0.74,0.22),vec3(1.0,0.99,0.82),heat);
		if (UV2.y > 0.75) {
			alpha*=smoothstep(0.0,0.12,UV.x)*(1.0-smoothstep(0.70,1.0,UV.x));
		} else {
			alpha*=0.8;
		}
	}
	ALBEDO=colour;
	if (UV2.y >= 0.25 && UV2.y < 1.5) { EMISSION=colour*0.22; }
	ALPHA=alpha;
}
