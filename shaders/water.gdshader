shader_type spatial;
// Água: ondas, dois mapas de relevo andando, reflexo pelo ângulo (fresnel)
// e cor mais escura onde é fundo.
render_mode cull_disabled, depth_draw_always;

global uniform float wind_strength;

uniform sampler2D normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.12, 0.42, 0.45);
uniform vec3 deep : source_color = vec3(0.02, 0.09, 0.16);
uniform bool use_depth = true;  // o renderizador Compatibility não tem textura de profundidade

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 0.8;
	VERTEX.y += (sin(wpos.x * 0.35 + t) * 0.06 + sin(wpos.z * 0.27 + t * 1.3) * 0.05) * (0.6 + wind_strength * 0.4);
}

void fragment() {
	float t = TIME;
	vec2 uv1 = wpos.xz * 0.08 + vec2(t * 0.02, t * 0.013);
	vec2 uv2 = wpos.xz * 0.13 - vec2(t * 0.017, -t * 0.021);
	NORMAL_MAP = normalize(texture(normal_a, uv1).rgb + texture(normal_a, uv2).rgb - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;

	float depth_raw = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float water_depth = use_depth ? clamp((VERTEX.z - view.z) / 4.0, 0.0, 1.0) : 0.7;

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(shallow, deep, water_depth);
	ALPHA = clamp(0.55 + water_depth * 0.45 + fres * 0.3, 0.0, 0.96);
	// espuma na beirada
	float foam = use_depth ? 1.0 - smoothstep(0.0, 0.06, water_depth) : 0.0;
	ALBEDO = mix(ALBEDO, vec3(0.9), foam * 0.6);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;
}
