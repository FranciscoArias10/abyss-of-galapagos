// Volcanic rock: triplanar relief, vesicles (gas pits), colour mottling,
// sediment settled on upward faces and shadow-aware sunlight caustics.
shader_type spatial;
render_mode diffuse_lambert;

uniform vec4 rock_color : source_color = vec4(0.1, 0.095, 0.095, 1.0);
uniform vec4 dust_color : source_color = vec4(0.32, 0.27, 0.19, 1.0);
uniform float dust = 0.7;
uniform float relief = 0.9;
uniform float algae = 0.85;
uniform vec4 algae_color : source_color = vec4(0.2, 0.25, 0.1, 1.0);
uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float coralline = 1.0;     // pink coralline algae crust under water
// basalt baked in Blender (tools/blender/make_seafloor.py), 1 m tile
global uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D rock_height_tex : filter_linear_mipmap, repeat_enable;
const vec3 ROCK_MEAN = vec3(0.341, 0.302, 0.312);

varying vec3 wp;
varying vec3 wn;
varying float caus;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

// caustics: the light network baked in Blender by refracting sunlight through
// the ocean simulation; two copies drift across each other so it moves
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 7.0 + vec2(0.031, 0.017) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 9.0 - vec2(0.019, 0.027) * t).r;
	return min(a, b) * 2.6 + a * b * 1.5;
}

void fragment() {
	vec3 w = tri_w(wn);
	vec3 nw = wn + tri_perturb(wp, w, 0.25) * relief + tri_perturb(wp, w, 1.1) * relief * 0.55;
	nw = normalize(nw);
	float mott = tri_tex(macro, wp, w, 0.09);
	float g = tri_tex(grain, wp, w, 2.3);
	vec3 col = rock_color.rgb * mix(0.65, 1.45, mott) * mix(0.85, 1.12, g);
	// vesicles: small dark pits
	float ves = smoothstep(0.74, 0.82, tri_tex(grain, wp + 7.0, w, 4.5));
	col *= 1.0 - ves * 0.6;
	// the Blender basalt: vesicles, cracks, flow texture, coralline crust
	float bs = 0.75;   // 1.33 m per tile
	vec3 ba = (texture(rock_albedo_tex, wp.zy * bs).rgb * w.x + texture(rock_albedo_tex, wp.xz * bs).rgb * w.y + texture(rock_albedo_tex, wp.xy * bs).rgb * w.z);
	vec3 bh = (texture(rock_height_tex, wp.zy * bs).rgb * w.x + texture(rock_height_tex, wp.xz * bs).rgb * w.y + texture(rock_height_tex, wp.xy * bs).rgb * w.z);
	vec3 bx = texture(rock_normal_tex, wp.zy * bs).xyz * 2.0 - 1.0;
	vec3 by = texture(rock_normal_tex, wp.xz * bs).xyz * 2.0 - 1.0;
	vec3 bz = texture(rock_normal_tex, wp.xy * bs).xyz * 2.0 - 1.0;
	nw = normalize(nw + (vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, -by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z) * relief * 1.3);
	float crust = bh.b * coralline * (1.0 - smoothstep(-1.5, -0.3, wp.y));   // only under water
	vec3 bas = ba / ROCK_MEAN;
	col *= mix(vec3(1.0), clamp(bas, 0.0, 3.0), 0.8 * (1.0 - bh.b));
	col = mix(col, vec3(0.52, 0.25, 0.34) * mix(0.8, 1.18, g), crust * 0.92);
	// rusty / greenish alteration streaks
	col = mix(col, col * vec3(1.5, 1.05, 0.75), smoothstep(0.6, 0.85, tri_tex(macro, wp + 3.0, w, 0.21)) * 0.6);
	// turf algae on sunlit upper faces in shallow water (patchy, lush golden-olive)
	float up = smoothstep(0.42, 0.85, nw.y + (g - 0.5) * 0.35);
	float shallow = 1.0 - smoothstep(22.0, 52.0, -wp.y);
	float patch = smoothstep(0.30, 0.62, tri_tex(macro, wp + 11.0, w, 0.16) + (g - 0.5) * 0.4);
	float alg = smoothstep(0.20, 0.72, wn.y) * shallow * patch * algae;
	vec3 alg_col = mix(algae_color.rgb * 1.15, algae_color.rgb * vec3(1.65, 1.32, 0.65), tri_tex(grain, wp, w, 3.1));
	col = mix(col, alg_col * mix(0.7, 1.15, g), alg);
	// sediment on upward faces, broken up by noise
	float d = up * dust * smoothstep(0.3, 0.6, mott + 0.15) * (1.0 - alg * 0.7);
	col = mix(col, dust_color.rgb, d);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.82, 0.96, d), 1.0, alg);
	SPECULAR = 0.4;
	AO = (1.0 - ves * 0.5) * mix(0.75, 1.0, bh.g);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(nw, wn, d * 0.6)), 0.0)).xyz);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float ct = TIME * 0.7;
	caus = (caustic_at(wp.xz, TIME))
		* exp(-max(-wp.y, 0.0) / 22.0) * smoothstep(0.2, 0.8, wn.y) * (1.0 - smoothstep(30.0, 70.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 1.7 : 1.0;
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 20.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.05;
}
