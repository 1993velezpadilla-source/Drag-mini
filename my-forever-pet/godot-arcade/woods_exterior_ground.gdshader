shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Real moss and leaf litter across the existing lowered landscape.
// Four texture samplers, no new mesh, tangent dependency or dynamic lights.
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap, repeat_enable;
varying vec2 world_xz;
void vertex() {
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}
void fragment() {
	vec2 p=world_xz;
	vec2 a=p*0.39;
	vec2 b=p*0.63+vec2(0.37,0.19);
	float broad=sin(p.x*.29+sin(p.y*.51))*cos(p.y*.32+sin(p.x*.41));
	float fine=sin(p.x*.91+sin(p.y*.84))*cos(p.y*.73-sin(p.x*.61));
	float patch=smoothstep(-.28,.58,broad*.72+fine*.28);
	vec3 moss=texture(moss_albedo,a).rgb;
	vec3 litter=texture(litter_albedo,b).rgb;
	vec3 texture_color=mix(litter*vec3(.66,.61,.44),moss*vec3(.54,.73,.50),patch);
	vec3 woodland=mix(vec3(.068,.059,.036),vec3(.045,.093,.044),patch);
	// Preserve continuous vertex contact shading and depth gradient.
	vec3 depth_tint=clamp(COLOR.rgb*1.65,vec3(.15),vec3(1.0));
	ALBEDO=mix(woodland,texture_color,.65)*depth_tint;
	vec2 surface=mix(texture(litter_surface,b).rg,texture(moss_surface,a).rg,patch);
	// A38.7: vertex alpha is the local wetness of a real spring bank.
	// Fine texture roughness breaks up highlights instead of making mud glassy.
	float wet=clamp(COLOR.a,0.0,1.0);
	wet*=mix(.65,1.0,patch);
	ALBEDO*=mix(1.0,.79,wet);
	ROUGHNESS=mix(clamp(surface.r,.72,1.0),clamp(surface.r*.52,.38,.60),wet);
	AO=mix(1.0,surface.g,.55);
	SPECULAR=mix(.13,.30,wet);
}
