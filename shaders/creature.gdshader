// Creature skin + swim deformation.
// The mesh is one continuous body pointing down -Z (head at z_head, tail at
// z_head + body_length). A travelling sine wave bends it sideways, growing
// toward the tail (anguilliform swimming); `turn` curves the whole body.
// Rays use `flap` instead: the wings beat up and down from the midline.
// Jaw parts (jaw_part = 1) hinge open around jaw_hinge with `jaw_open`.
// Skin: procedural mottling, stripes/bars and spots in local space, scale
// normals, countershading, a wet rim and a dark mouth interior.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(0.06, 0.07, 0.09, 1.0);
uniform float metallic = 0.3;
uniform float roughness = 0.32;
uniform vec4 emission : source_color = vec4(0.0);
uniform float emission_energy = 1.0;
uniform float glow_mask = 0.0;        // 1 = photophores / eyes / lure
uniform float countershade = 0.6;     // lighter belly
uniform vec4 belly_color : source_color = vec4(0.22, 0.2, 0.2, 1.0);
uniform float belly_line = 0.1;       // local y where the belly colour starts
uniform float belly_soft = 0.6;
uniform float rim = 0.35;
uniform sampler2D scale_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float scale_density = 2.5;
uniform float scale_strength = 0.45;
uniform float scale_edge = 0.0;       // >0: large scales drawn one by one, how dark their edges are
uniform float scale_size = 0.007;     // ...and how long each one is (m)
// patterns (all in model space)
uniform vec4 mottle_color : source_color = vec4(0.0);   // a = strength
uniform float mottle_scale = 1.5;
uniform vec4 stripe_color : source_color = vec4(0.0);   // a = strength
uniform float stripe_freq = 10.0;
uniform float stripe_axis = 0.0;      // 0 = lengthwise lines, 1 = vertical bars
uniform float stripe_sharp = 0.25;
uniform vec4 spot_color : source_color = vec4(0.0);     // a = strength
uniform float spot_scale = 6.0;
uniform float spot_size = 0.28;
uniform vec4 tail_color : source_color = vec4(0.0);     // a = strength, rear of body
uniform float tail_start = 0.8;
uniform float pore_strength = 0.0;    // fine leathery skin bumps
uniform float use_vcolor = 0.0;       // multiply albedo by the mesh vertex colour
// turtle-shell scutes: polygonal plates with radiating streaks and dark seams
uniform float scute = 0.0;
uniform float scute_scale = 4.0;
uniform vec4 scute_color : source_color = vec4(0.6, 0.45, 0.2, 1.0);

uniform float z_head = -2.5;
uniform float body_length = 14.5;
uniform float wave_len = 7.0;
uniform float amp = 0.55;
uniform float time_freq = 0.0;        // >0: animate from TIME (multimesh fish)
uniform float roam = 0.0;             // 1: a resident fish (WorldDecor), see vertex()
uniform float flap = 0.0;             // >0: ray wing beat amplitude (m at the tip)
uniform float wing_span = 1.0;

uniform float jaw_part = 0.0;
uniform vec3 jaw_hinge = vec3(0.0, -0.6, 0.2);
uniform float jaw_max = 0.65;         // radians
uniform vec3 mouth_min = vec3(-0.75, -1.0, -2.1);
uniform vec3 mouth_max = vec3(0.75, -0.3, 0.3);
uniform float mouth_mask = 0.0;       // +1 jaw floor (faces up), -1 mouth roof (faces down)

#include "res://shaders/cave.gdshaderinc"

instance uniform float swim_phase = 0.0;
instance uniform float swim_amount = 1.0;
instance uniform float turn = 0.0;
instance uniform float glow = 1.0;
instance uniform vec4 glow_color : source_color = vec4(0.25, 0.9, 1.0, 1.0);
instance uniform float jaw_open = 0.0;

varying vec3 lpos;
varying vec3 lnorm;
varying float body_t;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i + vec3(0, 0, 0)), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}
// distance to the nearest random point on a 2D grid (for spots)
float cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash3(vec3(i + g, 3.1)), hash3(vec3(i + g, 7.7)));
			d = min(d, length(g + o - f));
		}
	}
	return d;
}

// Rows of overlapping scales. x: how near the free edge of its scale p lies (1 on it),
// y: the tone of that scale. p in scales, the tail to +x.
vec2 scale_rows(vec2 p) {
	float row = floor(p.y);
	float v = fract(p.y) * 2.0 - 1.0;
	float x = p.x + 0.5 * mod(row, 2.0) + 0.45 * v * v;
	float s = fract(x);
	float edge = smoothstep(0.55, 0.92, s) * (1.0 - smoothstep(0.97, 1.0, s));
	return vec2(max(edge, 0.7 * smoothstep(0.72, 1.0, abs(v))), hash3(vec3(floor(x), row, 5.1)));
}

