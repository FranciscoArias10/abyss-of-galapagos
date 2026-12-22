// Ultra-fast UV-mapped stylized PBR shader for Blender 5.3 Cycles-baked volcanic rocks.
// Uses the embedded 1024x1024 Albedo, Tangent Normal, Roughness, and Ambient Occlusion
// maps packed inside each .glb (only 4 UV reads/pixel instead of 24 triplanar reads!)
// and layers crisp animated underwater caustics + subtle wet volcanic sheen on top.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec4 rough_mask = vec4(0.0, 1.0, 0.0, 0.0);   // glTF ORM green channel by default
uniform vec4 ao_mask = vec4(1.0, 0.0, 0.0, 0.0);      // glTF ORM red channel by default
uniform float has_normal = 1.0;
uniform float has_rough = 1.0;
uniform float has_ao = 1.0;
uniform float normal_scale = 1.45;
uniform float brightness = 0.96;
uniform float caustic_strength = 2.05;

global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;
varying float caus;

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.35 + a * b * 1.85;
	return pow(clamp(web, 0.0, 2.4), 1.50);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb * brightness;
	float rgh = has_rough > 0.5 ? clamp(dot(texture(roughness_tex, UV), rough_mask), 0.25, 0.96) : 0.62;
	float ao_val = has_ao > 0.5 ? clamp(dot(texture(ao_tex, UV), ao_mask), 0.18, 1.0) : 1.0;

	// Ground dark crevices with baked Cycles AO while keeping rugged volcanic faces matte-damp
	ALBEDO = alb * mix(0.62, 1.05, ao_val);
	ROUGHNESS = clamp(rgh, 0.62, 0.96);
	SPECULAR = 0.28;
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.58;

	if (has_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	float dist = length(wp - CAMERA_POSITION_WORLD);
	float underwater = 1.0 - smoothstep(-1.0, -0.1, wp.y);
	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 28.0) * smoothstep(0.05, 0.72, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	vec3 caus_tint = LIGHT_IS_DIRECTIONAL ? vec3(0.36, 0.88, 0.98) * caus * 0.14 * ndl * ATTENUATION * LIGHT_COLOR / (PI * 1.2) : vec3(0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caus_tint;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 18.0) * ndl * ATTENUATION * LIGHT_COLOR * (0.032 * (1.0 - ROUGHNESS * 0.65));
}
