// Galápagos volcanic rock: triplanar fractured basalt relief, lush emerald-olive
// marine moss / Ulva algal turf on sunlit underwater tops & ledges, crusty pink
// coralline algae on mid-slopes, vertex-baked cavity AO, and shadow-aware caustics.
shader_type spatial;
render_mode diffuse_lambert;

uniform vec4 rock_color : source_color = vec4(0.10, 0.098, 0.096, 1.0);
uniform vec4 dust_color : source_color = vec4(0.32, 0.29, 0.21, 1.0);
uniform float dust = 0.55;
uniform float relief = 0.95;
uniform float algae = 1.0;
uniform vec4 algae_color : source_color = vec4(0.18, 0.34, 0.08, 1.0);
uniform float use_vcol = 0.0;      // 1.0 for Blender sculpted rocks (R=AO, G=moss, B=coralline)
uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float coralline = 0.9;     // pink-lavender coralline algae crust under water
// fractured volcanic basalt baked in tools/blender/make_reef_rocks.py (1.4 m tile)
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_height_tex : filter_linear_mipmap, repeat_enable;
// Galápagos emerald/olive marine moss & algal turf (tools/blender/make_reef_rocks.py)
uniform sampler2D moss_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_rough_ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float use_moss_tex = 0.0;
const vec3 ROCK_MEAN = vec3(0.365, 0.335, 0.342);

varying vec3 wp;
varying vec3 wn;
varying float caus;
varying vec3 vcol;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR.rgb;
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

vec3 tri_perturb(vec3 p, vec3 w, float s) {
	vec2 tx = texture(detail_nrm, p.zy * s).xy * 2.0 - 1.0;
	vec2 ty = texture(detail_nrm, p.xz * s).xy * 2.0 - 1.0;
	vec2 tz = texture(detail_nrm, p.xy * s).xy * 2.0 - 1.0;
	return vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
}

float tri_tex(sampler2D t, vec3 p, vec3 w, float s) {
	return texture(t, p.zy * s).r * w.x + texture(t, p.xz * s).r * w.y + texture(t, p.xy * s).r * w.z;
}

global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 7.0 + vec2(0.031, 0.017) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 9.0 - vec2(0.019, 0.027) * t).r;
	return min(a, b) * 2.6 + a * b * 1.5;
}

