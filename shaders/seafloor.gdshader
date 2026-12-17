// Realistic Galápagos seafloor: rippled coral-volcanic sand channels woven with
// lush emerald-olive marine moss / reef algal turf patches on shallow shelves and
// mossy fractured volcanic basalt on slopes, with shadow-aware sunlight caustics.
// Vertex COLOR.rgb = biome tint (linear), COLOR.a = sand mask (1 = loose sand).
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_rough_ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float use_moss_tex = 0.0;
uniform float use_sand_rough_tex = 0.0;
uniform float brightness = 0.64;
uniform float ripple_len = 0.42;
uniform float ripple_slope = 0.11;

varying vec3 wp;
varying vec3 wn;
varying float caus;
uniform float caustic_strength = 1.75;
uniform float caustic_fade_depth = 28.0;
uniform float hole_radius = 0.0;    // far mesh: cut out where detailed chunks are
global uniform vec3 player_pos;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_perturb(vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec2 tx = texture(detail_nrm, p.zy * s).xy * 2.0 - 1.0;
	vec2 ty = texture(detail_nrm, p.xz * s).xy * 2.0 - 1.0;
	vec2 tz = texture(detail_nrm, p.xy * s).xy * 2.0 - 1.0;
	return vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
}

global uniform sampler2D sand_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D sand_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D sand_height_tex : filter_linear_mipmap, repeat_enable;
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_height_tex : filter_linear_mipmap, repeat_enable;
const vec3 SAND_MEAN = vec3(0.629, 0.614, 0.557);   // mean of sand_albedo.png

vec3 tn(sampler2D t, vec2 uv) {
	return texture(t, uv).xyz * 2.0 - 1.0;
}

global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.35 + a * b * 1.85;
	return pow(clamp(web, 0.0, 2.4), 1.9);
}

