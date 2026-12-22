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
varying float base_y;   // model-space height: Blender rocks sit with y = 0 at the seabed

void vertex() {
	base_y = VERTEX.y;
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
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.4 + a * b * 1.9;
	return pow(clamp(web, 0.0, 2.5), 1.42);
}

void fragment() {
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float near_detail = 1.0 - smoothstep(20.0, 42.0, dist);
	vec3 w = tri_w(wn);
	float v_ao = mix(1.0, clamp(vcol.r, 0.18, 1.0), use_vcol);
	float v_moss = mix(smoothstep(0.15, 0.72, wn.y), clamp(vcol.g, 0.0, 1.0), use_vcol);
	float v_cor = mix(1.0, clamp(vcol.b * 1.3, 0.0, 1.0), use_vcol);

	vec3 nw = wn;
	if (near_detail > 0.02) {
		nw += tri_perturb(wp, w, 0.24) * relief * 0.6 * near_detail;
	}
	float mott = tri_tex(macro, wp, w, 0.075);
	float mott2 = tri_tex(macro, wp + vec3(5.3, 1.7, 8.9), w, 0.19);
	float g = near_detail > 0.02 ? mix(0.5, tri_tex(grain, wp, w, 2.2), near_detail) : 0.5;

	// Base: wet dark basalt with gentle large-scale tonal variation (clean, not noisy)
	vec3 col = rock_color.rgb * mix(0.72, 1.28, mott) * mix(0.90, 1.10, g);
	// Triplanar fractured volcanic basalt maps (1.4 m tile)
	float bs = 0.72;
	vec3 ba = texture(rock_albedo_tex, wp.zy * bs).rgb * w.x + texture(rock_albedo_tex, wp.xz * bs).rgb * w.y + texture(rock_albedo_tex, wp.xy * bs).rgb * w.z;
	vec3 bh = texture(rock_height_tex, wp.zy * bs).rgb * w.x + texture(rock_height_tex, wp.xz * bs).rgb * w.y + texture(rock_height_tex, wp.xy * bs).rgb * w.z;
	vec3 bx = texture(rock_normal_tex, wp.zy * bs).xyz * 2.0 - 1.0;
	vec3 by = texture(rock_normal_tex, wp.xz * bs).xyz * 2.0 - 1.0;
	vec3 bz = texture(rock_normal_tex, wp.xy * bs).xyz * 2.0 - 1.0;
	vec3 rock_n = vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z;
	nw = normalize(nw + rock_n * relief * 0.75);

	float underwater = 1.0 - smoothstep(-1.2, -0.15, wp.y);
	// coralline crust: patch shapes from the basalt map (b), only where the baked
	// mask allows it (shoulders, convex edges), so the stone stays mostly dark
	float crust = coralline * underwater * smoothstep(0.30, 0.75, v_cor)
		* smoothstep(0.45, 0.72, bh.b * 0.65 + mott2 * 0.45)
		* smoothstep(0.30, 0.62, mott);   // grouped in large areas, not spread evenly
	// basalt map as luminance only (vesicles, fracture lines): its baked pink
	// patches would tint the whole rock
	const vec3 LUMA = vec3(0.299, 0.587, 0.114);
	float bl = clamp(dot(ba, LUMA) / dot(ROCK_MEAN, LUMA), 0.0, 2.2);
	col *= mix(1.0, bl, 0.6);
	// warm iron-oxide streaks here and there
	col = mix(col, col * vec3(1.35, 1.05, 0.80), smoothstep(0.58, 0.85, mott2) * 0.35);
	// faces turned to the light read a little lighter (weathered), the foot darker
	col *= mix(0.82, 1.15, smoothstep(-0.2, 0.8, wn.y));
	// dusty-rose coralline crust: the colourful accent on the dark stone
	vec3 cor_col = mix(vec3(0.36, 0.17, 0.23), vec3(0.52, 0.27, 0.34), g) * mix(0.8, 1.1, bh.g) * mix(0.75, 1.0, bl);
	col = mix(col, cor_col, clamp(crust, 0.0, 0.85));

	// Restrained sunlit crown moss ONLY on flat upper shelves so dark rugged basalt faces stay crisp
	float shallow = 1.0 - smoothstep(22.0, 48.0, -wp.y);
	float moss_patch = smoothstep(0.32, 0.72, mott * 0.62 + mott2 * 0.52 + (g - 0.5) * 0.22);
	float moss_up = smoothstep(0.58, 0.90, wn.y) * (0.35 + 0.65 * v_moss);
	float alg = clamp(moss_up * shallow * underwater * moss_patch * algae * 0.72, 0.0, 0.42);
	alg *= (1.0 - crust * 0.65);

	vec3 moss_col = mix(algae_color.rgb * 0.68, algae_color.rgb * vec3(1.12, 1.10, 0.52), g);
	float moss_rough = 0.88;
	if (use_moss_tex > 0.5 && alg > 0.01) {
		float ms = 0.78;
		vec3 ma = texture(moss_albedo_tex, wp.zy * ms).rgb * w.x + texture(moss_albedo_tex, wp.xz * ms).rgb * w.y + texture(moss_albedo_tex, wp.xy * ms).rgb * w.z;
		vec3 tint_shift = mix(vec3(0.64, 0.90, 0.54), vec3(0.88, 0.82, 0.44), smoothstep(0.35, 0.72, mott2));
		moss_col = ma * tint_shift * 0.80;
	}
	col = mix(col, moss_col, alg);

	// sand settles on the flat ledges: pale lines that make the layers read
	float up = smoothstep(0.70, 0.93, nw.y + (g - 0.5) * 0.16);
	float d = up * dust * smoothstep(0.30, 0.62, mott + 0.12) * (1.0 - alg * 0.85) * underwater;
	col = mix(col, dust_color.rgb, d * 0.8);

	// baked crevice AO: undersides of the ledges and the cracks drop into shadow
	col *= mix(0.35, 1.12, v_ao);

	// sand skirt: the seabed's sand banks up around the foot of the formation
	float skirt = use_vcol * underwater
		* (1.0 - smoothstep(0.0, 0.42, base_y + (mott2 - 0.5) * 0.45 + (g - 0.5) * 0.3))
		* smoothstep(0.15, 0.6, wn.y);
	col = mix(col, vec3(0.44, 0.42, 0.35) * mix(0.85, 1.1, g), skirt * 0.6);
	d = max(d, skirt * 0.6);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.64, 0.92, d), moss_rough, alg);
	SPECULAR = mix(0.52, 0.22, alg);
	AO = v_ao * mix(0.55, 1.0, bh.g);
	AO_LIGHT_AFFECT = 0.52;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, wn, d * 0.35)), 0.0)).xyz);

	caus = caustic_at(wp.xz, TIME)
		* exp(-max(-wp.y, 0.0) / 28.0) * smoothstep(0.10, 0.70, wn.y)
		* underwater * (1.0 - smoothstep(32.0, 75.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 1.75 : 1.0;
	vec3 caustic_tint = LIGHT_IS_DIRECTIONAL ? vec3(0.40, 0.92, 1.0) * caus * 0.16 * ndl * ATTENUATION * LIGHT_COLOR / (PI * 1.2) : vec3(0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caustic_tint;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 22.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.055 * boost;
}
