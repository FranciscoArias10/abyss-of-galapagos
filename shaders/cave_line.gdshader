// The nylon line and the plastic arrows cave divers leave (scripts/cave_life.gd): matt,
// with a coating that sends the light of a torch back to whoever holds it.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/cave.gdshaderinc"

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float day = cave_day(wp);
	ALBEDO = COLOR.rgb * 0.8;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	vec3 v = wp - CAMERA_POSITION_WORLD;
	float away = length(v);
	float lit = smoothstep(0.80, 0.99, dot(v / max(away, 0.01), cave_torch.xyz)) * step(0.0001, cave_torch.w);
	EMISSION = COLOR.rgb * lit * 0.35 * exp(-away * 0.09);
	AO = mix(0.03, 1.0, day);
	AO_LIGHT_AFFECT = 0.0;
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, wp);
}
