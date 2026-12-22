shader_type spatial;
// Gun finish by grade: each grade its own colour family and material
// (rust, worn wood, hydro-dip camo, cerakote, wraps, gloss paint, glowing
// inlays), keeping the model texture's detail as shading. Hardware (the
// darkest bits: screws, rails, bore) stays dark.
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
// 0 keep, 1 rust, 2 blotch camo, 3 solid, 4 multicam, 5 two-tone, 6 digital,
// 7 hex, 8 gloss furniture + carbon receiver, 9 damascus steel + walnut,
// 10 black with engraved gold scrollwork and gold small parts
uniform int mode = 0;
uniform vec4 c1 : source_color = vec4(0.2);
uniform vec4 c2 : source_color = vec4(0.3);
uniform vec4 c3 : source_color = vec4(0.4);
uniform vec4 c4 : source_color = vec4(0.5);
uniform float scale = 8.0;
uniform float rough = 0.6;
uniform float metal = 0.3;
uniform vec4 glow_col : source_color = vec4(0.0);
uniform float glow = 0.0;
uniform vec4 rim_col : source_color = vec4(0.0);
uniform float rim = 0.0;
// Two-tone split in model space: stock behind zcut, grip and magazine below ycut.
uniform float zcut = 0.12;
uniform float ycut = -0.06;
varying vec3 mpos;

void vertex() {
	mpos = VERTEX;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.03 + 3.1) * 0.3 + vnoise(p * 4.1 + 7.7) * 0.15; }
vec2 carbon(vec2 p) {
	vec2 c = floor(p);
	float dir = mod(c.x + c.y, 2.0);
	vec2 f = fract(p);
	return vec2(dir, 0.5 + 0.5 * sin((dir < 0.5 ? f.x : f.y) * 3.1416));
}
float scroll(vec2 p) {
	float a = abs(sin(p.x + 1.6 * sin(p.y * 0.9 + 0.7 * sin(p.x * 0.5))));
	float b = abs(sin(p.y * 1.1 + 1.4 * sin(p.x * 0.8 + 2.0)));
	return max(1.0 - smoothstep(0.0, 0.14, a), 1.0 - smoothstep(0.0, 0.12, b));
}
vec3 pal4(float a, float b) {
	vec3 col = c1.rgb;
	if (a > 0.5) col = c2.rgb;
	if (b > 0.56) col = c3.rgb;
	if (a < 0.36 && b > 0.44) col = c4.rgb;
	return col;
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	float l = dot(a, vec3(0.299, 0.587, 0.114));
	float shade = clamp(0.5 + l * 1.6, 0.4, 1.4);
	vec3 col = a;
	float r = rough;
	float m = metal;
	float em = 0.0;
	vec2 p = UV * scale;
	bool furn0 = mpos.z > zcut || mpos.y < ycut;
	if (mode == 1) {
		float n = fbm(p * 3.0);
		col = mix(a * vec3(0.8, 0.78, 0.76), vec3(0.42, 0.17, 0.06) * (0.6 + vnoise(p * 30.0) * 0.6), smoothstep(0.45, 0.62, n));
		r = 0.9;
		m = 0.3;
	} else if (mode == 2) {
		col = pal4(fbm(p), fbm(p * 1.3 + 11.0)) * shade;
	} else if (mode == 3) {
		col = c1.rgb * shade;
	} else if (mode == 4) {
		col = pal4(fbm(p * 1.8), fbm(p * 3.2 + 5.0)) * shade;
	} else if (mode == 5) {
		// Two-tone: furniture (stock, grip, magazine) vs receiver.
		col = (furn0 ? c1.rgb : c2.rgb) * shade;
	} else if (mode == 6) {
		vec2 q = floor(p * 6.0) / 6.0;
		col = pal4(fbm(q * 1.6), fbm(q * 2.4 + 9.0)) * shade;
		float seam = step(0.97, fract(UV.y * scale * 2.0)) * step(0.6, hash(floor(p * 2.0)));
		em = seam;
	} else if (mode == 7) {
		vec2 g = abs(fract(p * vec2(3.0, 1.732 * 1.5)) - 0.5);
		float e = smoothstep(0.44, 0.48, max(g.x, g.y));
		col = mix(c1.rgb, c2.rgb, step(0.6, hash(floor(p * 3.0)))) * shade;
		em = e * step(0.55, hash(floor(p * 3.0) + 2.0));
	}
	bool furn = mpos.z > zcut || mpos.y < ycut;
	if (mode == 8) {
		if (furn) {
			col = c1.rgb * shade;
			r = 0.12;
			m = 0.0;
		} else {
			vec2 cb = carbon(p * 14.0);
			col = mix(c2.rgb, c3.rgb, cb.x) * (0.7 + 0.6 * cb.y);
			r = 0.3;
			m = 0.2;
		}
	} else if (mode == 9) {
		if (furn) {
			float grain = sin(mpos.z * 260.0 + fbm(mpos.zy * 30.0) * 9.0) * 0.5 + 0.5;
			col = mix(c3.rgb, c4.rgb, grain) * shade;
			r = 0.35;
			m = 0.0;
		} else {
			vec2 q = mpos.zy * 420.0;
			float w = sin(q.x * 1.5 + fbm(q * 0.12) * 16.0 + q.y * 0.8) * 0.5 + 0.5;
			col = mix(c1.rgb, c2.rgb, smoothstep(0.3, 0.7, w)) * shade;
			r = 0.25;
			m = 0.6;
		}
	} else if (mode == 10) {
		float e = scroll(mpos.zy * 90.0 + mpos.x * 30.0) * 0.9;
		col = mix(c1.rgb * shade, c2.rgb * (0.9 + l * 0.5), e);
		r = mix(0.15, 0.25, e);
		m = mix(0.5, 0.6, e);
		if (l < 0.06) {
			col = c2.rgb;  // gold-plated small parts
			r = 0.25;
			m = 0.6;
		}
	}
	if (mode >= 2 && mode != 10 && l < 0.06) {
		col = vec3(0.03);  // hardware stays dark
		em = 0.0;
	}
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = m;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow_col.rgb * em * glow + rim_col.rgb * fres * rim;
}
