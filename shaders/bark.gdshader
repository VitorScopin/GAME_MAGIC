shader_type spatial;
// Casca de árvore com relevo, balanço leve dos galhos e efeitos de magia.

global uniform float wind_strength;
global uniform vec2 wind_dir;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec2 uv_scale = vec2(2.0, 1.0);
uniform float sway = 1.0;
uniform float burn = 0.0;
uniform float frost = 0.0;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y - 1.5, 0.0);
	float t = TIME * (0.8 + wind_strength * 0.6);
	float phase = dot(wp.xz, vec2(0.13, 0.17));
	float big = sin(t + phase) * 0.5 + sin(t * 0.37 + phase * 0.5) * 0.5;
	VERTEX.xz += wind_dir * h * h * 0.0015 * big * wind_strength * sway * (1.0 - frost);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 col = texture(albedo_tex, uv).rgb;
	float ember = burn * (0.5 + 0.5 * sin(TIME * 6.0 + UV.y * 20.0));
	col = mix(col, vec3(0.05, 0.04, 0.035), burn);
	col = mix(col, vec3(0.8, 0.9, 1.0), frost * 0.6);
	ALBEDO = col;
	EMISSION = vec3(1.0, 0.3, 0.05) * ember * step(0.5, burn) * 1.5;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 1.5;
	ROUGHNESS = mix(0.9, 0.3, frost);
}
