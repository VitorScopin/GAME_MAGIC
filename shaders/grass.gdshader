shader_type spatial;
// Lâminas de grama: cor da base até a ponta, balanço com o vento
// e afinam com a distância para sumir suavemente.
render_mode cull_disabled;

global uniform float wind_strength;
global uniform vec2 wind_dir;

uniform vec3 base_color : source_color = vec3(0.1, 0.18, 0.05);
uniform vec3 tip_color : source_color = vec3(0.45, 0.55, 0.2);
uniform float fade_start = 40.0;
uniform float fade_end = 60.0;

varying float v_tip;
varying vec3 v_color;

void vertex() {
	v_tip = clamp(VERTEX.y / 0.6, 0.0, 1.0);
	v_color = COLOR.rgb;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * (1.0 + wind_strength * 0.8);
	float gust = sin(t * 0.6 + dot(wp.xz, vec2(0.05, 0.04))) * 0.5 + 0.5;
	float flutter = sin(t * 3.0 + wp.x * 0.9 + wp.z * 1.1);
	float bend = v_tip * v_tip * (0.15 + gust * 0.35 + flutter * 0.06) * wind_strength;
	vec3 local_wind = (inverse(MODEL_MATRIX) * vec4(wind_dir.x, 0.0, wind_dir.y, 0.0)).xyz;
	VERTEX.xz += local_wind.xz * bend;
	VERTEX.y -= bend * 0.3;
	// some com a distância
	float d = length(wp - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float shrink = 1.0 - smoothstep(fade_start, fade_end, d);
	VERTEX.y *= shrink;
}

void fragment() {
	vec3 col = mix(base_color, tip_color, v_tip) * v_color;
	ALBEDO = col;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = col * 0.5;
	AO = mix(0.4, 1.0, v_tip);
	AO_LIGHT_AFFECT = 0.6;
}
