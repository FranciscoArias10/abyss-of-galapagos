// Galápagos seafloor: pale coral-volcanic sand in natural ripples, strewn with
// basalt pebbles, shell and coral bits (tools/blender/make_seabed_maps.py), and
// old lava flows that crop out of it, grown over with turf and pink coralline
// algae, with shadow-aware sunlight caustics.
// Vertex COLOR.rgb = biome tint (linear), COLOR.a = loose sand (1) or lava (0),
// given every 2 m: the relief of the flow draws the actual edge between them.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brightness = 0.43;
uniform float lava_brightness = 1.55;
uniform vec4 turf_olive : source_color = vec4(0.33, 0.35, 0.15, 1.0);
uniform vec4 turf_brown : source_color = vec4(0.37, 0.29, 0.14, 1.0);
uniform float caustic_strength = 1.75;
uniform float caustic_fade_depth = 28.0;
uniform float hole_radius = 0.0;    // far mesh: cut out where detailed chunks are
// the garden of Camaño (scripts/camano.gd): a carpet of low algae with bare silt between them
uniform vec4 garden_rect = vec4(0.0);           // x, z, 1 / width, 1 / depth of the map
uniform sampler2D garden_map : hint_default_black, filter_linear, repeat_disable;     // R garden, G silt, B rusty algae
uniform sampler2D carpet_green_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;     // a: height
uniform sampler2D carpet_green_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_rust_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_rust_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float garden_brightness = 0.50;
uniform sampler2D silt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
global uniform sampler2D grit_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D grit_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

#include "res://shaders/cave.gdshaderinc"
#include "res://shaders/garden.gdshaderinc"

const float LAVA_TILE = 5.0;                    // metres
const float LAVA_MEAN = 0.0684;                 // mean luminance of lava_albedo.png
const float GRIT_SAND = 0.604;                  // plain sand in grit_albedo.png (linear)
const vec3 LUMA = vec3(0.299, 0.587, 0.114);
const vec2 RIPPLE_DIR = vec2(0.825, 0.565);     // across the crests
const float CARPET_TILE = 2.4;
const float CARPET_DEEP = 0.13;                 // from the top of its cushions to the ground between them
const float SILT_TILE = 1.6;

varying vec3 wp;
varying vec3 wn;
varying float caus;
varying float dark;       // in a cave (cave.gdshaderinc)
varying float murk;       // how much of the green water of the garden there is: silt over the sand, little sun

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	murk = garden_rect.z > 0.0 ? 1.0 - smoothstep(1.2, 3.1, length(((wp.xz - garden_rect.xy) * garden_rect.zw - 0.5) * vec2(2.415, 2.743))) : 0.0;
}

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.35 + a * b * 1.85;
	return pow(clamp(web, 0.0, 2.4), 1.9);
}

// What lies on the sand: the pieces of the grit map whose rank (alpha) passes
// 1 - density. rgb = colour relative to plain sand, a = how much of a piece is here.
vec4 grit_at(vec2 uv, float density, out vec2 slope) {
	vec4 g = texture(grit_albedo_tex, uv);
	float th = 1.0 - density;
	float on = smoothstep(th, th + 0.09, g.a);
	slope = on > 0.0 ? texture(grit_normal_tex, uv).xy * 2.0 - 1.0 : vec2(0.0);
	return vec4(g.rgb / GRIT_SAND, on);
}

// Where the eye that looks along v (from the ground up to it) meets the carpet, whose hollows
// lie under the ground: the shift of p, and in z how high the carpet is there.
vec3 look_into(sampler2D tex, vec2 uv, vec2 turn, vec3 v, float dist) {
	float lod = textureQueryLod(tex, uv).x + 1.0;
	float h = textureLod(tex, uv, lod).a;
	int n = int(mix(14.0, 5.0, smoothstep(1.5, 9.0, dist)));
	vec2 all = -v.xz / max(v.y, 0.34) * CARPET_DEEP * smoothstep(0.04, 0.30, v.y);
	float ray = 1.0;
	float was = 1.0 - h;
	vec2 at = vec2(0.0);
	for (int i = 1; i <= n && ray > h; i++) {
		ray = 1.0 - float(i) / float(n);
		at = all * (1.0 - ray);
		was = max(ray + 1.0 / float(n) - h, 0.0);
		h = textureLod(tex, uv + (turn.x > 0.5 ? at.yx : at) / CARPET_TILE, lod).a;
	}
	float past = max(h - ray, 0.0);
	at -= all / float(n) * past / max(past + was, 0.0001);
	return vec3(at, h);
}

