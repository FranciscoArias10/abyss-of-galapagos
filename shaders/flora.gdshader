// Organic reef flora, corals, sponges, anemones and kelp.
// Supports baked PBR maps (albedo, normal, roughness + AO), per-colony tint
// variation, shadow-aware sunlight caustics, translucency/backlight, selective
// vertex-alpha emission (anemone cores / kelp bladders), diver parting, and a
// hydrodynamic water-surface ceiling that bends tall fronds horizontally under
// the waves so plants never poke out into the air.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 albedo_alt : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float use_textures = 0.0;
uniform float uv_scale = 1.0;
uniform float normal_scale = 1.0;
uniform float sway = 0.4;
uniform float flutter = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength = 0.0;
uniform float emission_from_alpha = 0.0;   // 1.0 = mask emission by vertex COLOR.a
uniform float emission_from_tex = 0.0;     // 1.0 = multiply emission by rough_ao_tex.b
uniform float roughness = 0.65;
uniform float translucency = 0.25;
uniform float sheen = 0.25;
uniform float brightness = 1.38;
uniform float caustic_strength = 1.85;
uniform float give = 0.0;                  // how far (m) it leans out of the way of the diver's body: fans, black coral
uniform float water_ceiling = -0.35;       // fronds bend flat below this world Y
uniform float burrow = 0.0;                // garden eels: metres they slip back into the sand when the diver comes near, and at night

#include "res://shaders/cave.gdshaderinc"
global uniform vec3 water_current;
global uniform vec3 fish_clock;
global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;
varying float caus;
varying float colony_var;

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
	vec3 origin_w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	colony_var = hash12(origin_w.xz * 0.37);
	float h = max(VERTEX.y, 0.0);
	float flex = mix(UV.x, UV2.x, step(0.001, UV2.x + UV2.y));

	// organic multi-frequency ocean surge sway + liquid tip flutter
	// Uses max(h, flex) so both tall kelp AND low/side-mounted rock algae wave fluidly!
	float bend = max(h, flex * 1.15);
	float ph = TIME * 1.35 + origin_w.x * 0.21 + origin_w.z * 0.17;
	float ph2 = TIME * 2.15 - origin_w.x * 0.13 + origin_w.z * 0.25;
	float tip_w = mix(1.0, flex, step(0.01, flex));
	VERTEX.x += (sin(ph + h * 0.45) * 0.075 + sin(ph2 + flex * 3.2) * 0.035) * sway * bend;
	VERTEX.z += (cos(TIME * 1.05 + origin_w.z * 0.19 + h * 0.35) * 0.055 + cos(ph2 * 0.85 + flex * 2.6) * 0.028) * sway * bend;
	VERTEX += NORMAL * sin(TIME * 3.1 + flex * 7.8 + h * 1.8 + origin_w.x * 0.7) * flutter * flex * 0.055;

	// world-space push: lean with ocean current & part around the diver
	vec3 vw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cur_h = vec3(water_current.x, 0.0, water_current.z);
	vec3 push = cur_h * sway * min(bend, 7.0) * 0.16;
	vec3 d = vw - player_pos;
	float dist = length(d);
	float near = 1.0 - smoothstep(0.45, 2.3, dist);
	push += normalize(d + vec3(0.0001)) * vec3(1.0, 0.25, 1.0) * near * 0.95 * sway * clamp(bend * 0.75, 0.0, 1.0) * tip_w;
	if (give > 0.0) {
		// his body is a column: what it touches leans away from it as a whole, and lies down under it
		vec2 off = origin_w.xz - player_pos.xz;
		float away = length(vec3(d.x, d.y - clamp(d.y, -0.45, 0.45), d.z));
		float hit = (1.0 - smoothstep(0.30, 1.05, away)) * give * clamp(bend, 0.0, 1.4);
		push += vec3(off.x, 0.0, off.y) / max(length(off), 0.25) * hit;
		push.y -= hit * 0.55;
	}

	// hydrodynamic surface ceiling: fronds approaching the water surface arch
	// horizontally with the current so no plant ever protrudes into open air
	vec3 vw_after = vw + push;
	if (vw_after.y > water_ceiling) {
		float over = vw_after.y - water_ceiling;
		vec3 drift_dir = length(cur_h) > 0.02 ? normalize(cur_h) : normalize(vec3(cos(origin_w.x), 0.0, sin(origin_w.z)) + vec3(0.01, 0.0, 0.0));
		push.y -= over * 0.96;
		push.xz += drift_dir.xz * over * 0.85;
	}

	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	if (burrow > 0.0) {
		// each eel has its own idea of how near is too near
		float away = length(origin_w - player_pos) - colony_var * 1.3;
		VERTEX.y -= burrow * max(1.0 - smoothstep(1.5, 3.6, away), smoothstep(0.45 + 0.3 * colony_var, 0.70 + 0.3 * colony_var, fish_clock.z));
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 tint = mix(albedo.rgb, albedo_alt.rgb, colony_var);
	vec3 tex_alb = use_textures > 0.5 ? texture(albedo_tex, uv).rgb : vec3(1.0);
	vec3 rao = use_textures > 0.5 ? texture(rough_ao_tex, uv).rgb : vec3(roughness, 1.0, 0.0);

	float dark = cave_dark(wp);
	vec3 c = cave_tame(tint * tex_alb * clamp(COLOR.rgb, 0.0, 1.0) * brightness, VERTEX, dark);
	ALBEDO = c;
	ROUGHNESS = use_textures > 0.5 ? clamp(rao.r * (0.55 + roughness * 0.6), 0.18, 0.98) : roughness;
	AO = mix(1.0, mix(0.45, 1.0, rao.g), use_textures) * (1.0 - 0.66 * dark);
	AO_LIGHT_AFFECT = 0.45 * (1.0 - dark);
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);
	SPECULAR = 0.32;
	RIM = sheen;
	RIM_TINT = 0.5;
	BACKLIGHT = mix(c, c * vec3(0.22, 0.88, 0.74), 0.45) * translucency * 1.45;

	if (use_textures > 0.5 && normal_scale > 0.01) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	float em_mask = mix(1.0, clamp(COLOR.a, 0.0, 1.0), emission_from_alpha) * mix(1.0, rao.b, emission_from_tex);
	EMISSION = emission_color.rgb * emission_strength * em_mask * (1.0 - 0.8 * dark);

	float dist = length(wp - CAMERA_POSITION_WORLD);
	float depth_fade = exp(-max(-wp.y, 0.0) / 22.0) * (1.0 - smoothstep(-0.35, 0.1, wp.y));
	caus = caustic_at(wp.xz, TIME) * depth_fade * (1.0 - smoothstep(28.0, 68.0, dist)) * smoothstep(-0.2, 0.7, wn.y);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	vec3 caus_add = LIGHT_IS_DIRECTIONAL ? vec3(0.38, 0.92, 1.0) * caus * 0.16 * ndl * ATTENUATION * LIGHT_COLOR / (PI * 1.2) : vec3(0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caus_add;
	// Subsurface scattering: wrap-light + view-through-sun translucency so sunlit fronds glow from any angle
	float wrap_sss = clamp((dot(-NORMAL, LIGHT) + 0.55) / 1.55, 0.0, 1.0);
	float view_sss = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 2.4);
	float sss = wrap_sss * 0.65 + view_sss * 0.90;
	DIFFUSE_LIGHT += sss * ATTENUATION * LIGHT_COLOR * (BACKLIGHT / PI) * boost;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, hv), 0.0, 1.0), 22.0) * ndl * ATTENUATION * LIGHT_COLOR * (0.05 * (1.0 - ROUGHNESS * 0.6));
}
