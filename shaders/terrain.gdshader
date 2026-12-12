shader_type spatial;
// Terreno: mistura grama, terra, areia, rocha e neve pela altura e inclinação.
// Rocha usa projeção triplanar (sem esticar nos barrancos) e há variação em
// várias escalas para a textura não ficar repetitiva.

uniform sampler2D grass_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float water_level = -3.0;
uniform float tile = 0.18;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_alb(vec3 p, vec3 w) {
	return texture(rock_alb, p.zy).rgb * w.x + texture(rock_alb, p.xz).rgb * w.y + texture(rock_alb, p.xy).rgb * w.z;
}

vec3 tri_nrm(vec3 p, vec3 w) {
	return texture(rock_nrm, p.zy).rgb * w.x + texture(rock_nrm, p.xz).rgb * w.y + texture(rock_nrm, p.xy).rgb * w.z;
}

// amostra em duas escalas e rotações diferentes para esconder a repetição
vec3 top2(sampler2D s, vec2 p, float m) {
	vec3 a = texture(s, p).rgb;
	vec3 b = texture(s, p * 0.27 + vec2(0.31, 0.77)).rgb;
	return mix(a, b, m);
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 p = wpos.xz * tile;
	float macro = texture(macro_noise, wpos.xz * 0.004).r;
	float macro2 = texture(macro_noise, wpos.xz * 0.02 + 0.5).r;
	float m = smoothstep(0.3, 0.7, macro2);

	float slope = 1.0 - wnrm.y;
	float h = wpos.y + (macro - 0.5) * 6.0;

	vec3 c_grass = top2(grass_alb, p, m) * mix(0.85, 1.15, macro);
	vec3 c_dirt = top2(dirt_alb, p, m);
	vec3 c_sand = top2(sand_alb, p, m);
	vec3 c_snow = top2(snow_alb, p * 0.5, m);
	vec3 c_rock = tri_alb(wpos * tile * 0.5, w);
	vec3 n_grass = texture(grass_nrm, p).rgb;
	vec3 n_dirt = texture(dirt_nrm, p).rgb;
	vec3 n_sand = texture(sand_nrm, p).rgb;
	vec3 n_snow = texture(snow_nrm, p * 0.5).rgb;
	vec3 n_rock = tri_nrm(wpos * tile * 0.5, w);

	// manchas de terra na grama
	float dirt_amt = smoothstep(0.55, 0.75, macro2 * 0.6 + macro * 0.5) * 0.8;
	vec3 col = mix(c_grass, c_dirt, dirt_amt);
	vec3 nrm = mix(n_grass, n_dirt, dirt_amt);
	// praia perto da água
	float beach = 1.0 - smoothstep(water_level + 0.3, water_level + 1.6, h);
	col = mix(col, c_sand, beach);
	nrm = mix(nrm, n_sand, beach);
	// rocha nas encostas e no alto
	float rock_amt = smoothstep(0.28, 0.45, slope + max(h - 16.0, 0.0) * 0.03);
	col = mix(col, c_rock, rock_amt);
	nrm = mix(nrm, n_rock, rock_amt);
	// neve no topo das montanhas, menos nas encostas íngremes
	float snow_amt = smoothstep(23.0, 27.0, h) * (1.0 - smoothstep(0.45, 0.7, slope));
	col = mix(col, c_snow, snow_amt);
	nrm = mix(nrm, n_snow, snow_amt);
	// areia molhada embaixo d'água
	float wet = 1.0 - smoothstep(water_level - 0.2, water_level + 0.4, wpos.y);
	col *= mix(1.0, 0.55, wet);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	ROUGHNESS = mix(0.92, 0.35, max(wet, snow_amt * 0.4));
	SPECULAR = 0.3;
}
