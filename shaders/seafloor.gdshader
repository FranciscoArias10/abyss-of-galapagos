// Realistic seafloor: sand with wave ripples, mixed coral + volcanic grains,
// large-scale tonal variation; basalt / ash on slopes with triplanar relief.
// Vertex COLOR.rgb = biome tint (linear), COLOR.a = sand mask (1 = loose sand).
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brightness = 0.6;
uniform float ripple_len = 0.42;
uniform float ripple_slope = 0.26;

varying vec3 wp;
varying vec3 wn;
varying float caus;
uniform float caustic_strength = 1.7;
uniform float caustic_fade_depth = 22.0;
uniform float hole_radius = 0.0;    // far mesh: cut out where detailed chunks are
global uniform vec3 player_pos;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// world-space normal perturbation from a triplanar-projected normal map
vec3 tri_perturb(vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 tx = texture(detail_nrm, p.zy * s).xy * 2.0 - 1.0;
	vec2 ty = texture(detail_nrm, p.xz * s).xy * 2.0 - 1.0;
	vec2 tz = texture(detail_nrm, p.xy * s).xy * 2.0 - 1.0;
	return vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
}

// detail baked in Blender (tools/blender/make_seafloor.py): a photographed
// patch of modelled sand grains (0.3 m tile) and a basalt material (1 m tile)
global uniform sampler2D sand_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D sand_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D sand_height_tex : filter_linear_mipmap, repeat_enable;
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_height_tex : filter_linear_mipmap, repeat_enable;
const vec3 SAND_MEAN = vec3(0.754, 0.728, 0.693);
const vec3 ROCK_MEAN = vec3(0.341, 0.302, 0.312);

vec3 tn(sampler2D t, vec2 uv) {
	return texture(t, uv).xyz * 2.0 - 1.0;
}

// caustics: the light network baked in Blender by refracting sunlight through
// the ocean simulation; two copies drift across each other so it moves
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 7.0 + vec2(0.031, 0.017) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 9.0 - vec2(0.019, 0.027) * t).r;
	return min(a, b) * 2.6 + a * b * 1.5;
}

