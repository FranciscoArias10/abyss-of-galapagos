// Marine plants / soft corals. Albedo = uniform * vertex colour.
// Sway grows with height; blades (UV.x = 0..1 along the blade) flutter.
// Thin tissue lets light through from behind (translucency).
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float sway = 0.4;
uniform float flutter = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength = 0.0;
uniform float roughness = 0.6;
uniform float translucency = 0.0;
uniform float sheen = 0.25;

global uniform vec3 player_pos;
global uniform vec3 water_current;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float ph = TIME * 1.1 + wp.x * 0.15 + wp.z * 0.1;
	VERTEX.x += (sin(ph + h * 0.3) * sway * h * 0.06);
	VERTEX.z += (cos(TIME * 0.8 + wp.z * 0.13 + h * 0.25) * sway * h * 0.04);
	VERTEX += NORMAL * sin(TIME * 3.2 + UV.x * 9.0 + h * 1.7 + wp.x) * flutter * UV.x * 0.05;
	// world-space push: lean with the current, part around the diver
	vec3 vw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 push = vec3(water_current.x, 0.0, water_current.z) * sway * min(h, 8.0) * 0.12;
	vec3 d = vw - player_pos;
	float dist = length(d);
	float near = 1.0 - smoothstep(0.5, 2.2, dist);
	push += normalize(d + vec3(0.0001)) * vec3(1.0, 0.3, 1.0) * near * 0.9 * sway * clamp(h * 0.6, 0.0, 1.0);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	vec3 c = albedo.rgb * COLOR.rgb;
	ALBEDO = c;
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	RIM = sheen;
	RIM_TINT = 0.5;
	BACKLIGHT = c * translucency;
	EMISSION = emission_color.rgb * emission_strength;
}
