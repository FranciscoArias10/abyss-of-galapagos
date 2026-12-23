// Sea surface, seen from above and from below.
// Geometry: Gerstner waves (waves.gdshaderinc, the same ones the diver floats
// on). Detail: normal / foam maps baked from Blender's ocean simulation
// (tools/blender/make_water.py), scrolled at two scales.
// Above: the floor seen through the water (refracted, absorbed with depth, so
// shallows are turquoise and deep water navy), sky reflection by Fresnel, a path
// of glints under the sun and the moon, foam on the shore and on wave crests.
// Below: Snell's window (the sky squeezed into a cone overhead) and total
// internal reflection outside it.
shader_type spatial;
render_mode cull_disabled, depth_draw_always, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/waves.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_map : hint_default_black, filter_linear_mipmap, repeat_enable;

uniform vec3 absorb = vec3(0.32, 0.065, 0.05);     // per metre of water (R, G, B)
uniform vec3 scatter_color : source_color = vec3(0.02, 0.16, 0.22);
uniform vec3 sky_horizon : source_color = vec3(0.72, 0.84, 0.93);
uniform vec3 sky_zenith : source_color = vec3(0.30, 0.55, 0.86);
uniform vec3 underwater_color : source_color = vec3(0.03, 0.25, 0.32);
uniform vec3 sun_dir = vec3(0.3, 0.88, 0.36);       // towards the sun
uniform float wave_time = 0.0;   // driven from scripts (matches Water.time())
uniform bool far_plane = false;  // flat horizon sea around the moving wave patch
uniform float patch_radius = 330.0;
// the animals at the surface, each a line with its thickness round it (m; 0: no more of them)
uniform vec4 afloat_from[16];
uniform vec3 afloat_to[16];
global uniform vec3 player_pos;

varying vec3 wp;
varying float crest;
varying float rim;
varying float gloss;      // how sharp the glints are (Blinn-Phong); 0: none, seen from below
varying vec3 ripple;      // the normal with the smallest waves, which only the glints show (view space)

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// the patch follows the diver: waves die out at its rim to meet the flat far sea
	rim = far_plane ? 0.0 : 1.0 - smoothstep(patch_radius * 0.75, patch_radius, length(VERTEX.xz));
	vec3 n;
	vec3 d = gerstner(w.xz, wave_time, rim, n);
	VERTEX += d;     // the patch is never rotated or scaled
	NORMAL = n;
	wp = w + d;
	crest = d.y;
}

vec3 sky(vec3 dir) {
	return mix(sky_horizon, sky_zenith, sqrt(clamp(dir.y, 0.0, 1.0)));
}