void fragment() {
	if (hole_radius > 0.0) {
		vec2 dd = abs(wp.xz - player_pos.xz);
		if (max(dd.x, dd.y) < hole_radius) { discard; }
	}
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float depth = max(-wp.y, 0.0);
	float underwater = 1.0 - smoothstep(-1.1, -0.2, wp.y);

	// large-scale variation: no two places look the same, no tiling to be seen
	float m1 = texture(macro, wp.xz * 0.011).r;
	float m2 = texture(macro, wp.xz * 0.048 + vec2(0.31, 0.7)).r;
	float m3 = texture(macro, wp.xz * 0.14 + vec2(0.73, 0.19)).r;
	float field = m1 * 0.42 + m2 * 0.36 + m3 * 0.34;
	vec3 nw = wn;
	float ao = 1.0;

	// --- the garden: the taller algae keep standing where the carpet gives way to the silt
	float grown = 0.0;
	vec3 plot = vec3(0.0);
	vec2 plot_n = vec2(0.0);
	float plot_ao = 1.0;
	vec2 gq = (wp.xz - garden_rect.xy) * garden_rect.zw;
	if (garden_rect.z > 0.0 && min(gq.x, gq.y) > 0.0 && max(gq.x, gq.y) < 1.0) {
		vec3 g = texture(garden_map, gq).rgb;
		if (g.r > 0.01) {
			vec2 p = wp.xz;
			float blot = texture(macro, wp.xz * 0.61 + vec2(0.17, 0.43)).r - 0.5;
			float rust_k = g.b + (m3 - 0.5) * 0.5 + blot * 0.9;
			if (dist < 10.0 && g.g < 0.55) {
				vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
				vec3 s = rust_k > 0.5 ? look_into(carpet_rust_tex, wp.zx / CARPET_TILE + 0.37, vec2(1.0), v, dist)
						: look_into(carpet_green_tex, wp.xz / CARPET_TILE, vec2(0.0), v, dist);
				p += s.xy * (1.0 - smoothstep(6.0, 10.0, dist)) * (1.0 - smoothstep(0.25, 0.55, g.g));
			}
			vec4 cg = texture(carpet_green_tex, p / CARPET_TILE);
			vec4 cr = texture(carpet_rust_tex, p.yx / CARPET_TILE + 0.37);
			vec4 si = texture(silt_tex, p / SILT_TILE);
			float rusty = smoothstep(0.38, 0.62, rust_k + (cr.a - cg.a) * 0.45);
			vec4 al = mix(cg, cr, rusty);
			float bare = smoothstep(0.36, 0.58, g.g + (0.45 - al.a) * 0.55 + (m3 - 0.5) * 0.35);
			grown = smoothstep(0.30, 0.55, g.r + (al.a - 0.5) * 0.45 + (m3 - 0.5) * 0.35);
			vec2 ng = texture(carpet_green_nrm, p / CARPET_TILE).xy * 2.0 - 1.0;
			vec2 nr = (texture(carpet_rust_nrm, p.yx / CARPET_TILE + 0.37).xy * 2.0 - 1.0).yx;
			vec2 ns = texture(silt_nrm, p / SILT_TILE).xy * 2.0 - 1.0;
			// the light hardly gets into the hollows
			float lit = mix(0.22, 1.18, smoothstep(0.12, 0.78, al.a));
			plot = mix(garden_light(al.rgb) * lit * mix(vec3(0.86, 1.0, 0.95), vec3(1.16, 1.02, 0.80), m2) * mix(0.72, 1.22, m3), si.rgb * vec3(0.78, 0.84, 0.92) * mix(0.85, 1.12, m2), bare);
			plot_n = mix(mix(ng, nr, rusty), ns, bare) * (1.0 - smoothstep(14.0, 34.0, dist));
			plot_ao = mix(mix(0.45, 1.0, al.a), 1.0, bare);
		}
	}

	// --- the lava flow: its relief decides how far the sand laps over it
	float sandm = 1.0;
	vec3 lava = vec3(0.0);
	float moss = 0.0;
	float dry = 0.0;
	if (COLOR.a < 0.985 && grown < 0.995) {
		vec3 tw = pow(abs(wn), vec3(4.0));
		tw /= tw.x + tw.y + tw.z;
		vec2 luv = (mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94)) * wp.xz) / LAVA_TILE;
		vec4 la = texture(lava_albedo_tex, luv);
		vec2 lt = texture(lava_normal_tex, luv).xy * 2.0 - 1.0;
		vec3 ln = vec3(0.94 * lt.x + 0.34 * lt.y, 0.0, 0.34 * lt.x - 0.94 * lt.y) * tw.y;
		if (tw.y < 0.93) {
			// steep ground: the same rock from the sides
			la = la * tw.y + texture(lava_albedo_tex, wp.zy / LAVA_TILE) * tw.x + texture(lava_albedo_tex, wp.xy / LAVA_TILE) * tw.z;
			vec2 lx = texture(lava_normal_tex, wp.zy / LAVA_TILE).xy * 2.0 - 1.0;
			vec2 lz = texture(lava_normal_tex, wp.xy / LAVA_TILE).xy * 2.0 - 1.0;
			ln += vec3(0.0, -lx.y, lx.x) * tw.x + vec3(lz.x, -lz.y, 0.0) * tw.z;
		}
		sandm = smoothstep(0.36, 0.60, COLOR.a + (0.5 - la.a) * 0.6 + (m3 - 0.5) * 0.4);
		// the flow seen three times larger breaks up the repeats
		float big = dot(texture(lava_albedo_tex, wp.zx / 17.3 + 0.21).rgb, LUMA) / LAVA_MEAN;
		vec3 tint = COLOR.rgb / max(dot(COLOR.rgb, LUMA), 0.02);
		lava = la.rgb * lava_brightness * mix(vec3(1.0), tint, 0.45) * mix(0.72, 1.18, m2) * mix(1.0, clamp(big, 0.55, 1.6), 0.5);
		// short algal turf on what the light reaches, thinning out with depth
		moss = underwater * (1.0 - sandm) * smoothstep(0.55, 0.85, wn.y) * (1.0 - smoothstep(16.0, 38.0, depth))
				* smoothstep(0.46, 0.66, field + (0.5 - la.a) * 0.25) * 0.85;
		if (moss > 0.01) {
			vec2 muv = wp.xz * 0.9;
			float tl = dot(texture(moss_albedo_tex, muv).rgb, LUMA);
			vec3 tc = mix(turf_olive.rgb, turf_brown.rgb, smoothstep(0.35, 0.65, m3)) * mix(0.5, 1.5, clamp(tl * 2.2, 0.0, 1.0));
			lava = mix(lava, tc, moss);
			vec2 mn = texture(moss_normal_tex, muv).xy * 2.0 - 1.0;
			ln = mix(ln, ln * 0.4 + vec3(mn.x, 0.0, -mn.y), moss);
		}
		// out of the water neither coralline nor turf covers it: land of its own colour
		// (Terrain.color_for), wet and slimy as far as the tide comes up
		dry = smoothstep(-0.3, 0.6, wp.y + (m3 - 0.5) * 0.7);
		if (dry > 0.0) {
			float l = dot(la.rgb, LUMA) / LAVA_MEAN;
			vec3 land = COLOR.rgb * mix(0.35, 1.0, l / (0.62 + 0.38 * l)) * mix(0.85, 1.15, m2);
			land *= mix(vec3(0.62, 0.66, 0.42), vec3(1.0), smoothstep(0.3, 1.1, wp.y + (m2 - 0.5) * 0.6));
			lava = mix(lava, land, dry);
		}
		float lk = (1.0 - sandm) * (1.0 - smoothstep(34.0, 80.0, dist));
		// the rough skin of the rock at arm's length
		vec3 skin = texture(grain_tex, wp.xz / 0.62).rgb;
		float sk = 1.0 - smoothstep(3.0, 11.0, dist);
		ln.xz -= (skin.rg * 2.0 - 1.0) * 2.2 * sk * tw.y;
		lava *= mix(1.0, 0.55 + 0.9 * skin.b, sk * tw.y);
		nw += ln * 1.25 * lk;
		nw += vec3(texture(detail_nrm, wp.xz * 0.17).xy * 2.0 - 1.0, 0.0).xzy * 0.55 * (1.0 - sandm);
		ao = mix(1.0, mix(0.5, 1.0, la.a), 1.0 - sandm);
	}

	// --- the sand
	vec3 base = lava;
	if (sandm > 0.004 && grown < 0.995) {
		vec3 sand = COLOR.rgb * brightness * mix(0.80, 1.14, m1) * mix(0.92, 1.07, m2);
		// gravel gathers in patches and along the flows that shed it
		float density = clamp(0.08 + 0.72 * smoothstep(0.53, 0.78, field) + 0.55 * smoothstep(0.98, 0.5, COLOR.a), 0.0, 0.92);
		// ripples where the ground is level enough, with calm stretches between them
		float calm = texture(macro, wp.xz * 0.027 + vec2(0.13, 0.57)).r + (m3 - 0.5) * 0.4;
		float rip = smoothstep(0.84, 0.96, wn.y) * smoothstep(0.34, 0.62, calm) * (1.0 - 0.8 * smoothstep(0.35, 0.8, density))
				* (1.0 - smoothstep(40.0, 75.0, dist)) * mix(1.0, 0.45, smoothstep(18.0, 45.0, depth)) * underwater;
		if (rip > 0.01) {
			vec2 bend = vec2(texture(macro, wp.xz * 0.019).r, texture(macro, wp.xz * 0.019 + vec2(0.5, 0.21)).r) - 0.5;
			vec2 w = wp.xz + bend * 2.6;
			vec2 across = vec2(-RIPPLE_DIR.y, RIPPLE_DIR.x);
			vec2 q = vec2(dot(w, RIPPLE_DIR), dot(w, across));
			vec3 r = mix(texture(ripple_tex, q / 5.12).rgb, texture(ripple_tex, q / 8.7 + vec2(0.31, 0.62)).rgb, smoothstep(0.42, 0.58, m2));
			vec2 sl = (r.rg * 2.0 - 1.0) * 0.8;
			nw.xz -= (RIPPLE_DIR * sl.x + across * sl.y) * rip * sandm;
			// dark grains and a film of algae settle in the troughs
			sand *= mix(vec3(1.0), mix(vec3(0.80, 0.82, 0.76), vec3(1.07), r.b), rip * 0.85);
			ao *= mix(1.0, 0.72 + 0.28 * r.b, rip * sandm);
		}
		float near_k = 1.0 - smoothstep(18.0, 38.0, dist);
		vec3 grit = vec3(1.0 - 0.2 * density);
		if (near_k > 0.0) {
			// the sand's own grains, then a layer of small pieces and one of larger ones
			vec3 gr = texture(grain_tex, wp.xz / 0.9).rgb;
			float gk = near_k * (1.0 - smoothstep(5.0, 14.0, dist));
			vec2 gn = (gr.rg * 2.0 - 1.0) * -0.8;
			gn.y = -gn.y;
			vec3 lay = vec3(mix(1.0, gr.b * 2.0, near_k));
			vec2 n1;
			vec2 n2;
			vec4 g1 = grit_at(wp.xz / 1.6, density, n1);
			vec4 g2 = grit_at((mat2(vec2(0.78, 0.62), vec2(-0.62, 0.78)) * wp.xz) / 2.9 + 0.37, max(density - 0.3, 0.0), n2);
			lay = mix(mix(lay, g1.rgb, g1.a), g2.rgb, g2.a);
			grit = mix(grit, lay, near_k);
			gn = mix(mix(gn * gk, n1, g1.a), n2, g2.a);
			nw += vec3(gn.x, 0.0, -gn.y) * near_k * sandm;
		}
		// a faint olive film of diatoms here and there
		sand = mix(sand, sand * vec3(0.84, 0.93, 0.72), smoothstep(0.5, 0.75, field) * underwater * (1.0 - smoothstep(20.0, 45.0, depth)) * 0.6);
		sand *= mix(vec3(1.0), vec3(0.25, 0.20, 0.12), murk);
		base = mix(lava, sand * grit, sandm);
	}

	base *= mix(1.0, 0.45, murk * (1.0 - sandm));
	if (grown > 0.0) {
		base = mix(base, plot * garden_brightness, grown);
		nw = mix(nw, wn + vec3(plot_n.x, 0.0, -plot_n.y) * 1.1, grown);
		ao = mix(ao, plot_ao, grown);
	}
	nw = normalize(nw);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = base;
	ROUGHNESS = mix(mix(mix(mix(0.78, 0.94, moss), 1.0, dry), 0.88, sandm), 1.0, grown);
	SPECULAR = 0.22;
	dark = cave_k.y > 0.0 ? cave_dark(wp) : 0.0;     // the caves lie under it
	AO = ao * (1.0 - 0.66 * dark);
	AO_LIGHT_AFFECT = 0.42 * (1.0 - dark);
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);
	caus = caustic_at(wp.xz, TIME) * exp(-depth / caustic_fade_depth) * (1.0 - smoothstep(32.0, 75.0, dist)) * (1.0 - smoothstep(-0.6, 0.2, wp.y)) * (1.0 - 0.62 * murk);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * (LIGHT_IS_DIRECTIONAL ? 1.0 - dark * cave_eye.y : 1.0);
	float boost = 1.0;
	vec3 caustic_tint = vec3(0.0);
	if (LIGHT_IS_DIRECTIONAL) {
		boost += caus * caustic_strength;
		caustic_tint = vec3(0.42, 0.94, 1.0) * caus * 0.14 * ndl * ATTENUATION * LIGHT_COLOR / (PI * 1.2);
	}
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caustic_tint;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 24.0) * ndl * ATTENUATION * LIGHT_COLOR * 0.055 * boost * (1.0 - smoothstep(0.90, 1.0, ROUGHNESS));
}
