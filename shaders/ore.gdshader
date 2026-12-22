// Minerals of the harvestable outcrops (tools/blender/make_ores.py): flat crystal
// faces, colour in the vertices (alpha = metal), under the scene's own caustics.
// Nothing glows: a face flashes when the diver swims past, as real ones do, and
// from afar the faces keep a little light so the outcrop stands out in the haze.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float brightness = 0.8;
uniform float roughness = 0.24;
uniform float matte = 1.0;               // how dull what is not metal is (vertex alpha 0): 1 earthy crust, 0 crystal
uniform float clarity = 0.0;             // clear crystal: deep where looked straight into, pale at its edges
uniform vec4 glint : source_color = vec4(0.75, 0.92, 1.0, 1.0);
uniform float glint_strength = 0.8;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;

#include "res://shaders/cave.gdshaderinc"

varying vec3 wp;
varying float caus;
varying float dark;       // in a cave (cave.gdshaderinc)

float hash1(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	return pow(clamp(min(a, b) * 2.4 + a * b * 1.9, 0.0, 2.5), 1.42);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	// (at the edge of a triangle smoothed by MSAA what the vertices carry runs out of range:
	// a black speck here, a white one there)
	vec4 paint = clamp(COLOR, 0.0, 1.0);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	// growth lines across the prism faces
	float line = hash1(floor(UV.y * 260.0) + floor(UV.x) * 31.0) - 0.5;
	vec3 col = paint.rgb;
	col *= 1.0 + line * 0.10 * step(0.0001, abs(UV.y));
	// looking into a clear face the light has gone through water-coloured depths
	vec3 deep = col * vec3(0.30, 0.52, 0.60);
	col = mix(col, deep, clarity * facing * (0.55 + 0.45 * hash1(floor(UV.x) + 3.0)));
	ALBEDO = col * brightness;
	float shiny = max(paint.a, 1.0 - matte);
	METALLIC = paint.a * 0.55;
	ROUGHNESS = mix(0.92, roughness, shiny);
	SPECULAR = 0.5 * shiny;

	// flashes: each face mirrors one of a few fixed lights somewhere over the diver
	vec3 wr = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	float flash = 0.0;
	flash = max(flash, pow(max(dot(wr, vec3(0.30, 0.91, 0.29)), 0.0), 260.0));
	flash = max(flash, pow(max(dot(wr, vec3(-0.62, 0.75, 0.23)), 0.0), 260.0));
	flash = max(flash, pow(max(dot(wr, vec3(0.12, 0.62, -0.78)), 0.0), 260.0));
	flash = max(flash, pow(max(dot(wr, vec3(0.80, 0.42, -0.43)), 0.0), 260.0));
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float far = smoothstep(3.0, 16.0, dist);
	float edge = pow(1.0 - facing, 3.0);
	// (in the dark there is only the torch to flash back, and it must not burn them white)
	dark = cave_dark(wp);
	EMISSION = glint.rgb * glint_strength * shiny * (flash * 0.9 + edge * 0.10) * (1.0 - 0.85 * dark)
			+ paint.rgb * glint_strength * mix(0.02, 0.14, far) * (1.0 - 0.6 * dark);
	ALBEDO = cave_tame(ALBEDO, VERTEX, dark);
	AO = 1.0 - 0.9 * dark;
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);

	caus = caustic_at(wp.xz, TIME) * exp(-max(-wp.y, 0.0) / 28.0) * (1.0 - smoothstep(-1.2, -0.15, wp.y))
			* (1.0 - smoothstep(30.0, 60.0, dist));
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * 1.6 : 1.0;
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 64.0) * ndl * ATTENUATION * LIGHT_COLOR
			* mix(vec3(0.10), ALBEDO, METALLIC) * (1.0 - ROUGHNESS) * (1.0 - 0.75 * dark);
}
