shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// A35 candidate: existing indexed tactical floor, three real CC0
// materials, deterministic world-space blend and retained contact shading.
uniform sampler2D path_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_nor_gl : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_nor_gl : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_nor_gl : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D path_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap, repeat_enable;
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	// Different repeat periods; no tile borders or camera-relative noise.
	vec2 p=world_xz;
	vec2 uv0=p*0.56;
	vec2 uv1=p*0.43+vec2(0.29,0.71);
	vec2 uv2=p*0.67+vec2(0.63,0.19);
	float broad=sin(p.x*0.52+sin(p.y*0.71))*cos(p.y*0.48+sin(p.x*0.37));
	float fine=sin(p.x*1.37+sin(p.y*1.09))*cos(p.y*1.54-sin(p.x*0.68));
	float edge=1.0-clamp(dot(COLOR.rgb,vec3(0.333333)),0.0,1.0);
	float moss=smoothstep(-0.15,0.62,broad*0.68+fine*0.32+edge*1.1)*0.79;
	float litter=smoothstep(-0.24,0.67,-broad*0.58+fine*0.42)*0.67;
	vec3 weights=vec3((1.0-moss)*(1.0-litter),moss,(1.0-moss)*litter);
	vec3 base=texture(path_albedo,uv0).rgb*weights.x
		+texture(moss_albedo,uv1).rgb*weights.y
		+texture(litter_albedo,uv2).rgb*weights.z;
	vec3 n=texture(path_nor_gl,uv0).rgb*weights.x
		+texture(moss_nor_gl,uv1).rgb*weights.y
		+texture(litter_nor_gl,uv2).rgb*weights.z;
	vec2 surface=texture(path_surface,uv0).rg*weights.x
		+texture(moss_surface,uv1).rg*weights.y
		+texture(litter_surface,uv2).rg*weights.z;
	// Restrained warm palette, readable paths, inherited wall contact gradient.
	float sun_patch=sin(p.x*1.31+sin(p.y*0.82))*cos(p.y*1.17+sin(p.x*0.67));
	float branch_mask=sin(p.x*2.21+sin(p.y*1.6)*1.3)*cos(p.y*2.7+sin(p.x*.89));
	float gaps=smoothstep(0.04,0.66,branch_mask*0.42+sun_patch*0.58);
	// Suppress yellow gravel appearance and high-frequency contrast at gameplay distance.
	vec3 soil=vec3(0.115,0.100,0.058);
	vec3 green_soil=vec3(0.070,0.115,0.051);
	float luminance=dot(base,vec3(0.2126,0.7152,0.0722));
	vec3 softened=mix(vec3(luminance),base,0.64);
	vec3 art_base=mix(soil,green_soil,moss);
	ALBEDO=mix(art_base,softened*vec3(0.83,0.79,0.61),0.58);
	ALBEDO*=mix(vec3(1.0),COLOR.rgb,0.78);
	ALBEDO*=mix(vec3(1.0),vec3(1.17,1.10,0.88),gaps*0.46);
	NORMAL_MAP=normalize(n*2.0-1.0+vec3(0.0,0.0,0.0001))*0.5+0.5;
	NORMAL_MAP_DEPTH=0.24;
	ROUGHNESS=clamp(surface.r,0.58,1.0);
	AO=mix(1.0,surface.g,0.65);
	SPECULAR=0.22;
}
