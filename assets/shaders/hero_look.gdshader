shader_type spatial;
// Hero body. Each tier paints the Mixamo texture differently, keeping its
// folds and straps as shading:
//  - cloth surfaces get a procedural camo (blotch / multicam / digital /
//    hex) in four colours,
//  - gear surfaces (vest, pouches, helmet) get their own two-colour ramp
//    and material, optionally with an oil-slick colour shift,
// plus a rim light seen from the top-down camera and glowing panel seams.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform bool is_gear = false;
// 0 = keep texture, 1 blotch (woodland), 2 multicam, 3 digital, 4 hex,
// 5 carbon-fibre twill
uniform int camo = 0;
uniform vec4 c1 : source_color = vec4(0.2);
uniform vec4 c2 : source_color = vec4(0.3);
uniform vec4 c3 : source_color = vec4(0.4);
uniform vec4 c4 : source_color = vec4(0.5);
uniform float camo_scale = 6.0;
uniform vec4 gear_dark : source_color = vec4(0.05);
uniform vec4 gear_light : source_color = vec4(0.4);
uniform float gear_recolor = 0.0;
uniform float irid = 0.0;
// Gear finish: 0 plain ramp, 1 engraved scrollwork inlaid in inlay_col.
uniform int gear_mode = 0;
uniform vec4 inlay_col : source_color = vec4(0.83, 0.62, 0.25, 1.0);
uniform float inlay_scale = 12.0;
uniform float rough_cloth = 0.9;
uniform float rough_gear = 0.6;
uniform float metal_gear = 0.0;
uniform vec4 rim_col : source_color = vec4(1.0);
uniform float rim_amount = 0.0;
uniform float rim_power = 2.5;
uniform vec4 line_col : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float line_amount = 0.0;
uniform float line_scale = 18.0;
uniform float flash = 0.0;
// How much a vertex rides the thighs and shins (vertex colour red, set by
// HeroLook._tag_legs). Gear there (the exo leg struts) takes the trouser
// camo: in the gear colour the strut by the leg read as a second gun.
varying float leg_w;
// Body regions under a worn armour piece (bit n = region n, vertex colour
// green * 10, set by HeroLook._tag_legs): not drawn, so the
// model's own helmet, vest, gloves, pads and boots stay under the piece.
uniform int hide_bits = 0;
// Regions under a piece with holes (vests, trousers): kept, pulled in a
// little so they show only through the gaps.
uniform int shrink_bits = 0;
// Regions under a chest piece: drawn as a dark under-suit, pulled in
// further so the model's own vest and pouches stay under the plates.
uniform int core_bits = 0;
uniform vec4 core_col : source_color = vec4(0.3, 0.3, 0.3, 1.0);
varying float hidden;
varying float core;

void vertex() {
	leg_w = COLOR.r;
	int reg = int(COLOR.g * 10.0 + 0.5);
	hidden = (reg > 0 && ((hide_bits >> reg) & 1) == 1) ? 1.0 : 0.0;
	if (reg > 0 && ((shrink_bits >> reg) & 1) == 1) {
		VERTEX -= NORMAL * 0.02;
	}
	core = (reg > 0 && ((core_bits >> reg) & 1) == 1) ? 1.0 : 0.0;
	if (core > 0.5 && is_gear) {
		// The model's own vest, collar and pouches stuck out above and
		// behind the plates: only the shirt under them stays.
		hidden = 1.0;
	}
	if (core > 0.5) {
		// Pulled in a little, then pushed back along the view ray: it keeps
		// its outline on screen but loses the depth test to any plate up to
		// ~9 cm in front of it (a deeper normal pull folded it inside out).
		VERTEX -= NORMAL * 0.02;
		vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		VERTEX -= normalize(eye - VERTEX) * 0.09;
	}
}

// Twill weave: 2x2 cells of fibres turning 90 degrees, with a sheen
// that follows the fibre direction.
vec2 carbon(vec2 p) {
	vec2 c = floor(p);
	float dir = mod(c.x + c.y, 2.0);
	vec2 f = fract(p);
	float fib = dir < 0.5 ? f.x : f.y;
	float sheen = 0.5 + 0.5 * sin(fib * 3.1416);
	return vec2(dir, sheen);
}
// Engraved scrollwork: thin curling lines.
float scroll(vec2 p) {
	float a = abs(sin(p.x + 1.6 * sin(p.y * 0.9 + 0.7 * sin(p.x * 0.5))));
	float b = abs(sin(p.y * 1.1 + 1.4 * sin(p.x * 0.8 + 2.0)));
	return max(1.0 - smoothstep(0.0, 0.12, a), 1.0 - smoothstep(0.0, 0.1, b) * 1.0) * step(0.15, fract(sin(dot(floor(p * 0.25), vec2(7.1, 3.3))) * 91.7));
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 3.1) * 0.3 + vnoise(p * 4.1 + 7.7) * 0.15;
}
vec3 pal4(float a, float b) {
	// Two noise fields pick one of four colours (camo patches).
	vec3 col = c1.rgb;
	if (a > 0.5) col = c2.rgb;
	if (b > 0.56) col = c3.rgb;
	if (a < 0.36 && b > 0.44) col = c4.rgb;
	return col;
}
vec3 hexcell(vec2 p) {
	vec2 r = vec2(1.0, 1.732);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - g;
	float edge = max(abs(g.x) * 0.866 + abs(g.y) * 0.5, abs(g.y));
	return vec3(id, edge);
}

