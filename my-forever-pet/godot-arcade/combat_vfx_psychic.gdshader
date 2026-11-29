shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D screen_source : hint_screen_texture, repeat_disable, filter_linear;
uniform int family = 5;
void fragment() {
	float rim = pow(1.0-abs(dot(normalize(NORMAL),normalize(VIEW))),2.0);
	vec3 tint = COLOR.rgb;
	float opacity = COLOR.a;
	if (UV2.y < 0.5) {
		float ripple = sin(UV.x*36.0-UV2.x*30.0)*cos(UV.y*19.0+UV2.x*17.0);
		float contour=pow(0.5+0.5*sin(UV.x*42.0-UV2.x*18.0),10.0);
		vec2 offset = NORMAL.xy*(0.005+0.006*ripple)*opacity;
		vec3 refracted = texture(screen_source,SCREEN_UV+offset).rgb;
		tint = mix(refracted,tint,rim*0.65+0.12);
		tint += (family==13 ? vec3(0.10,0.24,0.25) : vec3(0.30,0.16,0.45))*pow(rim,3.0);
		tint += vec3(0.13,0.09,0.22)*contour*rim;
		opacity *= 0.22+rim*0.65;
	} else {
		tint += (family==13 ? vec3(0.04,0.08,0.13) : vec3(0.08,0.04,0.12))*rim;
	}
	ALBEDO = tint;
	ALPHA = opacity;
}
