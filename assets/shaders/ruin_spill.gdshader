shader_type spatial;
render_mode specular_disabled, depth_draw_never;
// Grit spilt over a floor: the vertex alpha says how thick, the texture's
// own grain where it breaks up.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 c_rub : source_color;

void fragment() {
	vec3 c = texture(tex, UV / 2.2).rgb;
	float grain = texture(tex, UV / 1.1 + 0.3).g;
	ALBEDO = c * c_rub;
	ALPHA = smoothstep(0.32, 0.72, COLOR.a + (grain - 0.32) * 1.6);
	ROUGHNESS = 1.0;
}
