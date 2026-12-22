// The inside of the submarine caves (tools/blender/make_caves.py): old lava seen from
// within, laid in world space on the three axes. The walls carry the marks of the flow
// that emptied them, floor and roof are ropy pahoehoe; sand from the opening and silt lie
// on the floors; crusts of sponge where a little daylight still gets, coralline algae and
// turf only at the pit itself. Vertex COLOR: r occlusion, g loose sand, b worn edges,
// a tone of the lava layer.
shader_type spatial;
render_mode diffuse_lambert;

uniform sampler2D wall_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lava_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float brightness = 1.75;
uniform vec4 sand_color : source_color = vec4(0.52, 0.43, 0.30, 1.0);

global uniform sampler2D grit_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D grit_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
#include "res://shaders/cave.gdshaderinc"

const float TILE = 4.0;
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

varying vec3 wp;
varying vec3 wn;
varying float day;
varying float caus;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.35 + a * b * 1.85;
	return pow(clamp(web, 0.0, 2.4), 1.9);
}

// one lava map laid on the three axes; n gathers the tilt of its relief
vec4 laid(sampler2D side_a, sampler2D side_n, sampler2D top_a, sampler2D top_n, float tile, vec3 w, inout vec3 n) {
	vec4 c = vec4(0.0);
	if (w.x > 0.02) {
		vec2 uv = vec2(wp.z, -wp.y) / tile;
		vec2 t = texture(side_n, uv).xy * 2.0 - 1.0;
		c += texture(side_a, uv) * w.x;
		n += vec3(0.0, t.y, t.x) * w.x;
	}
	if (w.z > 0.02) {
		vec2 uv = vec2(wp.x + 1.7, -wp.y) / tile;
		vec2 t = texture(side_n, uv).xy * 2.0 - 1.0;
		c += texture(side_a, uv) * w.z;
		n += vec3(t.x, t.y, 0.0) * w.z;
	}
	if (w.y > 0.02) {
		vec2 uv = (mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * wp.xz) / tile;
		vec2 t = texture(top_n, uv).xy * 2.0 - 1.0;
		c += texture(top_a, uv) * w.y;
		n += vec3(0.88 * t.x + 0.47 * t.y, 0.0, 0.47 * t.x - 0.88 * t.y) * w.y;
	}
	return c / max((w.x > 0.02 ? w.x : 0.0) + (w.y > 0.02 ? w.y : 0.0) + (w.z > 0.02 ? w.z : 0.0), 0.01);
}

