shader_type spatial;
// 진지 전기장 (was 철조망): a thin strip of flickering arcs on the floor.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.65, 0.2, 1.0);
uniform float power = 1.0;
uniform float seed = 0.0;

float h(float x) { return fract(sin(x * 127.1 + seed * 31.7) * 43758.5453); }

void fragment() {
	float t = floor(TIME * 12.0);
	float y = UV.y - 0.5;
	float acc = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i) + t * 3.0;
		float ph = h(k) * 6.28;
		float wave = sin(UV.x * (14.0 + h(k + 1.0) * 10.0) + ph) * 0.22 + sin(UV.x * 37.0 + ph * 2.0) * 0.07;
		acc += 1.0 - smoothstep(0.0, 0.035, abs(y - wave));
	}
	float rail = 1.0 - smoothstep(0.0, 0.05, abs(abs(y) - 0.42));
	float ends = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.25);
	ALPHA = clamp((acc * 0.85 + rail * 0.45) * ends * power, 0.0, 1.0);
}
