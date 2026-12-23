// Baked Galápagos volcanic rock (tools/blender/make_volcanic_rocks.py): every
// rock has its own albedo / normal / ORM maps baked from a sculpted high poly
// (basalt, worn edges, coralline crust, algal turf, cup corals in the shade).
// On top: close up, the same old lava as the seabed's flows (relief, cracks, crusts of
// pink coralline) laid on the three axes, a carpet of short algal turf on the sunlit tops, sand lapping over its foot where it meets the seabed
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

// the lava of the seabed (tools/blender/make_seabed_maps.py) and the grain of its skin
uniform sampler2D lava_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
// the seafloor's own sand (shaders/seafloor.gdshader)
global uniform sampler2D grit_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D grit_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/cave.gdshaderinc"
const float LAVA_TILE = 2.9;       // metres
const float LAVA_MEAN = 0.0684;    // mean luminance of lava_albedo.png
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec3 wp;
varying vec3 wn;
varying float above;    // height above the seabed under the rock (m)
varying vec3 sand;      // seabed colour around the rock
varying float caus;
varying float dark;       // in a cave (cave.gdshaderinc)
varying float wet;        // how much of its shine the water leaves it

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
	float web = min(a, b) * 2.35 + a * b * 1.85;
	return pow(clamp(web, 0.0, 2.4), 1.9);
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec2 nxy = (texture(normal_tex, UV).xy * 2.0 - 1.0) * normal_strength;
	// how much the stone itself looks up here, by its baked relief: what lies on it (turf, sand)
	// follows that, and not the triangles of the model
	vec3 relief_n = TANGENT * nxy.x + BINORMAL * nxy.y + NORMAL * sqrt(max(1.0 - dot(nxy, nxy), 0.05));
	float top = (INV_VIEW_MATRIX * vec4(normalize(relief_n), 0.0)).y;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float underwater = 1.0 - smoothstep(-1.2, -0.15, wp.y);
	// the palest tops would burn under the sun: living rock is dark
	alb /= 1.0 + 4.5 * underwater * max(dot(alb, LUMA) - 0.05, 0.0);

	// the true face of the stone: the smoothed normal of a steep side still looks up,
	// and what is laid from above would run down it in streaks
	vec3 fv = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 face = (INV_VIEW_MATRIX * vec4(dot(fv, VERTEX) > 0.0 ? -fv : fv, 0.0)).xyz;

	// close up the baked maps run out of texels: the lava of the seabed on top
	float relief = 0.5;     // of the lava here: turf gathers in its hollows
	float near_d = 1.0 - smoothstep(9.0, 26.0, dist);
	if (near_d > 0.01) {
		vec3 w = tri_w(normalize(wn + face));
		vec4 la = vec4(0.0);
		vec3 dn = vec3(0.0);
		float all = 0.0;
		if (w.x > 0.03) {
			vec2 t = texture(lava_normal_tex, wp.zy / LAVA_TILE).xy * 2.0 - 1.0;
			la += texture(lava_albedo_tex, wp.zy / LAVA_TILE) * w.x;
			dn += vec3(0.0, -t.y, t.x) * w.x;
			all += w.x;
		}
		if (w.y > 0.03) {
			vec2 t = texture(lava_normal_tex, wp.xz / LAVA_TILE).xy * 2.0 - 1.0;
			la += texture(lava_albedo_tex, wp.xz / LAVA_TILE) * w.y;
			dn += vec3(t.x, 0.0, -t.y) * w.y;
			all += w.y;
		}
		if (w.z > 0.03) {
			vec2 t = texture(lava_normal_tex, wp.xy / LAVA_TILE).xy * 2.0 - 1.0;
			la += texture(lava_albedo_tex, wp.xy / LAVA_TILE) * w.z;
			dn += vec3(t.x, -t.y, 0.0) * w.z;
			all += w.z;
		}
		la /= all;
		relief = mix(0.5, la.a, near_d);
		float ll = dot(la.rgb, LUMA);
		alb *= mix(1.0, clamp(ll / LAVA_MEAN, 0.35, 1.9), 0.7 * near_d);
		alb = mix(alb, la.rgb / max(ll, 0.004) * dot(alb, LUMA), 0.6 * near_d);
		// and its rough skin at arm's length
		float skin_k = 1.0 - smoothstep(2.5, 9.0, dist);
		if (skin_k > 0.01) {
			vec2 suv = abs(face.y) > 0.6 ? wp.xz : (abs(face.x) > abs(face.z) ? wp.zy : wp.xy);
			vec3 skin = texture(grain_tex, suv / 0.62).rgb;
			vec2 st = (skin.rg * 2.0 - 1.0) * 1.6 * skin_k;
			dn -= abs(face.y) > 0.6 ? vec3(st.x, 0.0, st.y) : (abs(face.x) > abs(face.z) ? vec3(0.0, st.y, st.x) : vec3(st.x, st.y, 0.0));
			alb *= mix(1.0, 0.55 + 0.9 * skin.b, skin_k);
		}
		vec3 dv = (VIEW_MATRIX * vec4(dn, 0.0)).xyz;
		nxy += vec2(dot(dv, TANGENT), dot(dv, BINORMAL)) * detail_strength * 1.5 * near_d;
	}

	dark = cave_dark(wp);
	wet = mix(1.0, 0.12, underwater);
	// the plane of the seabed round it says nothing of the floor inside a cave
	float ground = mix(above, 3.0, smoothstep(0.08, 0.3, dark));
	// algal turf carpets the sunlit tops in patches: thinning out with depth,
	// never deep in a crevice (baked AO), ragged at its edges
	float rough = orm.g;
	float tt = turf * underwater * smoothstep(0.48, 0.8, wn.y) * smoothstep(0.42, 0.72, top) * (1.0 - smoothstep(17.0, 32.0, -wp.y))
			* smoothstep(0.3, 0.72, orm.r) * (1.0 - smoothstep(0.1, 0.4, dark));
	if (tt > 0.01) {
		float pn = vnoise(wp.xz * 0.3) * 0.62 + vnoise(wp.xz * 1.3 + 7.1) * 0.38;
		tt *= smoothstep(0.42, 0.60, pn + (wn.y - 0.85) * 0.6 + (0.5 - relief) * 0.55);
		float tl = dot(texture(turf_albedo_tex, wp.xz * 0.9).rgb, LUMA);
		vec3 tc = mix(turf_olive.rgb, turf_brown.rgb, smoothstep(0.35, 0.65, vnoise(wp.xz * 0.6 + 3.3)));
		tc *= mix(0.45, 1.35, clamp(tl * 2.2, 0.0, 1.0)) * mix(1.0, clamp(dot(alb, LUMA) / 0.07, 0.55, 1.35), 0.6);
		alb = mix(alb, tc, tt * 0.9);
		vec3 tn = texture(turf_normal_tex, wp.xz * 0.9).xyz * 2.0 - 1.0;
		vec3 tv = (VIEW_MATRIX * vec4(tn.x, 0.0, -tn.y, 0.0)).xyz;
		nxy = mix(nxy, nxy * 0.5 + vec2(dot(tv, TANGENT), dot(tv, BINORMAL)), tt);
		rough = mix(rough, 0.93, tt);
	}
	// out of the water neither coralline nor turf covers it: bare basalt
	float dry = smoothstep(-0.3, 0.6, wp.y + (vnoise(wp.xz * 1.3) - 0.5) * 0.7);
	if (dry > 0.0) {
		vec3 bare = vec3(0.044, 0.041, 0.039) * clamp(dot(alb, LUMA) / 0.085, 0.45, 1.5);
		// a film of green where the waves wet it, and white under the birds that perch there
		bare *= mix(vec3(0.62, 0.66, 0.42), vec3(1.0), smoothstep(0.05, 0.55, wp.y + (vnoise(wp.xz * 2.3) - 0.5) * 0.35));
		float white = smoothstep(0.45, 0.75, wp.y) * (1.0 - smoothstep(3.0, 5.0, wp.y)) * smoothstep(0.55, 0.85, top)
				* smoothstep(0.62, 0.78, vnoise(wp.xz * 5.5 + 2.1) * 0.7 + vnoise(wp.xz * 17.0) * 0.3)
				* smoothstep(0.46, 0.66, vnoise(wp.xz * 0.8 + 11.0));
		bare = mix(bare, vec3(0.38, 0.37, 0.34), white * 0.75);
		alb = mix(alb, bare, dry);
		rough = mix(rough, 0.95, dry);
		wet = mix(wet, 0.10, dry);
	}
	// where the rock meets the seabed: shade at the contact, sand lapping over the
	// low edges in ragged tongues and settled in the hollows of the lowest tops;
	// steep faces stay bare rock, sand cannot lie on them
	float ragged = vnoise(wp.xz * 1.9) * 0.6 + vnoise(wp.xz * 6.5 + 3.7) * 0.4;
	float lies = smoothstep(0.52, 0.86, mix(wn.y, top, 0.65));     // no steeper than sand can lie
	float skirt = (1.0 - smoothstep(0.0, skirt_height, ground + (ragged - 0.62) * 0.42)) * mix(0.12, 1.0, lies);
	skirt = max(skirt, smoothstep(0.76, 0.94, mix(wn.y, top, 0.5)) * (1.0 - smoothstep(0.35, 1.1, ground)) * smoothstep(0.55, 0.72, ragged + (0.75 - orm.r) * 0.5) * 0.85 * dust);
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
	AO = orm.r * mix(0.6, 1.0, smoothstep(0.1, 0.5, relief)) * (1.0 - 0.66 * dark);
	AO_LIGHT_AFFECT = 0.55 * (1.0 - dark);   // lamps light the cave in full
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);
	nxy *= min(1.0, 0.94 / max(length(nxy), 0.001));
	NORMAL_MAP = vec3(nxy * 0.5 + 0.5, 1.0);

	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 28.0) * smoothstep(0.10, 0.70, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * (LIGHT_IS_DIRECTIONAL ? 1.0 - dark * cave_eye.y : 1.0);
	// the web of light widens the nearer one looks: held back, or it burns the stone white
	float web = LIGHT_IS_DIRECTIONAL ? caus / (1.0 + 0.4 * caus) : 0.0;
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * (1.0 + web * vec3(1.50, 1.66, 1.68));
	// stone hardly shines under water, which bends the light nearly as much as it does:
	// only the smoother cup corals and worn edges glint
	vec3 hv = normalize(LIGHT + VIEW);
	float shine = mix(56.0, 10.0, ROUGHNESS);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), shine) * ndl * ATTENUATION * LIGHT_COLOR
			* (0.008 + (1.0 - ROUGHNESS) * 0.22) * wet;
}