void fragment() {
	if (hole_radius > 0.0) {
		vec2 dd = abs(wp.xz - player_pos.xz);
		if (max(dd.x, dd.y) < hole_radius) { discard; }
	}
	float sandm = COLOR.a;
	vec3 base = COLOR.rgb * brightness;
	float dist = length(wp - CAMERA_POSITION_WORLD);

	// large-scale tonal variation (breaks up tiling, patches of finer/darker sand)
	float m1 = texture(macro, wp.xz * 0.011).r;
	float m2 = texture(macro, wp.xz * 0.063 + vec2(0.31, 0.7)).r;
	base *= mix(0.78, 1.15, m1) * mix(0.9, 1.08, m2);

	// wave ripples: crest direction drifts slowly, phase warped by noise
	float flat_k = smoothstep(0.86, 0.97, wn.y);
	float rfade = sandm * flat_k * (1.0 - smoothstep(14.0, 40.0, dist));
	float ang = 0.6 + (m1 - 0.5) * 1.6;
	vec2 d = vec2(cos(ang), sin(ang));
	float k = 6.2831853 / ripple_len;
	float warp = texture(macro, wp.xz * 0.045).r * 7.0 + texture(macro, wp.xz * 0.19 + 0.4).r * 3.0 + texture(macro, wp.xz * 0.6 + 0.8).r * 1.2;
	// ripples break up into short, branching crests (like real sand bedforms)
	float breakup = smoothstep(0.25, 0.7, texture(macro, wp.xz * 0.35 + vec2(0.13, 0.57)).r);
	float ph = dot(wp.xz, d) * k + warp;
	float h = sin(ph) + 0.35 * sin(2.0 * ph + 1.2);        // asymmetric crest
	float dh = cos(ph) + 0.7 * cos(2.0 * ph + 1.2);
	float rip_amt = rfade * mix(0.3, 1.0, m2) * mix(0.35, 1.0, breakup);             // some areas smoothed
	vec3 nw = wn;
	nw.xz -= d * dh * ripple_slope * rip_amt;

	// grains (Blender sand): coral and shell sand with dark basalt specks; the
	// biome keeps its hue, the grains add their own light / dark variation.
	// Near: the real 0.3 m tile; further out a 1.3 m copy keeps some texture.
	float trough = 1.0 - (h * 0.5 + 0.5);
	vec2 suv = wp.xz / 0.3;
	vec2 suv2 = (mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wp.xz) / 1.3;
	float near_k = 1.0 - smoothstep(6.0, 16.0, dist);
	float mid_k = 1.0 - smoothstep(25.0, 60.0, dist);
	vec3 sg = texture(sand_albedo_tex, suv).rgb / SAND_MEAN;
	vec3 sg2 = texture(sand_albedo_tex, suv2).rgb / SAND_MEAN;
	vec3 sand_var = mix(mix(vec3(1.0), sg2, 0.6 * mid_k), sg, near_k);
	// dark grains collect in the ripple troughs
	float cav = texture(sand_height_tex, suv).g;
	base *= mix(vec3(1.0), sand_var, sandm);
	base *= mix(1.0, mix(1.05, 0.86, trough), rip_amt);
	// rock (slopes, basalt patches): the Blender basalt, triplanar
	vec3 tw = pow(abs(wn), vec3(4.0));
	tw /= tw.x + tw.y + tw.z;
	// (tone only, without the baked coralline crust; two scales, fading with
	// distance so the 2 m tile never shows as a pattern)
	float rk = (1.0 - sandm) * (1.0 - smoothstep(15.0, 45.0, dist));
	float rl = 1.0;
	if (rk > 0.01) {
		vec3 ra = texture(rock_albedo_tex, wp.zy * 0.5).rgb * tw.x + texture(rock_albedo_tex, wp.xz * 0.5).rgb * tw.y
				+ texture(rock_albedo_tex, wp.xy * 0.5).rgb * tw.z;
		float crust = texture(rock_height_tex, wp.xz * 0.5).b * tw.y;
		vec2 big = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * wp.xz * 0.13;
		float ra2 = dot(texture(rock_albedo_tex, big).rgb, vec3(0.3, 0.59, 0.11)) / 0.31;
		rl = mix(dot(ra, vec3(0.3, 0.59, 0.11)) / 0.31, 1.0, crust) * mix(1.0, ra2, 0.4);
	}
	base *= mix(1.0, clamp(rl, 0.3, 2.0), rk * 0.85);
	float g = texture(grain, wp.xz * 1.7).r;

	// rock relief (strong on basalt slopes) + fine grain bumps on sand
	nw += tri_perturb(wp, wn, 0.3) * mix(1.0, 0.18, sandm);
	nw += tri_perturb(wp, wn, 1.4) * mix(0.35, 0.0, sandm);
	// sand grains relief
	vec3 sn = tn(sand_normal_tex, suv) * near_k + tn(sand_normal_tex, suv2) * 0.5 * mid_k * (1.0 - near_k);
	nw += vec3(sn.x, 0.0, -sn.y) * 0.8 * sandm;
	// basalt relief, triplanar
	vec3 rx = tn(rock_normal_tex, wp.zy * 0.5);
	vec3 ry = tn(rock_normal_tex, wp.xz * 0.5);
	vec3 rz = tn(rock_normal_tex, wp.xy * 0.5);
	nw += (vec3(0.0, rx.y, rx.x) * tw.x + vec3(ry.x, 0.0, -ry.y) * tw.y + vec3(rz.x, rz.y, 0.0) * tw.z) * 1.2 * (1.0 - sandm) * (1.0 - smoothstep(20.0, 50.0, dist));
	nw = normalize(nw);

	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = base;
	ROUGHNESS = mix(0.7, 0.97, sandm);
	SPECULAR = 0.35;
	AO = mix(1.0, 0.75 + 0.25 * (h * 0.5 + 0.5), rip_amt) * mix(1.0, mix(0.7, 1.0, cav), sandm * near_k);
	AO_LIGHT_AFFECT = 0.4;
	float ct = TIME * 0.7;
	float c = caustic_at(wp.xz, TIME);
	caus = c * exp(-max(-wp.y, 0.0) / caustic_fade_depth) * (1.0 - smoothstep(30.0, 70.0, dist)) * (1.0 - smoothstep(-0.6, 0.2, wp.y));
}

// Lambert + sunlight caustics that respect shadows (ATTENUATION).
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		boost += caus * caustic_strength;
	}
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 24.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.04 * boost;
}