void fragment() {
	if (hole_radius > 0.0) {
		vec2 dd = abs(wp.xz - player_pos.xz);
		if (max(dd.x, dd.y) < hole_radius) { discard; }
	}
	float sandm = COLOR.a;
	vec3 base = COLOR.rgb * brightness;
	float dist = length(wp - CAMERA_POSITION_WORLD);

	// Large-scale tonal variation (breaks up tiling, organic reef/sand zoning)
	float m1 = texture(macro, wp.xz * 0.011).r;
	float m2 = texture(macro, wp.xz * 0.048 + vec2(0.31, 0.7)).r;
	float m3 = texture(macro, wp.xz * 0.14 + vec2(0.73, 0.19)).r;
	base *= mix(0.78, 1.15, m1) * mix(0.90, 1.08, m2);

	// Galápagos shallow reef moss / algal-turf mask (underwater 0.8..32 m):
	// Forms organic emerald-olive reef gardens & mossy rocky shelves with bright
	// rippled sand valleys winding naturally between them (Photos 5, 7, 8!).
	float underwater = 1.0 - smoothstep(-1.1, -0.2, wp.y);
	float reef_depth = underwater * (1.0 - smoothstep(22.0, 48.0, -wp.y));
	float reef_field = m1 * 0.48 + m2 * 0.38 + m3 * 0.24;
	// Rockier slopes grow moss readily; flat sandy areas form lush organic reef patches
	float slope_moss = (1.0 - sandm) * smoothstep(0.45, 0.85, wn.y) * smoothstep(0.28, 0.62, reef_field);
	float flat_moss = sandm * smoothstep(0.58, 0.78, reef_field) * 0.7;
	float moss_mask = clamp(max(slope_moss * 1.15, flat_moss * 0.92) * reef_depth, 0.0, 0.92);
	// Subtle olive algal biofilm tint around the edges of moss beds & ripple troughs
	float algae_rim = smoothstep(0.38, 0.64, reef_field) * reef_depth * (1.0 - moss_mask);

	// Wave ripples on open loose sand (suppressed under thick mossy reef carpets)
	float flat_k = smoothstep(0.86, 0.97, wn.y);
	float rfade = sandm * (1.0 - moss_mask * 0.85) * flat_k * (1.0 - smoothstep(14.0, 40.0, dist));
	float ang = 0.6 + (m1 - 0.5) * 1.6;
	vec2 d = vec2(cos(ang), sin(ang));
	float k = 6.2831853 / ripple_len;
	float warp = texture(macro, wp.xz * 0.045).r * 7.0 + texture(macro, wp.xz * 0.19 + 0.4).r * 3.0 + texture(macro, wp.xz * 0.6 + 0.8).r * 1.2;
	float breakup = smoothstep(0.25, 0.7, texture(macro, wp.xz * 0.35 + vec2(0.13, 0.57)).r);
	float ph = dot(wp.xz, d) * k + warp;
	float h = sin(ph) + 0.35 * sin(2.0 * ph + 1.2);
	float dh = cos(ph) + 0.7 * cos(2.0 * ph + 1.2);
	float rip_amt = rfade * mix(0.3, 1.0, m2) * mix(0.35, 1.0, breakup);
	vec3 nw = wn;
	nw.xz -= d * dh * ripple_slope * rip_amt;

	// Blender 5.3 Cycles-baked tileable stylized PBR sand ripples + coastal grains
	float trough = 1.0 - (h * 0.5 + 0.5);
	vec2 suv = wp.xz / 2.6;
	vec2 suv2 = (mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84)) * wp.xz) / 5.4;
	float near_k = 1.0 - smoothstep(14.0, 34.0, dist);
	float mid_k = 1.0 - smoothstep(30.0, 72.0, dist);
	vec3 sg = clamp(texture(sand_albedo_tex, suv).rgb / SAND_MEAN, 0.55, 1.55);
	vec3 sg2 = clamp(texture(sand_albedo_tex, suv2).rgb / SAND_MEAN, 0.65, 1.40);
	vec3 sand_var = mix(mix(vec3(1.0), sg2, 0.55 * mid_k), mix(sg2, sg, 0.78), near_k);
	vec3 sh_tex = texture(sand_height_tex, suv).rgb;
	float cav = sh_tex.g;
	float sand_rgh = use_sand_rough_tex > 0.5 ? texture(sand_roughness_tex, suv).r : 0.88;
	base *= mix(vec3(1.0), sand_var, sandm);
	base *= mix(1.0, mix(1.04, 0.90, trough), rip_amt * 0.55);
	// Soft olive-green algal tint in sheltered troughs near reef patches
	base = mix(base, base * vec3(0.82, 0.92, 0.70), algae_rim * (0.18 + 0.25 * trough));

	// Basalt slopes (triplanar volcanic rock)
	vec3 tw = pow(abs(wn), vec3(4.0));
	tw /= tw.x + tw.y + tw.z;
	float rk = (1.0 - sandm) * (1.0 - smoothstep(15.0, 48.0, dist));
	float rl = 1.0;
	if (rk > 0.01) {
		vec3 ra = texture(rock_albedo_tex, wp.zy * 0.5).rgb * tw.x + texture(rock_albedo_tex, wp.xz * 0.5).rgb * tw.y
				+ texture(rock_albedo_tex, wp.xy * 0.5).rgb * tw.z;
		float crust = texture(rock_height_tex, wp.xz * 0.5).b * tw.y;
		vec2 big = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * wp.xz * 0.13;
		float ra2 = dot(texture(rock_albedo_tex, big).rgb, vec3(0.3, 0.59, 0.11)) / 0.34;
		rl = mix(dot(ra, vec3(0.3, 0.59, 0.11)) / 0.34, 1.0, crust * 0.6) * mix(1.0, ra2, 0.4);
	}
	base *= mix(1.0, clamp(rl, 0.3, 2.0), rk * 0.85);

	// Rock relief + sand grain relief
	nw += tri_perturb(wp, wn, 0.3) * mix(1.0, 0.18, sandm);
	nw += tri_perturb(wp, wn, 1.4) * mix(0.35, 0.0, sandm);
	vec3 sn = tn(sand_normal_tex, suv) * near_k + tn(sand_normal_tex, suv2) * 0.45 * mid_k;
	nw += vec3(sn.x, 0.0, -sn.y) * 1.15 * sandm * (1.0 - moss_mask * 0.8);
	float rock_n_fade = (1.0 - sandm) * (1.0 - smoothstep(20.0, 48.0, dist));
	if (rock_n_fade > 0.02) {
		vec3 rx = tn(rock_normal_tex, wp.zy * 0.5);
		vec3 ry = tn(rock_normal_tex, wp.xz * 0.5);
		vec3 rz = tn(rock_normal_tex, wp.xy * 0.5);
		nw += (vec3(0.0, rx.y, rx.x) * tw.x + vec3(ry.x, 0.0, -ry.y) * tw.y + vec3(rz.x, rz.y, 0.0) * tw.z) * 1.45 * rock_n_fade;
	}

	// Dual-scale Galápagos green marine moss / algal turf overlay on seabed reef zones
	float moss_ao = 1.0;
	float moss_rough = 0.92;
	if (use_moss_tex > 0.5 && moss_mask > 0.01) {
		vec2 muv1 = wp.xz * 0.72;
		vec2 muv2 = (mat2(vec2(0.78, 0.62), vec2(-0.62, 0.78)) * wp.xz) * 0.24;
		vec3 ma1 = texture(moss_albedo_tex, muv1).rgb;
		vec3 ma2 = texture(moss_albedo_tex, muv2).rgb;
		vec3 mrao = texture(moss_rough_ao_tex, muv1).rgb;
		vec3 mn = tn(moss_normal_tex, muv1) * (1.0 - smoothstep(10.0, 32.0, dist)) + tn(moss_normal_tex, muv2) * 0.45;
		vec3 moss_col = mix(ma2, ma1, 0.65) * mix(vec3(0.85, 1.08, 0.76), vec3(1.12, 1.05, 0.65), m3) * 0.88;
		// real turf algae read olive / brown-green under water, not emerald
		moss_col = mix(vec3(dot(moss_col, vec3(0.3, 0.59, 0.11))), moss_col, 0.62) * vec3(0.95, 0.93, 0.72);
		base = mix(base, moss_col, moss_mask);
		nw += vec3(mn.x, 0.0, -mn.y) * 0.95 * moss_mask;
		moss_ao = mrao.g;
		moss_rough = mrao.r;
	}

	nw = normalize(nw);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = base;
	ROUGHNESS = mix(mix(0.68, sand_rgh, sandm), moss_rough, moss_mask);
	SPECULAR = mix(0.34, 0.20, moss_mask);
	AO = mix(1.0, 0.75 + 0.25 * (h * 0.5 + 0.5), rip_amt)
		* mix(1.0, mix(0.7, 1.0, cav), sandm * near_k * (1.0 - moss_mask))
		* mix(1.0, moss_ao, moss_mask);
	AO_LIGHT_AFFECT = 0.42;
	float c = caustic_at(wp.xz, TIME);
	caus = c * exp(-max(-wp.y, 0.0) / caustic_fade_depth) * (1.0 - smoothstep(32.0, 75.0, dist)) * (1.0 - smoothstep(-0.6, 0.2, wp.y));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = 1.0;
	vec3 caustic_tint = vec3(0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		boost += caus * caustic_strength;
		caustic_tint = vec3(0.42, 0.94, 1.0) * caus * 0.14 * ndl * ATTENUATION;
	}
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caustic_tint;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 24.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.055 * boost;
}
