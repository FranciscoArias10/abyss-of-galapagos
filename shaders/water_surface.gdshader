// Sea surface seen from above and (mostly) from below. Same waves as
// scripts/water.gd so the diver bobs with what is drawn.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.05, 0.32, 0.4, 1.0);
uniform vec4 sky_color : source_color = vec4(0.7, 0.9, 1.0, 1.0);
uniform float wave_time = 0.0;   // driven from scripts (matches Water.time())
uniform bool far_plane = false;  // flat horizon sea around the moving wave patch
global uniform vec3 player_pos;

varying vec3 wp;

float wave(vec2 p, vec2 d, float L, float A, float S) {
	float k = 6.2831853 / L;
	return A * sin(dot(d, p) * k - wave_time * S * k);
}
float dwave(vec2 p, vec2 d, float L, float A, float S, out vec2 grad) {
	float k = 6.2831853 / L;
	float c = cos(dot(d, p) * k - wave_time * S * k);
	grad = d * A * k * c;
	return 0.0;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = w.xz;
	float h = wave(p, vec2(0.8, 0.6), 22.0, 0.22, 5.2) + wave(p, vec2(-0.3, 0.95), 11.0, 0.11, 3.6)
		+ wave(p, vec2(0.95, -0.3), 6.5, 0.05, 2.8);
	// the patch follows the diver: waves die out at its rim to meet the flat far sea
	float rim = far_plane ? 0.0 : 1.0 - smoothstep(250.0, 330.0, max(abs(VERTEX.x), abs(VERTEX.z)));
	h *= rim;
	VERTEX.y += h;
	vec2 g1; vec2 g2; vec2 g3;
	dwave(p, vec2(0.8, 0.6), 22.0, 0.22, 5.2, g1);
	dwave(p, vec2(-0.3, 0.95), 11.0, 0.11, 3.6, g2);
	dwave(p, vec2(0.95, -0.3), 6.5, 0.05, 2.8, g3);
	vec2 g = (g1 + g2 + g3) * rim;
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
	wp = w + vec3(0.0, h, 0.0);
}

void fragment() {
	if (far_plane) {
		vec2 dd = abs(wp.xz - player_pos.xz);
		if (max(dd.x, dd.y) < 348.0) { discard; }
	}
	// small ripples
	// non-axis-aligned ripple directions (no visible grid), fading with distance
	vec2 p = wp.xz;
	float t = wave_time;
	vec2 r = vec2(0.0);
	r += vec2(0.83, 0.55) * cos(dot(p, vec2(0.83, 0.55)) * 1.9 + t * 2.1);
	r += vec2(-0.37, 0.93) * cos(dot(p, vec2(-0.37, 0.93)) * 2.7 - t * 1.7);
	r += vec2(0.97, -0.24) * cos(dot(p, vec2(0.97, -0.24)) * 3.4 + t * 2.6);
	r += vec2(-0.71, -0.7) * cos(dot(p, vec2(-0.71, -0.7)) * 1.3 + t * 1.3);
	float fade = 1.0 - smoothstep(15.0, 60.0, length(wp - CAMERA_POSITION_WORLD));
	r *= 0.035 * fade;
	vec3 n = normalize(NORMAL + (VIEW_MATRIX * vec4(r.x, 0.0, r.y, 0.0)).xyz);
	NORMAL = FRONT_FACING ? n : -n;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	if (FRONT_FACING) {
		ALBEDO = mix(deep_color.rgb, sky_color.rgb, fres * 0.6);
		ALPHA = 0.72 + fres * 0.25;
		ROUGHNESS = 0.04;
		EMISSION = deep_color.rgb * 0.25;
	} else {
		// from below: bright Snell's window overhead, mirror-like teal at grazing angles
		float window = smoothstep(0.55, 0.85, abs(dot(NORMAL, VIEW)));
		ALBEDO = vec3(0.0);
		EMISSION = mix(deep_color.rgb * 0.6, sky_color.rgb * 1.4, window);
		ALPHA = mix(0.95, 0.55, window);
		ROUGHNESS = 0.1;
	}
}
