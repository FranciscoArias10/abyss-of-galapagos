// The small algae of the garden of Camaño (scripts/camano.gd): clumps and tufts cut out of a
// sheet of sprigs (tools/blender/make_camano.py). They lean to and fro with the swell all
// together, part round the diver and, toward the end of their range, sink into the ground,
// which is painted with the same carpet.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float brightness = 0.56;
uniform float sway = 1.0;
uniform float range_end = 25.0;         // metres; 0: they never sink
uniform float translucency = 0.40;
uniform float caustic_strength = 0.7;
uniform vec4 cut[16];                   // the alpha at which each square of the sheet is cut out in its mipmaps 1 .. 4

global uniform vec3 player_pos;
global uniform vec3 water_current;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;

#include "res://shaders/garden.gdshaderinc"

varying vec3 wp;
varying float caus;
varying vec3 tint;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.4 + a * b * 1.9;
	return pow(clamp(web, 0.0, 2.5), 1.42);
}

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float own = hash12(o.xz * 0.37);
	float lum = 0.84 + 0.32 * hash12(o.xz * 1.7 + 3.1);
	// no two clumps have quite the same colour: some yellower, some duller
	tint = mix(vec3(0.94, 1.0, 0.92), vec3(1.10, 1.0, 0.82), own) * lum;
	vec3 from = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 r = from - o;
	if (range_end > 0.0) {
		float k = 1.0 - smoothstep(range_end * 0.70, range_end, distance(o.xz, player_pos.xz));
		r *= vec3(mix(0.75, 1.0, k), k, mix(0.75, 1.0, k));
	}
	float flex = UV2.x;
	// the swell, a slow surge that crosses the garden, and the shiver of each clump
	float ph = TIME * 1.15 - o.x * 0.21 - o.z * 0.13;
	float ph2 = TIME * 2.7 + own * 6.283 + r.y * 6.0;
	vec2 lean = vec2(0.86, 0.50) * (sin(ph) + 0.35 * sin(ph * 2.3 + 1.0)) * 0.032 + vec2(sin(ph2), cos(ph2 * 0.83)) * 0.007;
	lean += water_current.xz * 0.02;
	r.xz += lean * flex * sway;
	vec3 w = o + r;
	// softly out of the way of the diver
	vec3 d = w - player_pos;
	float near = (1.0 - smoothstep(0.35, 1.15, length(d))) * flex;
	w += normalize(d * vec3(1.0, 0.0, 1.0) + vec3(0.0001)) * near * 0.12 - vec3(0.0, near * 0.05, 0.0);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (w - from);
	wp = w;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	// from afar the threads run together: each square of the sheet keeps as open as it is
	float mip = textureQueryLod(albedo_tex, UV).x;
	vec2 sq = clamp(floor(UV * 4.0), vec2(0.0), vec2(3.0));
	vec4 k = cut[int(sq.y * 4.0 + sq.x)];
	float edge = mix(0.4, k.x, clamp(mip, 0.0, 1.0));
	edge = mix(edge, k.y, clamp(mip - 1.0, 0.0, 1.0));
	edge = mix(edge, k.z, clamp(mip - 2.0, 0.0, 1.0));
	edge = mix(edge, k.w, clamp(mip - 3.0, 0.0, 1.0));
	ALPHA = clamp(0.5 + (t.a - edge) * 2.0, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;       // the clump shades as one soft cushion
	}
	vec3 c = garden_light(t.rgb) * tint * clamp(COLOR.r, 0.0, 1.0) * brightness;
	ALBEDO = c;
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
	AO = clamp(COLOR.r * 1.15, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
	BACKLIGHT = c * vec3(0.95, 1.05, 0.55) * translucency;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	caus = caustic_at(wp.xz, TIME) * exp(-max(-wp.y, 0.0) / 24.0) * (1.0 - smoothstep(18.0, 36.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	vec3 e = ATTENUATION * LIGHT_COLOR / PI;
	if (!LIGHT_IS_DIRECTIONAL) {
		// the torch at arm's length shows their colours, it does not set them alight
		e /= 1.0 + 4.5 * max(e.r, max(e.g, e.b));
	}
	DIFFUSE_LIGHT += ndl * e * boost;
	// light that comes through the threads from behind
	float through = clamp((dot(-NORMAL, LIGHT) + 0.45) / 1.45, 0.0, 1.0) * 0.6 + pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * 0.8;
	DIFFUSE_LIGHT += through * e * BACKLIGHT / max(ALBEDO, vec3(0.004)) * boost;
}
