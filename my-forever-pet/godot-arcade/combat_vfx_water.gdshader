shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D scene_colour : hint_screen_texture, repeat_disable, filter_linear;
uniform int family = 1;
varying vec3 liquid_position;
void vertex() { liquid_position=VERTEX; }
void fragment() {
	vec3 normal=normalize(NORMAL);
	float facing=abs(dot(normal,normalize(VIEW)));
	float rim=pow(1.0-facing,2.3);
	float phase=UV2.x;
	vec3 colour=COLOR.rgb;
	float alpha=COLOR.a;
	if (UV2.y<1.5) {
		float flow=sin(UV.x*52.0-phase*58.0+sin(liquid_position.y*15.0))*0.5+0.5;
		float caustic=pow(0.5+0.5*sin(liquid_position.x*18.0+liquid_position.z*13.0-phase*26.0),5.0);
		vec2 offset=normal.xy*(0.004+flow*0.002)*alpha;
		vec3 behind=texture(scene_colour,SCREEN_UV+offset).rgb;
		float sheen=pow(max(0.0,dot(reflect(-normalize(VIEW),normal),normalize(vec3(-0.4,0.8,0.7)))),22.0);
		colour=mix(colour*0.7,behind*vec3(0.3,0.72,0.9),0.18);
		colour+=vec3(0.18,0.48,0.6)*rim+vec3(0.75,0.93,1.0)*sheen*0.6;
		colour+=vec3(0.07,0.24,0.28)*caustic*flow;
		alpha*=0.82+rim*0.18;
	} else if (UV2.y<2.5) {
		colour=mix(colour,vec3(0.94,1.0,1.0),0.25+rim*0.2);
	} else {
		colour=COLOR.rgb*(0.75+facing*0.25);
	}
	ALBEDO=colour;
	ALPHA=alpha;
}
