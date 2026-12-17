// Baked Galápagos volcanic rock (tools/blender/make_volcanic_rocks.py): every
// rock has its own albedo / normal / ORM maps baked from a sculpted high poly
// (basalt, worn edges, coralline crust, algal turf, cup corals in the shade).
// On top: a triplanar basalt detail layer for close-ups, a sand skirt where the
// rock meets the seabed and the shared shadow-aware caustics. Per instance
// (MultiMesh custom data, Seabed.skirt_data): xyz = the seabed under the rock as
// a plane in model space (y = x + y * VERTEX.x + z * VERTEX.z), w = 1 + the
// terrain colour packed as 8-bit RGB; w = 0 falls back to y = 0 and skirt_color.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float normal_strength = 1.0;
uniform float detail_strength = 0.5;
uniform float brightness = 1.0;
uniform vec4 skirt_color : source_color = vec4(0.40, 0.38, 0.31, 1.0);
uniform float skirt_height = 0.35;

// fractured basalt detail maps baked by tools/blender/make_reef_rocks.py (1.4 m tile)
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
const vec3 ROCK_MEAN = vec3(0.365, 0.335, 0.342);
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec3 wp;
varying vec3 wn;
varying float above;    // model-space height above the seabed under the rock
varying vec3 sand;      // seabed colour around the rock
varying float caus;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 ic = INSTANCE_CUSTOM;
	if (ic.w > 0.5) {
		above = VERTEX.y - (ic.x + ic.y * VERTEX.x + ic.z * VERTEX.z);
		float n = ic.w - 1.0;
		sand = vec3(floor(n / 65536.0), mod(floor(n / 256.0), 256.0), mod(n, 256.0)) / 255.0;
	} else {
		above = VERTEX.y;
		sand = skirt_color.rgb;
	}
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.4 + a * b * 1.9;
	return pow(clamp(web, 0.0, 2.5), 1.42);
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec2 nxy = (texture(normal_tex, UV).xy * 2.0 - 1.0) * normal_strength;
	float dist = length(wp - CAMERA_POSITION_WORLD);

	// close up the baked maps run out of texels: triplanar basalt grain on top
	float near_d = 1.0 - smoothstep(9.0, 26.0, dist);
	if (near_d > 0.01) {
		vec3 w = tri_w(wn);
		float bs = 0.72;
		vec3 bx = texture(rock_normal_tex, wp.zy * bs).xyz * 2.0 - 1.0;
		vec3 by = texture(rock_normal_tex, wp.xz * bs).xyz * 2.0 - 1.0;
		vec3 bz = texture(rock_normal_tex, wp.xy * bs).xyz * 2.0 - 1.0;
		vec3 dn = vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z;
		vec3 dv = (VIEW_MATRIX * vec4(dn, 0.0)).xyz;
		nxy += vec2(dot(dv, TANGENT), dot(dv, BINORMAL)) * detail_strength * near_d;
		vec3 ba = texture(rock_albedo_tex, wp.zy * bs).rgb * w.x + texture(rock_albedo_tex, wp.xz * bs).rgb * w.y
				+ texture(rock_albedo_tex, wp.xy * bs).rgb * w.z;
		float bl = clamp(dot(ba, LUMA) / dot(ROCK_MEAN, LUMA), 0.55, 1.5);
		alb *= mix(1.0, bl, 0.28 * near_d);
	}

	float underwater = 1.0 - smoothstep(-1.2, -0.15, wp.y);
	// sand banked against the foot of the rock, in the colour of the seabed around it
	float blot = texture(caustics_tex, wp.xz * 0.11).r;
	float skirt = (1.0 - smoothstep(-0.05, skirt_height, above + (blot - 0.5) * 0.25))
			* mix(0.55, 1.0, smoothstep(-0.3, 0.7, wn.y)) * underwater;
	alb = mix(alb, sand * mix(0.86, 1.08, blot), skirt * 0.85);

	ALBEDO = alb * brightness;
	ROUGHNESS = mix(orm.g, 0.95, skirt * 0.7);
	SPECULAR = 0.4;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.55;
	NORMAL_MAP = vec3(nxy * (1.0 - skirt * 0.5) * 0.5 + 0.5, 1.0);

	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 28.0) * smoothstep(0.10, 0.70, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 2.65 : 1.0;
	vec3 caustic_tint = LIGHT_IS_DIRECTIONAL ? vec3(0.40, 0.92, 1.0) * caus * 0.24 * ndl * ATTENUATION : vec3(0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caustic_tint;
	// rough basalt keeps a faint sheen (the caustics barely lift it): only the
	// smoother cup corals and worn edges glint, never a wet-stone gloss
	vec3 hv = normalize(LIGHT + VIEW);
	float shine = mix(56.0, 10.0, ROUGHNESS);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), shine) * ndl * ATTENUATION * LIGHT_COLOR
			* (0.008 + (1.0 - ROUGHNESS) * 0.22) * (LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 0.9 : 1.0);
}
