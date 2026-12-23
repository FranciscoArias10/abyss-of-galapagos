// Alpha-cut swaying Galápagos algae (rock turf, Caulerpa fronds, Sargassum
// branchlets). Separated from flora.gdshader so opaque corals, sea palms and
// seagrass keep full hardware early-Z depth rejection.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform vec4 albedo : source_color = vec4(0.46, 0.68, 0.34, 1.0);
uniform vec4 albedo_alt : source_color = vec4(0.36, 0.58, 0.34, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float uv_scale = 1.0;
uniform float normal_scale = 0.75;
uniform float sway = 0.55;
uniform float flutter = 1.20;
uniform float roughness = 0.52;
uniform float translucency = 0.42;
uniform float sheen = 0.25;
uniform float brightness = 1.12;
uniform float caustic_strength = 1.55;
uniform float give = 0.0;                  // how far (m) it leans out of the way of the diver's body: fans, black coral
uniform float water_ceiling = -0.35;
uniform float alpha_scissor = 0.36;
uniform float mip_alpha_boost = 0.3;   // keeps thin filaments from fading out with distance
uniform bool lace = false;              // a net of branches: a whole sheet once its meshes are too small to be told apart
uniform bool foliage_normals = false;   // both faces of a card take its baked canopy normal

global uniform vec3 player_pos;
global uniform vec3 water_current;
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

	// Fluid multi-frequency ocean surge + delicate frond tip flutter while roots stay locked to rock
	float bend = max(h, flex * 1.15);
	float ph = TIME * 1.45 + origin_w.x * 0.23 + origin_w.z * 0.19;
	float ph2 = TIME * 2.25 - origin_w.x * 0.15 + origin_w.z * 0.27;
	float tip_w = mix(1.0, flex, step(0.01, flex));
	VERTEX.x += (sin(ph + h * 0.50) * 0.08 + sin(ph2 + flex * 3.4) * 0.038) * sway * bend;
	VERTEX.z += (cos(TIME * 1.12 + origin_w.z * 0.21 + h * 0.40) * 0.06 + cos(ph2 * 0.85 + flex * 2.8) * 0.03) * sway * bend;
	VERTEX += NORMAL * sin(TIME * 3.2 + flex * 8.0 + h * 1.8 + origin_w.x * 0.7) * flutter * flex * 0.055;

	// Lean with ocean current & part softly around the diver
	vec3 vw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cur_h = vec3(water_current.x, 0.0, water_current.z);
	vec3 push = cur_h * sway * min(bend, 4.0) * 0.18;
	vec3 d = vw - player_pos;
	float dist = length(d);
	float near = 1.0 - smoothstep(0.45, 2.2, dist);
	push += normalize(d + vec3(0.0001)) * vec3(1.0, 0.25, 1.0) * near * 0.90 * sway * clamp(bend * 0.85, 0.0, 1.0) * tip_w;
	if (give > 0.0) {
		// his body is a column: what it touches leans away from it as a whole, and lies down under it
		vec2 off = origin_w.xz - player_pos.xz;
		float away = length(vec3(d.x, d.y - clamp(d.y, -0.45, 0.45), d.z));
		float hit = (1.0 - smoothstep(0.30, 1.05, away)) * give * clamp(bend, 0.0, 1.4);
		push += vec3(off.x, 0.0, off.y) / max(length(off), 0.25) * hit;
		push.y -= hit * 0.55;
	}

	// Keep tips safely beneath waves
	vec3 vw_after = vw + push;
	if (vw_after.y > water_ceiling) {
		float over = vw_after.y - water_ceiling;
		push.y -= over * 0.96;
	}

	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	vec4 tex_sample = texture(albedo_tex, uv);
	// the small mipmaps average thin filaments away: lift their coverage by the
	// mip level actually sampled (anisotropic filtering included)
	float mip = textureQueryLod(albedo_tex, uv).x;
	float cover = tex_sample.a * (1.0 + mip * mip_alpha_boost);
	if (lace) {
		float sheet = smoothstep(0.24, 0.42, textureLod(albedo_tex, uv, max(mip, 0.0) + 1.7).a);
		cover = mix(tex_sample.a, sheet, smoothstep(2.0, 3.4, mip));
	}
	ALPHA = cover;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	if (foliage_normals && !FRONT_FACING) {
		NORMAL = -NORMAL;   // undo the back-face flip: the clump shades as one soft mass
	}

	vec3 tint = mix(albedo.rgb, albedo_alt.rgb, colony_var);
	vec3 c = tint * tex_sample.rgb * clamp(COLOR.rgb, 0.0, 1.0) * brightness;
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.28;
	RIM = sheen;
	RIM_TINT = 0.45;
	BACKLIGHT = mix(c, c * vec3(0.20, 0.88, 0.72), 0.48) * translucency * 1.5;

	if (normal_scale > 0.01) {
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	float dist = length(wp - CAMERA_POSITION_WORLD);
	float depth_fade = exp(-max(-wp.y, 0.0) / 22.0) * (1.0 - smoothstep(-0.35, 0.1, wp.y));
	caus = caustic_at(wp.xz, TIME) * depth_fade * (1.0 - smoothstep(26.0, 52.0, dist)) * smoothstep(-0.2, 0.7, wn.y);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	vec3 caus_add = LIGHT_IS_DIRECTIONAL ? vec3(0.36, 0.90, 1.0) * caus * 0.14 * ndl * ATTENUATION * LIGHT_COLOR / (PI * 1.2) : vec3(0.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * boost + caus_add;
	float wrap_sss = clamp((dot(-NORMAL, LIGHT) + 0.55) / 1.55, 0.0, 1.0);
	float view_sss = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 2.4);
	float sss = wrap_sss * 0.65 + view_sss * 0.90;
	DIFFUSE_LIGHT += sss * ATTENUATION * LIGHT_COLOR * (BACKLIGHT / PI) * boost;
}