// nearest and second-nearest feature distances + id of the nearest cell
vec3 cells2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 9.0;
	float d2 = 9.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = vec2(hash3(vec3(i + g, 3.1)), hash3(vec3(i + g, 7.7))) * 0.8 + 0.1;
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; id = hash3(vec3(i + g, 1.3)); }
			else if (d < d2) { d2 = d; }
		}
	}
	return vec3(d1, d2, id);
}

// The round of a resident fish: an oval that breathes, never quite the same.
vec3 roam_path(float a, float r, float bob, float seed) {
	float e = r * (1.0 + 0.24 * sin(a * 2.0 + seed * 19.0) + 0.12 * sin(TIME * 0.13 + seed * 31.0));
	return vec3(cos(a) * e, bob * sin(a * 1.5 + seed * 23.0 + TIME * 0.21), sin(a) * e * 0.8);
}

void vertex() {
	// jaw hinge (before the body wave so the open jaw follows the swim)
	if (jaw_part > 0.5) {
		float a = -jaw_open * jaw_max;
		float c = cos(a);
		float s = sin(a);
		vec3 r = VERTEX - jaw_hinge;
		VERTEX = jaw_hinge + vec3(r.x, r.y * c - r.z * s, r.y * s + r.z * c);
		NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	}
	lpos = VERTEX;
	lnorm = NORMAL;
	float L = max(body_length, 0.01);
	float t = clamp((VERTEX.z - z_head) / L, 0.0, 1.0);
	body_t = t;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = swim_phase + TIME * time_freq + (o.x * 1.7 + o.z * 2.3) * step(0.001, time_freq);
	if (flap > 0.0) {
		// ray: wings beat with a wave running from the root to the tip
		float u = clamp(abs(VERTEX.x) / wing_span, 0.0, 1.0);
		float ph = phase - u * 1.6 - VERTEX.z * 0.8;
		VERTEX.y += sin(ph) * flap * swim_amount * u * u;
		float dw = sin(ph) * flap * swim_amount * 2.0 * u / wing_span;
		NORMAL = normalize(NORMAL - vec3(sign(VERTEX.x) * dw * NORMAL.y, 0.0, 0.0));
		// gentle tail sway
		VERTEX.x += sin(phase * 0.5 - VERTEX.z * 2.0) * 0.04 * t * t * L;
	} else {
		float k = 6.2831853 / wave_len;
		float a = amp * swim_amount;
		float env = 0.06 + t * t;
		float ph = phase - VERTEX.z * k;
		float off = sin(ph) * a * env + turn * t * t * L * 0.12;
		// derivative of the offset along z (for the normal)
		float denv = 2.0 * t / L;
		float d = sin(ph) * a * denv - cos(ph) * k * a * env + turn * 2.0 * t * 0.12;
		VERTEX.x += off;
		NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z - d * NORMAL.x));
	}
	if (roam > 0.5) {
		// a fish of a small group that lives round one rock: it swims a wandering
		// oval round its instance's origin, all on the GPU, and gives way to the
		// diver. INSTANCE_CUSTOM: radius (m), speed (m/s, signed), place on the
		// round (0..1), how far it rises and sinks (m)
		float r = max(INSTANCE_CUSTOM.x, 0.1);
		float seed = INSTANCE_CUSTOM.z;
		float a = seed * 6.2831853 + TIME * INSTANCE_CUSTOM.y / r;
		float da = 0.03 * sign(INSTANCE_CUSTOM.y);
		vec3 at = roam_path(a, r, INSTANCE_CUSTOM.w, seed);
		vec3 fwd = normalize(roam_path(a + da, r, INSTANCE_CUSTOM.w, seed) - at);
		vec3 side = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
		mat3 rot = mat3(side, cross(side, fwd), -fwd);
		vec3 off = o + at - player_pos;
		float near = length(off);
		at += normalize(off * vec3(1.0, 0.35, 1.0) + vec3(0.0001)) * max(0.0, 2.0 - near) * 0.8;
		VERTEX = rot * VERTEX + at / length(MODEL_MATRIX[0].xyz);
		NORMAL = rot * NORMAL;
	}
}