void fragment() {
	vec3 w = tri_w(wn);
	float v_ao = mix(1.0, clamp(vcol.r, 0.22, 1.0), use_vcol);
	float v_moss = mix(smoothstep(0.15, 0.72, wn.y), clamp(vcol.g, 0.0, 1.0), use_vcol);
	float v_cor = mix(1.0, 0.45 + 0.85 * clamp(vcol.b, 0.0, 1.0), use_vcol);

	vec3 nw = wn + tri_perturb(wp, w, 0.22) * relief;
	nw = normalize(nw);
	float mott = tri_tex(macro, wp, w, 0.075);
	float mott2 = tri_tex(macro, wp + vec3(5.3, 1.7, 8.9), w, 0.19);
	float g = tri_tex(grain, wp, w, 2.2);

	// Base wet volcanic basalt color with macro geological mottling
	vec3 col = rock_color.rgb * mix(0.62, 1.48, mott) * mix(0.84, 1.14, g);
	// Triplanar fractured volcanic basalt maps (1.4 m tile)
	float bs = 0.70;
	vec3 ba = texture(rock_albedo_tex, wp.zy * bs).rgb * w.x + texture(rock_albedo_tex, wp.xz * bs).rgb * w.y + texture(rock_albedo_tex, wp.xy * bs).rgb * w.z;
	vec3 bh = texture(rock_height_tex, wp.zy * bs).rgb * w.x + texture(rock_height_tex, wp.xz * bs).rgb * w.y + texture(rock_height_tex, wp.xy * bs).rgb * w.z;
	vec3 bx = texture(rock_normal_tex, wp.zy * bs).xyz * 2.0 - 1.0;
	vec3 by = texture(rock_normal_tex, wp.xz * bs).xyz * 2.0 - 1.0;
	vec3 bz = texture(rock_normal_tex, wp.xy * bs).xyz * 2.0 - 1.0;
	vec3 rock_n = vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z;
	nw = normalize(nw + rock_n * relief * 1.35);

	float underwater = 1.0 - smoothstep(-1.2, -0.15, wp.y);
	float crust = bh.b * coralline * underwater * v_cor * smoothstep(0.28, 0.72, mott2 + 0.12);
	vec3 bas = ba / ROCK_MEAN;
	col *= mix(vec3(1.0), clamp(bas, 0.0, 2.8), 0.82 * (1.0 - bh.b * 0.7));
	// Rusty / mineral streaks in volcanic lava bands
	col = mix(col, col * vec3(1.45, 1.08, 0.78), smoothstep(0.58, 0.84, tri_tex(macro, wp + 3.0, w, 0.18)) * 0.55);
	// Crusty pink-magenta coralline algae colonies (Lithothamnion, Photos 5 & 6)
	vec3 cor_col = mix(vec3(0.54, 0.24, 0.34), vec3(0.68, 0.38, 0.46), g) * mix(0.75, 1.15, bh.g);
	col = mix(col, cor_col, clamp(crust * 0.92, 0.0, 0.92));

	// Lush Galápagos marine moss & emerald/olive Ulva algal turf (Photos 7 & 8!)
	// Carpets sunlit upward-facing rock tops & terraced ledges underwater, leaving
	// dark wet black lava exposed on sheer overhangs and above sea level.
	float shallow = 1.0 - smoothstep(26.0, 58.0, -wp.y);
	float moss_patch = smoothstep(0.18, 0.58, mott * 0.65 + mott2 * 0.55 + (g - 0.5) * 0.25);
	float moss_up = smoothstep(0.12, 0.68, max(wn.y, nw.y * 0.85)) * (0.45 + 0.55 * v_moss);
	float alg = clamp(moss_up * shallow * underwater * moss_patch * algae * 1.25, 0.0, 0.95);
	// Slightly suppress moss inside the brightest coralline crust islands for natural contrast
	alg *= (1.0 - crust * 0.45);

	vec3 moss_col = mix(algae_color.rgb * 0.85, algae_color.rgb * vec3(1.45, 1.38, 0.62), g);
	float moss_ao = 1.0;
	float moss_rough = 0.92;
	if (use_moss_tex > 0.5 && alg > 0.01) {
		// Planar XZ projection for upward-growing marine moss (saves 6 texture fetches/px!)
		vec2 muv = wp.xz * 0.78;
		vec3 ma = texture(moss_albedo_tex, muv).rgb;
		vec3 mrao = texture(moss_rough_ao_tex, muv).rgb;
		vec3 my = texture(moss_normal_tex, muv).xyz * 2.0 - 1.0;
		vec3 mn = vec3(my.x, 0.0, -my.y);
		// Authentic rich Galápagos Ulva emerald & golden-olive Sargassum turf tones
		vec3 tint_shift = mix(vec3(0.84, 1.04, 0.70), vec3(1.08, 0.98, 0.54), smoothstep(0.35, 0.72, mott2));
		moss_col = ma * tint_shift * 1.06;
		moss_rough = mrao.r;
		moss_ao = mrao.g;
		nw = normalize(mix(nw, normalize(wn + mn * 1.35 + rock_n * 0.35), alg * 0.85));
	}
	col = mix(col, moss_col, alg);

	// Light coral sand dust settled in sheltered non-mossy hollows
	float up = smoothstep(0.55, 0.90, nw.y + (g - 0.5) * 0.25);
	float d = up * dust * smoothstep(0.35, 0.68, mott + 0.12) * (1.0 - alg * 0.82) * underwater;
	col = mix(col, dust_color.rgb, d * 0.75);

	// Apply sculpted vertex cavity AO so crevices & overhangs stay richly grounded
	col *= mix(0.68, 1.06, v_ao);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.76, 0.95, d), moss_rough, alg);
	SPECULAR = mix(0.42, 0.22, alg);
	AO = v_ao * mix(0.68, 1.0, bh.g) * mix(1.0, moss_ao, alg);
	AO_LIGHT_AFFECT = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, wn, d * 0.45)), 0.0)).xyz);

	float dist = length(wp - CAMERA_POSITION_WORLD);
	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 24.0) * smoothstep(0.15, 0.75, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 1.85 : 1.0;
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 20.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.05;
}
