shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform int family = 2;
void fragment() {
	ALBEDO = COLOR.rgb * (1.1 + 0.15*sin(UV2.x*150.0));
	ALPHA = COLOR.a;
}
