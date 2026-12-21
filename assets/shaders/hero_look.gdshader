shader_type spatial;
// Hero body: recolours the Mixamo texture onto a two-colour ramp (keeps
// its folds and straps), adds a rim light that outlines the body from the
// top-down camera, and thin glowing panel lines for the higher tiers.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform vec4 dark_col : source_color = vec4(0.05, 0.05, 0.06, 1.0);
uniform vec4 light_col : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float recolor : hint_range(0.0, 1.0) = 0.0;
uniform float contrast = 1.0;
uniform float rough = 0.75;
uniform float metal = 0.0;
uniform vec4 rim_col : source_color = vec4(1.0);
uniform float rim_amount = 0.0;
uniform float rim_power = 2.5;
uniform vec4 line_col : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float line_amount = 0.0;
uniform float line_scale = 18.0;
uniform float flash = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	float l = dot(a, vec3(0.299, 0.587, 0.114));
	l = clamp((l - 0.35) * contrast + 0.35, 0.0, 1.0);
	ALBEDO = mix(a, mix(dark_col.rgb, light_col.rgb, l), recolor);
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = rough;
	METALLIC = metal;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	vec3 em = rim_col.rgb * fres * rim_amount;
	if (line_amount > 0.0) {
		vec2 uv = UV * line_scale;
		vec2 cell = floor(uv);
		vec2 g = abs(fract(uv) - 0.5);
		float h = hash(cell);
		// A few cells draw one edge each: short lit seams, not a full grid.
		float e = h < 0.5 ? g.x : g.y;
		float line = smoothstep(0.43, 0.49, e) * step(0.62, hash(cell + 7.1));
		// Only on the darker armour parts, not on the skin of the straps.
		line *= 1.0 - smoothstep(0.35, 0.6, l);
		float pulse = 0.65 + 0.35 * sin(TIME * 2.4 + cell.y * 0.9);
		em += line_col.rgb * line * line_amount * pulse;
	}
	EMISSION = em + vec3(flash);
}