void fragment() {
	if (far_plane && length(wp.xz - player_pos.xz) < patch_radius - 6.0) {
		discard;
	}
	float dist = length(wp - CAMERA_POSITION_WORLD);
	// geometric normal (upward, world space; Godot flips NORMAL on back faces)
	vec3 n_geo = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz * (FRONT_FACING ? 1.0 : -1.0);
	// detail: two scrolling samples of the baked ocean, fading with distance
	float detail = 1.0 - smoothstep(40.0, 260.0, dist);
	vec2 uv1 = wp.xz / 9.0 + vec2(0.021, 0.013) * wave_time;
	vec2 uv2 = (mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * wp.xz) / 23.0 - vec2(0.008, 0.017) * wave_time;
	vec3 t1 = texture(normal_map, uv1).xyz * 2.0 - 1.0;
	vec3 t2 = texture(normal_map, uv2).xyz * 2.0 - 1.0;
	vec2 slope = (t1.xy / max(t1.z, 0.2) * 0.55 + t2.xy / max(t2.z, 0.2) * 0.45) * 0.3 * detail;
	vec3 n = normalize(normalize(n_geo) + vec3(slope.x, 0.0, slope.y));
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - wp);   // towards the eye

	if (FRONT_FACING) {
		// ---------- from above
		float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
		float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
		float surf_d = -VERTEX.z;
		// water behind this pixel: view-space distance from the surface to the floor
		float raw = texture(depth_tex, SCREEN_UV).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
		float floor_d = -vp.z / vp.w;
		float thick = max(floor_d - surf_d, 0.0);
		// refraction: bend the view by the slope, never pick up things in front
		vec2 off = n.xz * 0.05 * clamp(thick / 2.0, 0.0, 1.0) / max(1.0, surf_d * 0.05);
		vec2 ruv = clamp(SCREEN_UV + off, vec2(0.001), vec2(0.999));
		float raw2 = texture(depth_tex, ruv).r;
		vec4 vp2 = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, raw2, 1.0);
		float floor2 = -vp2.z / vp2.w;
		if (floor2 < surf_d) {
			ruv = SCREEN_UV;
			floor2 = floor_d;
		}
		float path = max(floor2 - surf_d, 0.0);
		vec3 behind = textureLod(screen_tex, ruv, 0.0).rgb;
		vec3 trans = exp(-absorb * path);
		vec3 water = behind * trans + scatter_color * (1.0 - trans.g);
		water = mix(water, scatter_color, 1.0 - exp(-path * 0.045));
		vec3 col = mix(water, sky(reflect(-view_dir, n)), fres);
		// foam: lace on the shoreline (thin water), patches on the sharpest crests
		float vthick = thick * clamp(abs(view_dir.y), 0.15, 1.0);
		vec4 fm = texture(foam_map, wp.xz / 6.0 + vec2(0.01, 0.02) * wave_time);
		vec4 fm2 = texture(foam_map, wp.xz / 13.0 - vec2(0.015, 0.006) * wave_time);
		// (not right under the camera: that thin water is over the diver's own hands)
		float reach = 1.1;
		if (vthick < reach) {
			// an animal that floats there is no beach: a thread of foam where it touches the surface
			vec3 bed = CAMERA_POSITION_WORLD + (wp - CAMERA_POSITION_WORLD) * (floor_d / surf_d);
			for (int i = 0; i < 16 && afloat_from[i].w > 0.0; i++) {
				vec3 to = afloat_to[i] - afloat_from[i].xyz;
				vec3 off = bed - afloat_from[i].xyz;
				if (length(off - to * clamp(dot(off, to) / dot(to, to), 0.0, 1.0)) < afloat_from[i].w) {
					reach = 0.05;
					break;
				}
			}
		}
		float shore = (1.0 - smoothstep(0.0, reach, vthick)) * smoothstep(2.5, 5.0, dist);
		float surge = 0.6 + 0.4 * sin(wave_time * 1.3 + wp.x * 0.15 + wp.z * 0.11);
		float lace = fm.g * 0.7 + fm2.g * 0.5;
		float shore_foam = smoothstep(1.0 - shore * surge, 1.0 - shore * surge + 0.25, lace) * shore;
		float crest_foam = smoothstep(0.55, 0.9, fm2.r * 0.6 + fm.r * 0.4) * smoothstep(0.3, 0.5, crest) * rim;
		float foam = clamp(max(shore_foam * 1.2, crest_foam), 0.0, 1.0) * detail;
		ALBEDO = vec3(0.80) * foam;
		// far off, a pixel holds many small waves, and the glints spread into a band
		gloss = mix(mix(520.0, 45.0, smoothstep(15.0, 300.0, dist)), 6.0, foam);
		vec3 t3 = texture(normal_map, wp.xz / 2.3 + vec2(0.05, -0.03) * wave_time).xyz * 2.0 - 1.0;
		vec3 t4 = texture(normal_map, wp.zx / 1.1 - vec2(0.04, 0.06) * wave_time).xyz * 2.0 - 1.0;
		vec2 small = (t3.xy / max(t3.z, 0.2) + t4.xy / max(t4.z, 0.2)) * 0.24 * (1.0 - smoothstep(12.0, 90.0, dist));
		ripple = (VIEW_MATRIX * vec4(normalize(n + vec3(small.x, 0.0, small.y)), 0.0)).xyz;
		EMISSION = col * (1.0 - foam);
		ROUGHNESS = mix(0.04, 0.85, foam);
		SPECULAR = mix(0.5, 0.2, foam);
		NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
		// a soft edge where the water meets the sand
		ALPHA = smoothstep(0.0, 0.1, vthick);
	} else {
		// ---------- from below: the ray from the eye goes up through the surface
		vec3 ray = -view_dir;
		float c = clamp(dot(n, ray), 0.0, 1.0);
		// Snell's window: rays within ~48.6 deg of the normal leave the water
		float window = smoothstep(0.58, 0.72, c);
		vec3 out_ray = refract(ray, -n, 1.333);
		// less light gets out near the window's rim (Fresnel), and the sky is
		// seen through the water between the eye and the surface
		vec3 sky_in = sky(vec3(out_ray.x, abs(out_ray.y), out_ray.z)) * mix(0.35, 0.95, smoothstep(0.62, 0.9, c));
		float glare = pow(clamp(dot(normalize(out_ray + vec3(0.0, 1e-4, 0.0)), normalize(sun_dir)), 0.0, 1.0), 600.0) * 4.0;
		vec3 tir = underwater_color * 0.7;     // total internal reflection: the sea below
		vec3 col = mix(tir, sky_in + glare, window);
		vec3 trans = exp(-absorb * 0.6 * dist);
		col = col * trans + underwater_color * (1.0 - trans.g);
		ALBEDO = vec3(0.0);
		EMISSION = col;
		ROUGHNESS = 0.3;
		SPECULAR = 0.0;
		gloss = 0.0;
		NORMAL = (VIEW_MATRIX * vec4(-n, 0.0)).xyz;
		ALPHA = 1.0;
	}
}

// The light as a mirror of water that is never quite still gives it back: a glint is
// bright, but no pixel of it shines more than a little over what lights it (the engine's
// own highlight on so smooth a surface is thousands of times brighter, and the glow made
// white balls of the moon's reflection).
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * ndl;
	if (gloss > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
		float lobe = (gloss + 8.0) / 8.0 * pow(clamp(dot(ripple, h), 0.0, 1.0), gloss);
		SPECULAR_LIGHT += LIGHT_COLOR / PI * ATTENUATION * min(lobe * fres * smoothstep(0.0, 0.05, ndl), 1.8);
	}
}