void fragment() {
	if (hidden > 0.5) {
		discard;
	}
	vec3 a = texture(albedo_tex, UV).rgb;
	float l = dot(a, vec3(0.299, 0.587, 0.114));
	vec3 col = a;
	float shade = clamp(0.45 + l * 1.4, 0.35, 1.35);
	float edge_glow = 0.0;
	bool leg_gear = is_gear && leg_w > 0.5;
	if ((!is_gear || leg_gear) && camo > 0) {
		vec2 p = UV * camo_scale;
		vec3 cc;
		if (camo == 1) {
			cc = pal4(fbm(p), fbm(p * 1.3 + 11.0));
		} else if (camo == 2) {
			cc = pal4(fbm(p * 1.8), fbm(p * 3.2 + 5.0));
		} else if (camo == 3) {
			vec2 q = floor(p * 6.0) / 6.0;
			cc = pal4(fbm(q * 1.6), fbm(q * 2.4 + 9.0));
		} else if (camo == 5) {
			vec2 cb = carbon(p * 10.0);
			cc = mix(c1.rgb, c2.rgb, cb.x) * (0.75 + 0.5 * cb.y);
		} else {
			vec3 hx = hexcell(p * 3.0);
			cc = mix(c1.rgb, c2.rgb, step(0.6, hash(hx.xy)));
			float e = smoothstep(0.4, 0.47, hx.z);
			cc = mix(cc, c3.rgb, e);
			edge_glow = e * step(0.88, hash(floor(hx.xy * 10.0) + 3.0));
		}
		col = cc * shade;
		if (leg_gear) {
			// The struts are near black in the texture: lift them to the
			// trouser tone so they read as part of the leg.
			col = cc * max(shade, 0.75) * 0.85;
		}
	} else if (is_gear) {
		vec3 g = mix(gear_dark.rgb, gear_light.rgb, clamp((l - 0.05) * 2.2, 0.0, 1.0));
		col = mix(a, g, gear_recolor);
	}
	float inlay = 0.0;
	if (is_gear && !leg_gear && gear_mode == 1) {
		inlay = scroll(UV * inlay_scale) * smoothstep(0.08, 0.2, l);
		col = mix(col, inlay_col.rgb * (0.85 + l * 0.6), inlay);
	}
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	if (is_gear && !leg_gear && irid > 0.0) {
		// Oil-slick colour shift with the viewing angle.
		float t = fres * 2.2 + UV.x * 1.5 + UV.y;
		vec3 rb = 0.5 + 0.5 * cos(6.2832 * (t + vec3(0.0, 0.33, 0.67)));
		col = mix(col, col * 0.4 + rb * 0.6 * (0.4 + l), irid);
	}
	ALBEDO = col;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = is_gear ? mix(rough_gear, 0.25, inlay) : rough_cloth;
	METALLIC = is_gear ? mix(metal_gear, 0.5, inlay) : 0.0;
	vec3 em = rim_col.rgb * fres * rim_amount;
	em += line_col.rgb * edge_glow * line_amount * 0.5;
	if (line_amount > 0.0 && is_gear) {
		vec2 uv = UV * line_scale;
		vec2 cell = floor(uv);
		vec2 gg = abs(fract(uv) - 0.5);
		float h = hash(cell);
		float e = h < 0.5 ? gg.x : gg.y;
		float line = smoothstep(0.43, 0.49, e) * step(0.62, hash(cell + 7.1));
		float pulse = 0.65 + 0.35 * sin(TIME * 2.4 + cell.y * 0.9);
		em += line_col.rgb * line * line_amount * pulse;
	}
	EMISSION = em + vec3(flash);
	if (core > 0.5) {
		ALBEDO = core_col.rgb * (0.55 + 0.35 * l);
		ROUGHNESS = 0.85;
		METALLIC = 0.0;
		EMISSION = vec3(flash);
	}
}
