// Baked Galápagos volcanic rock (tools/blender/make_volcanic_rocks.py): every
// rock has its own albedo / normal / ORM maps baked from a sculpted high poly
// (basalt, worn edges, coralline crust, algal turf, cup corals in the shade).
// On top: a triplanar basalt detail layer for close-ups, a carpet of short algal
// turf on the sunlit tops, sand lapping over its foot where it meets the seabed
// and the shared shadow-aware caustics. Per instance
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
uniform float skirt_height = 0.16;     // how far up the rock the sand reaches (m)
uniform float dust = 1.0;              // sand settled in the hollows of the lowest tops
// the algal turf carpet: the seafloor moss maps (tools/blender/make_reef_rocks.py)
// laid in world space, tinted to the olive-brown turf grazed short by urchins
uniform sampler2D turf_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float turf = 1.0;
uniform vec4 turf_olive : source_color = vec4(0.30, 0.33, 0.12, 1.0);
uniform vec4 turf_brown : source_color = vec4(0.33, 0.27, 0.12, 1.0);

// fractured basalt detail maps baked by tools/blender/make_reef_rocks.py (1.4 m tile)
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
// the seafloor's own sand (shaders/seafloor.gdshader)
global uniform sampler2D grit_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D grit_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/cave.gdshaderinc"
const vec3 ROCK_MEAN = vec3(0.365, 0.335, 0.342);
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec3 wp;
varying vec3 wn;
varying float above;    // height above the seabed under the rock (m)
varying vec3 sand;      // seabed colour around the rock
varying float caus;
varying float dark;       // in a cave (cave.gdshaderinc)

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
	above *= length(MODEL_MATRIX[1].xyz);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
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
	dark = cave_dark(wp);
	// the plane of the seabed round it says nothing of the floor inside a cave
	float ground = mix(above, 3.0, smoothstep(0.08, 0.3, dark));
	// algal turf carpets the sunlit tops in patches: thinning out with depth,
	// never deep in a crevice (baked AO), ragged at its edges
	float rough = orm.g;
	float tt = turf * underwater * smoothstep(0.48, 0.8, wn.y) * (1.0 - smoothstep(17.0, 32.0, -wp.y))
			* smoothstep(0.3, 0.72, orm.r) * (1.0 - smoothstep(0.1, 0.4, dark));
	if (tt > 0.01) {
		float pn = vnoise(wp.xz * 0.3) * 0.62 + vnoise(wp.xz * 1.3 + 7.1) * 0.38;
		tt *= smoothstep(0.4, 0.58, pn + (wn.y - 0.85) * 0.6);
		vec3 ta = texture(turf_albedo_tex, wp.xz * 0.45).rgb;
		float tl = dot(ta, LUMA);
		vec3 tc = mix(turf_olive.rgb, turf_brown.rgb, smoothstep(0.35, 0.65, vnoise(wp.xz * 0.6 + 3.3)));
		tc *= mix(0.55, 1.45, clamp(tl * 2.2, 0.0, 1.0));
		alb = mix(alb, tc, tt * 0.92);
		vec3 tn = texture(turf_normal_tex, wp.xz * 0.45).xyz * 2.0 - 1.0;
		vec3 tv = (VIEW_MATRIX * vec4(tn.x, 0.0, -tn.y, 0.0)).xyz;
		nxy = mix(nxy, nxy * 0.35 + vec2(dot(tv, TANGENT), dot(tv, BINORMAL)), tt);
		rough = mix(rough, 0.93, tt);
	}
	// where the rock meets the seabed: shade at the contact, sand lapping over the
	// low edges in ragged tongues and settled in the hollows of the lowest tops;
	// steep faces stay bare rock, sand cannot lie on them
	float ragged = vnoise(wp.xz * 1.9) * 0.6 + vnoise(wp.xz * 6.5 + 3.7) * 0.4;
	float lies = smoothstep(0.35, 0.75, wn.y);
	float skirt = (1.0 - smoothstep(0.0, skirt_height, ground + (ragged - 0.62) * 0.42)) * mix(0.12, 1.0, lies);
	skirt = max(skirt, smoothstep(0.80, 0.95, wn.y) * (1.0 - smoothstep(0.35, 1.1, ground)) * smoothstep(0.55, 0.72, ragged + (0.75 - orm.r) * 0.5) * 0.85 * dust);
	skirt *= underwater;
	alb *= mix(1.0, mix(0.55, 1.0, smoothstep(-0.05, 0.5, ground)), underwater);
	if (skirt > 0.01) {
		vec4 g = texture(grit_albedo_tex, wp.xz / 1.6);
		alb = mix(alb, sand * g.rgb / 0.604, skirt);
		vec2 gn = texture(grit_normal_tex, wp.xz / 1.6).xy * 2.0 - 1.0;
		vec3 gv = (VIEW_MATRIX * vec4(gn.x, 0.0, -gn.y, 0.0)).xyz;
		nxy = mix(nxy, vec2(dot(gv, TANGENT), dot(gv, BINORMAL)), skirt);
	}

	ALBEDO = alb * brightness;
	ROUGHNESS = mix(rough, 0.95, skirt * 0.7);
	SPECULAR = 0.4;
	AO = orm.r * (1.0 - 0.66 * dark);
	AO_LIGHT_AFFECT = 0.55 * (1.0 - dark);   // lamps light the cave in full
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, dark);
	NORMAL_MAP = vec3(nxy * 0.5 + 0.5, 1.0);

	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 28.0) * smoothstep(0.10, 0.70, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * (LIGHT_IS_DIRECTIONAL ? 1.0 - dark * cave_eye.y : 1.0);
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
