shader_type spatial;
// Inverted-hull outline (second pass) pushed out in screen space, so the
// edge is the same few pixels thick at any zoom: keeps the hero readable
// over any floor.
render_mode unshaded, cull_front, shadows_disabled;
uniform vec4 col : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float width_px = 1.6;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = mat3(PROJECTION_MATRIX) * (MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 dir = length(n.xy) > 0.0001 ? normalize(n.xy) : vec2(0.0);
	clip.xy += dir / VIEWPORT_SIZE * width_px * 2.0 * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = col.rgb;
}
