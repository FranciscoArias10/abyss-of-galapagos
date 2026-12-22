// The dark of the cave nearest to the diver (scripts/caves.gd, sent by main.gd every
// frame). cave_light is a little 3D picture of the daylight that reaches each metre of
// its water (tools/blender/make_caves.py): whatever is in there takes its ambient light
// and its haze from it, the rock, what grows on it, what swims in it. Lamps light it as
// always, and the diver's own torch draws its beam in the water.
global uniform vec3 player_pos;
global uniform sampler3D cave_light : filter_linear, repeat_disable; // square root of the daylight
global uniform vec4 cave_a;      // a point of the world -> its place in cave_light: x,
global uniform vec4 cave_b;      // y
global uniform vec4 cave_c;      // and z
global uniform vec4 cave_k;      // x: 1 beside a cave, 0 with none near; y: 1 when it stands on the seabed (a ledge, a lava tube)
global uniform vec4 cave_sea;    // the water's own light (linear) and its haze per metre, as the environment has them
global uniform vec2 cave_eye;    // how deep in the dark the diver is; 1 when the sun casts no shadows (lowest quality)
global uniform vec4 cave_torch;  // where the diver's torch points and how bright its beam shows in the water

// How much of the light of the open sea reaches p: 1 out there, 0 deep in a cave.
float cave_day(vec3 p) {
	if (cave_k.x <= 0.0) {
		return 1.0;
	}
	vec4 h = vec4(p, 1.0);
	vec3 q = vec3(dot(cave_a, h), dot(cave_b, h), dot(cave_c, h));
	vec3 o = abs(q - 0.5);
	if (max(o.x, max(o.y, o.z)) > 0.5) {
		return 1.0;
	}
	float s = textureLod(cave_light, q, 0.0).r;
	return mix(1.0, s * sqrt(s), cave_k.x);     // a little more than there is: eyes get used to the dark
}

float cave_dark(vec3 p) {
	return 1.0 - cave_day(p);
}

// The torch of an eye used to the dark is set for the rock further on: what grows or hangs
// nearer keeps less of its colour, or it would burn. v: the fragment in view space.
vec3 cave_tame(vec3 col, vec3 v, float dark) {
	vec3 grey = vec3(dot(col, vec3(0.30, 0.59, 0.11)));
	return mix(col, mix(grey, col, 0.80) * clamp(0.34 + 0.05 * length(v), 0.38, 0.80), dark);
}

// The environment's fog (exponential) with the light the water really has between the
// eye and the fragment. v: the fragment in view space; eye: the camera, which in the
// little views of the menus has no sea in front of it; p: the fragment in the world.
vec4 cave_haze(vec3 v, vec3 eye, vec3 p) {
	float sea = step(distance(eye, player_pos), 4.0);
	float away = length(v);
	float a = 1.0 - exp(-away * cave_sea.a);
	vec3 shine = cave_sea.rgb;
	if (cave_k.x > 0.0) {
		shine *= (cave_day(mix(eye, p, 0.12)) + cave_day(mix(eye, p, 0.42)) + cave_day(mix(eye, p, 0.78))) / 3.0;
		if (cave_torch.w > 0.0) {
			float c = dot((p - eye) / max(away, 0.01), cave_torch.xyz);
			float beam = smoothstep(0.84, 1.0, c);
			shine += vec3(0.62, 0.82, 1.0) * cave_torch.w * beam * beam * (1.0 - exp(-away * 0.30)) / max(a, 0.03);
		}
	}
	return vec4(shine, sea * a);   // not "glow": some shaders have an instance uniform of that name
}
