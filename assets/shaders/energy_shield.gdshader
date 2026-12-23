shader_type spatial;
// 진지 에너지 실드 panel (2026-12-23): nearly invisible, lights up where it is hit.
// style 0 = amber grid panel (low levels), 1 = cyan hex cells (high levels).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.65, 0.2, 1.0);
uniform float glow = 0.0;      // 0 idle .. 1 just hit
uniform float style = 0.0;
uniform float cells = 6.0;

float hexd(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.732))), p.x);
}

void fragment() {
	vec2 uv = UV;
	float line;
	if (style < 0.5) {
		vec2 g = fract(vec2(uv.x * cells, uv.y * cells * 0.6));
		vec2 e = min(g, 1.0 - g);
		line = 1.0 - smoothstep(0.0, 0.06, min(e.x, e.y));
	} else {
		vec2 p = vec2(uv.x * cells, uv.y * cells * 0.7);
		vec2 r = vec2(1.0, 1.732);
		vec2 a = mod(p, r) - r * 0.5;
		vec2 b = mod(p - r * 0.5, r) - r * 0.5;
		vec2 c = dot(a, a) < dot(b, b) ? a : b;
		line = smoothstep(0.38, 0.47, hexd(c));
	}
	// Edges of the panel always read a little; fade top and bottom softly.
	float edge = 1.0 - smoothstep(0.0, 0.04, min(uv.x, 1.0 - uv.x));
	float vfade = smoothstep(0.0, 0.12, uv.y) * smoothstep(1.0, 0.75, uv.y);
	float a = (line * (0.10 + glow * 0.85) + glow * 0.22 + edge * 0.18 * (0.4 + glow)) * vfade;
	ALBEDO = mix(tint.rgb, vec3(1.0), glow * 0.35);
	ALPHA = clamp(a, 0.0, 1.0);
}
