shader_type spatial;
// Folhas: cartões com transparência recortada, luz atravessando (backlight),
// balanço com o vento e efeitos de magia (queimado / congelado).
render_mode cull_disabled, depth_draw_opaque;

global uniform float wind_strength;
global uniform vec2 wind_dir;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cut = 0.45;
uniform float sway = 1.0;
uniform float burn = 0.0;
uniform float frost = 0.0;

varying float v_height;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	v_height = h;
	float t = TIME * (0.8 + wind_strength * 0.6);
	float phase = dot(wp.xz, vec2(0.13, 0.17));
	float big = sin(t + phase) * 0.5 + sin(t * 0.37 + phase * 0.5) * 0.5;
	float small = sin(t * 4.0 + wp.x * 1.7 + wp.z * 1.3 + VERTEX.y);
	float amp = (h * 0.012 * big + 0.04 * small) * wind_strength * sway;
	VERTEX.xz += wind_dir * amp * (1.0 - frost);
	VERTEX.y += small * 0.02 * wind_strength * sway * (1.0 - frost);
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	if (c.a < alpha_cut) {
		discard;
	}
	vec3 col = c.rgb * tint.rgb;
	col = mix(col, vec3(0.06, 0.05, 0.04), burn);
	col = mix(col, vec3(0.85, 0.93, 1.0), frost * 0.75);
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = mix(0.75, 0.3, frost);
	SPECULAR = 0.3;
	BACKLIGHT = col * 0.6 * (1.0 - burn);
	AO = 0.6 + 0.4 * clamp(v_height / 6.0, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.5;
}
