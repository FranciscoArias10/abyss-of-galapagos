// Underwater sunbeams (scripts/god_rays.gd): one ribbon per shaft, turned
// about the shaft's axis to face the camera in the vertex shader, so a shaft
// never shows an edge or vanishes as the view turns. Soft round profile with
// fine moving streaks; fades in under the surface, out with depth (the water
// absorbs the light), where it meets the seabed or a rock (scene depth), near
// the camera and into the haze. Brighter looking toward the light (forward
// scattering), as real underwater sunbeams are.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 ray_dir = vec3(0.0, -1.0, 0.0);   // direction the light travels (down)
uniform vec3 sky_dir = vec3(0.0, -1.0, 0.0);   // the same for the beams in the caves (_sky_beams)
uniform float strength = 1.0;                  // day / underwater / habitat fade from main.gd
uniform float intensity = 0.55;
uniform float fog_density = 0.03;
uniform float soft_depth = 1.8;                // metres over which a shaft melts into the seabed
uniform vec4 color_top : source_color = vec4(0.80, 0.97, 1.0, 1.0);
uniform vec4 color_deep : source_color = vec4(0.32, 0.80, 0.94, 1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
#include "res://shaders/cave.gdshaderinc"

varying vec3 v_wp;
varying float v_len;
varying float v_power;
varying float v_seed;
varying float v_fine;    // 1 for the thin close-range layer
varying float v_sky;     // 1 for the beam that falls through the roof of a cave

void vertex() {
	// MODEL_MATRIX holds this shaft's instance transform: its top, just under the surface
	vec3 top = MODEL_MATRIX[3].xyz;
	v_sky = step(3.5, INSTANCE_CUSTOM.x);
	v_fine = step(1.5, INSTANCE_CUSTOM.x) - v_sky;
	v_seed = fract(INSTANCE_CUSTOM.x);
	float width = INSTANCE_CUSTOM.y;
	v_len = INSTANCE_CUSTOM.z;
	v_power = INSTANCE_CUSTOM.w;
	float v = UV.y;
	vec3 dir = mix(ray_dir, sky_dir, v_sky);
	vec3 c = top + dir * (v * v_len);
	// the waves overhead move the light about a little (more at the far end)
	float t = TIME * 0.31 + v_seed * 40.0;
	c.xz += vec2(sin(t), cos(t * 0.83)) * (mix(0.22, 0.06, v_sky) * v);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	// from outside, an opening shows the dark below it, not the light that goes down it
	v_power *= 1.0 - v_sky * 0.9 * smoothstep(-2.5, 3.0, cam.y - top.y);
	vec3 side = cross(dir, cam - c);
	float sl = length(side);
	side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
	float w = width * mix(mix(0.8, 0.95, v_sky), mix(1.35, 1.1, v_sky), v);      // shafts spread a little with depth
	VERTEX = c + side * ((UV.x - 0.5) * w);
	v_wp = VERTEX;
}

void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float along = UV.y * v_len;
	// soft round profile with a few fine streaks drifting inside
	float core = exp(-u * u * mix(2.6, 4.4, v_sky)) * (1.0 - u * u);
	float streaks = 0.72 + 0.28 * sin(u * 8.7 + v_seed * 31.0 + TIME * 0.37)
		* sin(u * 21.0 - v_seed * 17.0 - TIME * 0.23 + UV.y * 1.7);
	// light is uneven along a shaft too: brighter and dimmer stretches drifting down
	float pulses = 0.7 + 0.3 * sin(along * 0.42 - TIME * 0.55 + v_seed * 23.0);
	// fades in under the surface and out with depth and toward the end
	float fade_in = smoothstep(0.0, mix(3.5, 0.8, v_sky), along);
	float absorb = exp(-along / 20.0);
	float fade_end = 1.0 - smoothstep(mix(0.45, 0.55, v_sky), 1.0, UV.y);
	// melts into the seabed / rocks instead of cutting a hard line
	// (open water behind: the depth buffer still holds its clear value, which
	// does not unproject to a usable distance, so it counts as infinitely far)
	float raw = texture(depth_tex, SCREEN_UV).r;
	float frag_z = -VERTEX.z;
	float soft = 1.0;
	if (raw > 1e-6 && raw < 0.999999) {
		vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
		float scene_z = -sp.z / sp.w;
		soft = clamp((scene_z - frag_z) / soft_depth, 0.0, 1.0);
	}
	// no flat strip right at the camera; gone into the haze before the window rim
	float dist = length(v_wp - CAMERA_POSITION_WORLD);
	float near = smoothstep(0.5, 4.0, frag_z);
	float far = exp(-dist * fog_density * 1.15) * (1.0 - smoothstep(28.0, 38.0, dist))
		* (1.0 - v_fine * smoothstep(9.0, 13.5, dist));
	// forward scattering: much brighter looking toward the light
	vec3 vd = normalize(v_wp - CAMERA_POSITION_WORLD);
	float toward = clamp(dot(vd, -ray_dir) * 0.5 + 0.5, 0.0, 1.0);
	float phase = 0.7 + 0.8 * toward * toward * toward * toward;
	// slow shimmer as the waves above focus and spread the light
	float shimmer = 0.72 + 0.28 * sin(TIME * (0.45 + 0.5 * v_seed) + v_seed * 50.0);
	float a = core * streaks * pulses * fade_in * absorb * fade_end * soft * near * far * phase * shimmer;
	// no other light gets under the roof of a cave
	a *= 1.0 - (1.0 - v_sky) * min(cave_dark(v_wp) * 2.5, 1.0);
	ALBEDO = mix(color_top.rgb, color_deep.rgb, clamp(along / 22.0, 0.0, 1.0));
	ALPHA = clamp(a * v_power * intensity * strength, 0.0, 1.0);
}
