shader_type spatial;
render_mode specular_disabled;
// The ground of a ruin: a base, and road (r), grass (g), rubble (b) and
// paving (a) blended in by a coarse painted mask whose edges the textures'
// own grain breaks up.
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D t_base : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_road : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_rub : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t_pave : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 c_base : source_color;
uniform vec3 c_rub : source_color;
varying vec2 wp;

void vertex() {
	wp = VERTEX.xz;
}

void fragment() {
	vec3 b = texture(t_base, wp / 3.0).rgb;
	float n1 = texture(t_rub, wp / 9.0).g;
	// Differences of one texture at three scales: noise with no drift, so
	// the road stays under its markings.
	float a1 = texture(t_rub, wp / 23.0).g;
	vec4 m = texture(mask, UV + vec2(a1 - texture(t_rub, wp.yx / 27.0).g, n1 - a1) * 0.1);
	float e = (n1 + b.g) * 0.5 - 0.4;
	vec3 c = b * c_base;
	c = mix(c, texture(t_pave, wp / 3.2).rgb * vec3(0.6, 0.56, 0.5), smoothstep(0.42, 0.6, m.a + e * 0.5));
	float road = smoothstep(0.45, 0.62, m.r + e * 0.5);
	c = mix(c, texture(t_road, wp / 5.0).rgb * vec3(0.46, 0.45, 0.45), road);
	c = mix(c, texture(t_grass, wp / 3.4).rgb * vec3(0.44, 0.47, 0.34), smoothstep(0.45, 0.7, m.g + (n1 - 0.45) * 2.0 + e * 0.8) * (1.0 - 0.8 * road));
	c = mix(c, texture(t_rub, wp / 2.6).rgb * c_rub, smoothstep(0.35, 0.7, m.b + e * 0.9));
	ALBEDO = c * (0.72 + n1 * 0.6);
	ROUGHNESS = 1.0;
}