void fragment() {
	// countershading: darker back, paler belly
	float belly = smoothstep(belly_line, belly_line - belly_soft, lpos.y);
	belly *= clamp(0.55 - lnorm.y * 1.5, 0.0, 1.0);
	vec3 col = mix(albedo.rgb, belly_color.rgb, belly * countershade);
	col *= mix(vec3(1.0), COLOR.rgb, use_vcolor);
	float rough = roughness;
	if (glow_mask < 0.5) {
		// large-scale blotches + fine speckle
		float m = fbm(lpos * mottle_scale);
		float speck = vnoise(lpos * mottle_scale * 9.0);
		float blot = smoothstep(0.42, 0.68, m) * (0.75 + 0.25 * speck);
		col = mix(col, mottle_color.rgb, blot * mottle_color.a * (1.0 - belly * 0.6));
		col *= 1.0 + (m - 0.5) * 0.3 * step(0.001, mottle_color.a);
		// stripes / bars
		float coord = mix(lpos.y, lpos.z, stripe_axis) * stripe_freq + fbm(lpos * 3.0) * 0.4;
		float st = smoothstep(0.5 - stripe_sharp, 0.5 + stripe_sharp, abs(fract(coord) - 0.5) * 2.0);
		col = mix(col, stripe_color.rgb, (1.0 - st) * stripe_color.a);
		// spots (eagle-ray style), on the back only
		float sp = 1.0 - smoothstep(spot_size * 0.75, spot_size, cells(lpos.xz * spot_scale));
		col = mix(col, spot_color.rgb, sp * spot_color.a * (1.0 - belly));
		// scutes (shell plates)
		if (scute > 0.0) {
			vec3 c2 = cells2(lpos.xz * scute_scale);
			float seam = smoothstep(0.02, 0.09, c2.y - c2.x);
			float streak = fbm(vec3(lpos.xz * scute_scale * 6.0, c2.z * 10.0)) ;
			vec3 plate_col = mix(col, scute_color.rgb, smoothstep(0.35, 0.75, streak) * (0.6 + 0.4 * c2.z));
			plate_col *= 0.8 + 0.4 * c2.x;
			col = mix(col, mix(col * 0.35, plate_col, seam), scute * (1.0 - belly));
		}
		if (scale_edge > 0.0 && COLOR.a > 0.02) {
			vec2 sp2 = vec2(lpos.z, lpos.y * 1.25) / scale_size;
			vec2 fw = fwidth(sp2);
			vec2 sc = scale_rows(sp2);
			float seen = 1.0 - smoothstep(0.25, 0.75, max(fw.x, fw.y));
			col *= mix(1.0, mix(1.0 - scale_edge * 0.35, (1.0 - scale_edge * sc.x) * (0.86 + 0.28 * sc.y), seen), smoothstep(0.05, 0.85, COLOR.a));
		}
		// coloured tail / rear
		col = mix(col, tail_color.rgb, smoothstep(tail_start - 0.04, tail_start + 0.04, body_t) * tail_color.a);
		// mouth interior: dark red flesh only seen when the jaw opens
		if (abs(mouth_mask) > 0.5) {
			vec3 q = step(mouth_min, lpos) * step(lpos, mouth_max);
			float facing = smoothstep(0.2, 0.6, lnorm.y * mouth_mask);
			col = mix(col, vec3(0.2, 0.025, 0.035), q.x * q.y * q.z * facing);
		}
		rough = clamp(roughness + (m - 0.5) * 0.25, 0.05, 1.0);
	}
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = rough;
	// scale pattern projected on the flanks + fine leathery pores
	vec3 tn = texture(scale_tex, vec2(lpos.z, lpos.y) * scale_density).xyz * 2.0 - 1.0;
	mat3 mv = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 T = normalize(mv * vec3(0.0, 0.0, 1.0));
	vec3 B = normalize(mv * vec3(0.0, 1.0, 0.0));
	float side = abs(dot(NORMAL, normalize(mv * vec3(1.0, 0.0, 0.0))));
	vec3 bump = (T * tn.x + B * tn.y) * scale_strength * side;
	if (pore_strength > 0.0) {
		vec3 pp = lpos * 22.0;
		float n0 = vnoise(pp);
		bump += (T * (vnoise(pp + vec3(0.0, 0.0, 0.45)) - n0) + B * (vnoise(pp + vec3(0.0, 0.45, 0.0)) - n0)) * pore_strength * 6.0;
	}
	NORMAL = normalize(NORMAL + bump * (1.0 - glow_mask));
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dark = cave_dark(at);
	AO = 1.0 - 0.66 * dark;
	// the torch of an eye used to the dark is set for the rock further on: what swims in
	// front of it would burn white; and wet skin does not glisten in the water
	ALBEDO *= mix(1.0, clamp(0.13 + 0.055 * length(VERTEX), 0.17, 0.62), dark);
	METALLIC = metallic * (1.0 - 0.9 * dark);
	ROUGHNESS = mix(rough, max(rough, 0.62), dark);
	SPECULAR = 0.5 - 0.3 * dark;
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, at);
	RIM = rim * (1.0 - 0.8 * dark);
	RIM_TINT = 0.6;
	EMISSION = emission.rgb * emission_energy * (1.0 - glow_mask) + glow_mask * glow_color.rgb * glow;
}
