shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Real moss and leaf litter across the existing lowered landscape.
// Shared world-space material, no new mesh or dynamic lights.
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_nor_gl : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_nor_gl : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float surface_relief=0.0;
uniform vec4 forest_air=vec4(0.0,1.0,0.0,1.0);
uniform vec4 key_tint:source_color=vec4(1.0,.91,.75,1.0);
varying vec2 world_xz;
varying vec3 world_position;
void vertex() {
	world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_xz=world_position.xz;
}
void fragment() {
	vec2 p=world_xz;
	vec2 warp=vec2(sin(p.y*.41+sin(p.x*.27)),cos(p.x*.37-sin(p.y*.31)))*.32;
	vec2 a=(p+warp)*0.39;
	// Different orientations and periods reduce obvious repeated patches.
	vec2 b=mat2(vec2(.866,.5),vec2(-.5,.866))*(p-warp*.6)*0.63+vec2(0.37,0.19);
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
	float grain=smoothstep(.15,.80,1.0-surface.r);
	wet=clamp(wet*(.82+.18*grain)+forest_air.z*.06*patch,0.0,1.0);
	// A44.14: moisture gathers in sheltered fine texture recesses.
	// Preserve the authored bank mask and avoid uniform glossy terrain.
	float retained=wet*smoothstep(.12,.78,1.0-surface.g);
	float film=clamp(wet*.80+retained*.20,0.0,1.0);
	ALBEDO*=mix(vec3(1.0),vec3(.72,.81,.76),film);
	ROUGHNESS=mix(clamp(surface.r,.72,1.0),clamp(surface.r*.52+.07*(1.0-grain),.38,.64),film);
	AO=mix(1.0,surface.g,.68);
	SPECULAR=mix(.13,.36,film);
	// World-projected normal details on the existing heightfield: build
	// the tangent frame in view space without requiring mesh tangents.
	vec3 nm=texture(moss_nor_gl,a).rgb*2.0-1.0;
	vec3 nl=texture(litter_nor_gl,b).rgb*2.0-1.0;
	nl.xy=mat2(vec2(.866,-.5),vec2(.5,.866))*nl.xy;
	vec2 slope=mix(nl.xy,nm.xy,patch)*surface_relief*(1.0-.30*film);
	vec3 n=normalize(NORMAL);
	vec3 axis_x=(VIEW_MATRIX*vec4(1.0,0.0,0.0,0.0)).xyz;
	vec3 axis_z=(VIEW_MATRIX*vec4(0.0,0.0,1.0,0.0)).xyz;
	axis_x-=n*dot(n,axis_x);
	axis_z-=n*dot(n,axis_z);
	NORMAL=normalize(n+axis_x*slope.x+axis_z*slope.y);
	// Restrained aerial perspective follows the same local-hour palette
	// as the tree crowns. It never changes tactical floor visibility.
	float distance_air=smoothstep(9.0,28.0,length(world_position-CAMERA_POSITION_WORLD));
	vec3 air_tint=mix(vec3(.10,.16,.25),vec3(.23,.31,.24),forest_air.y);
	air_tint=mix(air_tint,key_tint.rgb,forest_air.z*.07);
	ALBEDO=mix(ALBEDO,air_tint,distance_air*(.08+.10*forest_air.z));
}