void fragment() {
	float dist = length(wp - CAMERA_POSITION_WORLD);
	day = cave_day(wp + wn * 0.35);
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 tilt = vec3(0.0);
	vec4 rock = laid(wall_albedo_tex, wall_normal_tex, floor_albedo_tex, floor_normal_tex, TILE, w, tilt);
	float m1 = texture(macro, wp.xz * 0.021 + wp.y * 0.013).r;
	float m2 = texture(macro, wp.zy * 0.055 + vec2(0.37, 0.11) + wp.x * 0.017).r;
	float m3 = texture(macro, wp.xz * 0.16 + wp.y * vec2(0.09, -0.07)).r;
	// no two stretches alike: the lava layers differ, and so do the flows that made them
	vec3 col = rock.rgb * brightness * mix(0.72, 1.22, m1) * mix(0.80, 1.18, COLOR.a)
			* mix(vec3(1.07, 0.97, 0.90), vec3(0.93, 1.0, 1.06), COLOR.a);
	float h = rock.a;
	// by the opening the rock is the same as outside, with what the light grows on it
	float lit = smoothstep(0.10, 0.42, day + (m2 - 0.5) * 0.16);
	if (lit > 0.01) {
		vec3 t2 = vec3(0.0);
		vec4 lava = laid(lava_albedo_tex, lava_normal_tex, lava_albedo_tex, lava_normal_tex, 5.0, w, t2);
		col = mix(col, lava.rgb * 1.55 * mix(0.78, 1.16, m1), lit);
		tilt = mix(tilt, t2, lit);
		h = mix(h, lava.a, lit);
	}
	// sponge and bryozoan crusts: small ragged patches, brick red, ochre and cream, close
	// together in the twilight, few and pale in the dark
	float dusk = smoothstep(0.004, 0.05, day) * (1.0 - smoothstep(0.25, 0.6, day));
	vec2 cp = (abs(wn.y) > 0.6 ? wp.xz : (abs(wn.x) > abs(wn.z) ? wp.zy : wp.xy)) + (m3 - 0.5) * 0.5;
	float n1 = texture(macro, cp * 0.62).r;
	float n2 = texture(macro, cp * 1.9 + 0.31).r;
	float n3 = texture(macro, cp * 5.1 + 0.67).r;
	float patchy = n1 * 0.50 + n2 * 0.26 + n3 * 0.14 + h * 0.10 + (m2 - 0.5) * 0.35;
	float crust = smoothstep(0.595, 0.665, patchy + 0.040 * dusk) * smoothstep(0.75, 0.35, wn.y) * mix(0.35, 0.68, dusk);
	if (crust > 0.01) {
		float hue = texture(macro, cp * 0.21 + 0.5).r;
		vec3 cc = mix(vec3(0.118, 0.040, 0.028), vec3(0.140, 0.084, 0.036), smoothstep(0.44, 0.58, hue));
		cc = mix(cc, vec3(0.140, 0.118, 0.086), smoothstep(0.58, 0.66, hue));
		cc = mix(vec3(0.125, 0.114, 0.094), cc, 0.15 + 0.85 * dusk);
		col = mix(col, cc * mix(0.55, 1.25, n3) * mix(0.75, 1.2, h), crust);
		tilt *= 1.0 - 0.4 * crust;
	}
	vec3 nw = wn + tilt * mix(1.15, 0.7, smoothstep(12.0, 40.0, dist));
	// the skin of the rock at arm's length
	float close = 1.0 - smoothstep(2.5, 9.0, dist);
	if (close > 0.01) {
		vec2 guv = abs(wn.y) > 0.6 ? wp.xz : (abs(wn.x) > abs(wn.z) ? wp.zy : wp.xy);
		vec3 skin = texture(grain_tex, guv / 0.55).rgb;
		vec2 st = (skin.rg * 2.0 - 1.0) * 1.7 * close;
		nw += abs(wn.y) > 0.6 ? vec3(-st.x, 0.0, -st.y) : (abs(wn.x) > abs(wn.z) ? vec3(0.0, st.y, -st.x) : vec3(-st.x, st.y, 0.0));
		col *= mix(1.0, 0.6 + 0.8 * skin.b, close);
	}
	float ao = COLOR.r * mix(0.55, 1.0, smoothstep(0.05, 0.5, h));
	col *= 1.0 + 0.45 * smoothstep(0.35, 0.9, COLOR.b) * h;
	// sand and silt: they fill the hollows of the floor first
	float sandm = smoothstep(0.40, 0.62, COLOR.g + (0.5 - h) * 0.55 + (m3 - 0.5) * 0.35);
	if (sandm > 0.01) {
		vec4 g = texture(grit_albedo_tex, wp.xz / 1.6);
		vec2 gn = texture(grit_normal_tex, wp.xz / 1.6).xy * 2.0 - 1.0;
		vec3 gr = texture(grain_tex, wp.xz / 0.9).rgb;
		float bits = smoothstep(0.55, 0.62, g.a) * smoothstep(0.02, 0.2, day);        // shells and pebbles, only near the way in
		vec3 sand = mix(vec3(0.098, 0.088, 0.072), sand_color.rgb * 0.43, smoothstep(0.0, 0.15, day)) * mix(0.78, 1.14, m1)   // silt, then sand from outside
				* mix(vec3(gr.b * 2.0), g.rgb / 0.604, bits);
		col = mix(col, sand, sandm);
		nw = mix(nw, wn + vec3(gn.x, 0.0, -gn.y) * bits + vec3(texture(macro, wp.xz * 0.45).r - 0.5, 0.0, texture(macro, wp.zx * 0.45 + 0.3).r - 0.5) * 0.35, sandm);
		ao = mix(ao, COLOR.r, sandm);
	}
	nw = normalize(nw);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = col * mix(0.42, 1.0, ao);               // the hollows stay dark under a lamp too
	ROUGHNESS = mix(0.74, 0.92, sandm);
	SPECULAR = 0.3;
	AO = mix(0.35, 1.0, ao) * mix(0.030, 1.0, day);
	AO_LIGHT_AFFECT = 0.0;
	// the blue light of the open water comes down the opening and along the first gallery
	// (the eye makes the most of what little there is)
	float blue = mix(pow(day, 0.62), day, smoothstep(0.2, 0.6, day));
	EMISSION = ALBEDO * cave_sea.rgb * (2.6 * blue * (1.0 - 0.75 * smoothstep(0.75, 1.0, day))) * mix(0.35, 1.0, ao) * (0.70 + 0.30 * nw.y);
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);
	float depth = max(-wp.y, 0.0);
	caus = day > 0.2 ? caustic_at(wp.xz, TIME) * exp(-depth / 28.0) * smoothstep(0.1, 0.7, wn.y) * (1.0 - smoothstep(32.0, 75.0, dist)) : 0.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float gain = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		// past the reach of its shadows the sun would come through the ground
		gain = mix(smoothstep(0.012, 0.09, day), smoothstep(0.30, 0.75, day), cave_eye.y) * (1.0 + caus * 1.75);
	}
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * gain;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), mix(48.0, 12.0, ROUGHNESS)) * ndl * ATTENUATION * LIGHT_COLOR * 0.014 * gain;     // stone hardly shines under water
}
