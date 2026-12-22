// Wood that has lain for years in the sea (the mangroves of the garden of Camaño): nearly
// black, grooved along the grain, with specks of silt that settle thicker the more a face
// looks up and a film of green algae here and there. The alpha of the bark ranks the specks,
// COLOR.r is the shade its other limbs and the ground leave on it, COLOR.g how silted it is.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brightness = 0.42;
uniform float silt = 0.46;
uniform float caustic_strength = 0.6;

global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;
varying float caus;

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.4 + a * b * 1.9;
	return pow(clamp(web, 0.0, 2.5), 1.42);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float dist = length(wp - CAMERA_POSITION_WORLD);
	vec4 b = texture(albedo_tex, UV);
	float patches = texture(silt_tex, wp.xz * 0.31 + wp.y * 0.27).a;
	float lies = clamp(silt * mix(0.05, 1.15, smoothstep(-0.65, 0.90, wn.y)) + (COLOR.g - 0.5) * 0.22 + (patches - 0.5) * 0.35, 0.0, 1.0);
	// from afar the specks run together
	float soft = mix(0.10, 0.80, smoothstep(1.5, 9.0, dist));
	float s = smoothstep(1.0 - lies, 1.0 - lies + soft, b.a) * smoothstep(0.02, 0.10, lies);
	vec3 dust = texture(silt_tex, UV * vec2(0.6, 1.24)).rgb * vec3(0.62, 0.66, 0.46);
	dust = mix(dust, dust * vec3(0.55, 0.85, 0.42), smoothstep(0.45, 0.75, patches));      // green with algae
	vec3 c = mix(b.rgb * brightness, dust, s * 0.88);
	ALBEDO = c;
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, vec3(0.5, 0.5, 1.0), s * 0.45);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.72, 0.95, s);
	SPECULAR = 0.25;
	AO = clamp(COLOR.r, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.45;
	caus = caustic_at(wp.xz, TIME) * exp(-max(-wp.y, 0.0) / 24.0) * (1.0 - smoothstep(18.0, 36.0, dist)) * smoothstep(-0.2, 0.7, wn.y);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 18.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.02 * (1.0 - ROUGHNESS);
}
