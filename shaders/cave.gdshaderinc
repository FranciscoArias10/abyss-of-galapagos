// The dark inside the sea cave nearest to the diver (scripts/formations.gd, sent
// by main.gd every frame): up to four vaults, open below. The daylight that fills
// the water does not get in: under them the ambient light goes, and the haze
// stops glowing once the diver is in there too. Lamps and the sun through a
// skylight light as always.
global uniform vec3 player_pos;
global uniform vec4 cave_a;      // centre of a vault, its radius (m)
global uniform vec4 cave_b;
global uniform vec4 cave_c;
global uniform vec4 cave_d;
global uniform vec4 cave_k;      // how dark each of them is; 0 0 0 0 = no cave near
global uniform vec4 cave_sea;    // the water's own light (linear) and its haze per metre, as the environment has them
global uniform vec2 cave_eye;    // how deep in the dark the diver is; 1 when the sun casts no shadows (lowest quality)

float cave_vault(vec3 p, vec4 v) {
	vec3 q = p - v.xyz;
	q.y = max(q.y, 0.0) * 1.3;
	return 1.0 - smoothstep(v.w - 1.0, v.w + 1.6, length(q));
}

// 0 in open water .. 1 deep in the cave (Formations.shade_in)
float cave_dark(vec3 p) {
	if (cave_k.x <= 0.0) {
		return 0.0;
	}
	return 1.0 - (1.0 - cave_k.x * cave_vault(p, cave_a)) * (1.0 - cave_k.y * cave_vault(p, cave_b))
			* (1.0 - cave_k.z * cave_vault(p, cave_c)) * (1.0 - cave_k.w * cave_vault(p, cave_d));
}

// The environment's fog (exponential), without its glow between a diver in the
// cave and what is in there with him. v: the fragment in view space; eye: the
// camera, which in the little views of the menus has no sea in front of it.
vec4 cave_haze(vec3 v, vec3 eye, float dark) {
	float sea = step(distance(eye, player_pos), 4.0);
	return vec4(cave_sea.rgb * (1.0 - 0.93 * dark * cave_eye.x), sea * (1.0 - exp(-length(v) * cave_sea.a)));
}
