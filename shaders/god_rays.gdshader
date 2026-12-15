// Lightweight shallow-water sunbeams (volumetric Fresnel God Rays).
// Uses open tapered cone/shaft geometry in a single MultiMeshInstance3D draw call
// with smooth 360-degree Fresnel edge falloff, silky surface fade (zero horizontal
// water-plane seam), animated caustic-curtain streaks, and proper additive blending.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec4 ray_color_top : source_color = vec4(0.70, 0.97, 1.0, 1.0);
uniform vec4 ray_color_deep : source_color = vec4(0.08, 0.64, 0.84, 1.0);
uniform float brightness = 1.08;
uniform float intensity = 0.24;

varying float v_seed;
varying vec3 v_world_pos;

void vertex() {
	v_seed = INSTANCE_CUSTOM.x;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Silky-soft silhouette from every 360-degree viewing angle
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(ndv, 1.85);

	// Dual surface-fade (UV + world Y) eliminates any hard cutoff at the wave surface
	float top_fade = smoothstep(0.0, 0.30, UV.y) * smoothstep(-0.35, -4.4, v_world_pos.y);
	float bot_fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.55);

	// Animated rippling caustic-curtain streaks inside each shaft
	float bands = 0.54
		+ 0.28 * sin(UV.x * 18.84955 + TIME * 0.85 + v_seed * 6.2831)
		+ 0.18 * sin(UV.x * 31.41593 - TIME * 1.30 + v_seed * 11.7 + UV.y * 2.4);
	float pulse = 0.84 + 0.16 * sin(TIME * 0.65 + v_seed * 17.3);

	// Smooth camera near/far fade so shafts never clip in your face or pop at distance
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(3.0, 7.5, dist);
	float far_fade = 1.0 - smoothstep(24.0, 44.0, dist);

	// blend_add multiplies ALBEDO * ALPHA in hardware — never premultiply ALBEDO by alpha!
	vec3 col = mix(ray_color_top.rgb, ray_color_deep.rgb, pow(UV.y, 0.70));
	ALBEDO = col * brightness;
	ALPHA = clamp(fresnel * top_fade * bot_fade * bands * pulse * near_fade * far_fade * intensity, 0.0, 0.45);
}
