shader_type spatial;
// Inverted-hull outline (second pass) pushed out in screen space, so the
// edge is the same few pixels thick at any zoom: keeps the hero readable
// over any floor.
render_mode unshaded, cull_front, shadows_disabled;
uniform vec4 col : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float width_px = 1.6;
// Hero only: body regions pulled in under worn armour (see hero_look.gdshader).
uniform int hide_bits = 0;
// Regions under a piece with holes (vests, trousers): kept, pulled in a
// little so they show only through the gaps.
uniform int shrink_bits = 0;
varying float hidden;

void vertex() {
	int reg = int(COLOR.g * 10.0 + 0.5);
	// Pulled-in regions lose their outline too: its hull showed as a black
	// blot through the gaps of the piece over them.
	int gone = hide_bits | shrink_bits;
	hidden = (gone != 0 && reg > 0 && ((gone >> reg) & 1) == 1) ? 1.0 : 0.0;
	if (reg > 0 && ((shrink_bits >> reg) & 1) == 1) {
		VERTEX -= NORMAL * 0.02;
	}
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = mat3(PROJECTION_MATRIX) * (MODELVIEW_NORMAL_MATRIX * NORMAL);
	vec2 dir = length(n.xy) > 0.0001 ? normalize(n.xy) : vec2(0.0);
	clip.xy += dir / VIEWPORT_SIZE * width_px * 2.0 * clip.w;
	POSITION = clip;
}

void fragment() {
	if (hidden > 0.5) {
		discard;
	}
	ALBEDO = col.rgb;
}
