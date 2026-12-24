// The skin and the swimming of the painted animals (assets/fauna, tools/blender/make_fauna.py):
// fauna.gdshader for most of the real ones, eel.gdshader (#define JAW, SPINE) for the morays,
// which have a jaw to open and a body that lies along a line, shell.gdshader (#define LEGS)
// for lobsters and crabs, whose feet stand where they are set down, octopus.gdshader (#define
// ARMS), all of it soft and of a colour that changes, manta.gdshader (#define JAW, LOBES), whose
// "horns" unroll when it feeds (the devil rays wear it too), disc.gdshader (#define DISC) for the
// stingrays, that swim with their rim and lie in the sand, penguin.gdshader (#define JAW, BIRD),
// that stands up on land,
// porcupine.gdshader (#define QUILLS), whose spines stand up as it fills itself with water,
// sunfish.gdshader (#define SCULL), that swims with the two paddles of its back and its belly,
// sailfish.gdshader (#define SAIL), whose sail folds away and whose bars light up when it hunts,
// wraith.gdshader (#define JAW, WRAITH) for the Vent Wraith, with a jaw and lights of its own.
// Three textures: albedo (alpha: what is cut away at the edges of the fins), normal, and look
// (R how much light goes through: fins; G roughness; B silver, the mirror of a fish's flank).
// The head points down -Z (z_head) and the body bends in a wave that grows toward the tail;
// rays beat their wings instead (flap). UV2 says how each vertex moves of its own accord, by
// part = 1 - UV2.y (glTF counts the second coordinate from the other end):
//   0..1  a fin: it ripples by UV2.x, with that phase
//   1, 2  a fore or a hind limb that turns about limb_fore / limb_hind; UV2.x: how much of
//         the turn the vertex takes (0 at the body, 1 out in the limb; an iguana's goes on to
//         2 beyond the elbow, where its limbs fold)
//   3, 4  a head with a jaw: it turns about the joint of the jaw, UV2.x: how much (1 the
//         lower jaw, below 0 the skull, thrown back); 4 the stalk of the Wraith's lure
//   5..6  leg (part - 5) * 16 of a lobster or a crab, UV2.x 1 beyond the knee; 6 a claw, 7 an
//         antenna (UV2.x -1 its stem, 0..1 along its whip), 8 the tail of a lobster (0..1)
//   9..10 a lobe at the mouth of the manta: across it from its upper edge, UV2.x along it
//   (of a penguin, 8 is its tail, UV2.x: how much it bends; of a porcupinefish, 3 is a spine,
//   UV2.x: metres from its root, NORMAL that of the skin it stands on; of a scorpionfish, 0.55 to
//   0.93 is its fin of spines, from the first to the last, see crest; of a sailfish, 3 to 3.9 is
//   its sail, see sail; of a sunfish, 2 are its two paddles, UV2.x: how far out in them; of a
//   stingray, 0 is its disc, UV2.x: how much of its wave a point takes, and 2 its tail)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D look_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float normal_scale = 1.0;
uniform float brightness = 1.0;
uniform float wet = 0.5;               // how much the skin shines
uniform float caustic_strength = 1.5;
uniform float cut = 0.45;

uniform float z_head = -0.2;
uniform float body_length = 0.4;
uniform float wave_len = 0.5;
uniform float amp = 0.02;
uniform float still = 0.06;            // how much of the wave the head keeps
uniform float stiff = 2.0;             // how far back the wave stays: 2 most fish, 3 a tuna, that swims with its tail alone
uniform float upright = 0.0;           // 1: the body bends up and down (sea lions), not sideways
uniform float time_freq = 0.0;         // >0: animate from TIME (multimesh fish)
uniform float roam = 0.0;              // 1: a resident fish (WorldDecor), see vertex()
uniform float nocturnal = 0.0;         // 1: it is out at night and rests by day, not the other way round
uniform float flap = 0.0;              // >0: ray wing beat amplitude (m at the tip)
uniform float wing_span = 1.0;
uniform float wing_lift = 0.0;          // how much higher than low its wings beat, next to the stroke
uniform float flutter = 0.006;         // how far the edges of the fins ripple (m)
uniform float flutter_speed = 7.0;
uniform vec3 limb_fore = vec3(0.0);    // the right shoulder and hip; the left ones mirror them
uniform vec3 limb_hind = vec3(0.0);
uniform vec4 beat_fore = vec4(0.0);    // up and down, back and forth, twist (radians) and lag along the limb
uniform vec4 beat_hind = vec4(0.0);
uniform float gait = 0.0;              // 1: the limbs step by turns, as on the ground, and not together
uniform vec3 joint_fore = vec3(0.0);   // the right elbow and knee...
uniform vec3 joint_hind = vec3(0.0);
uniform vec3 tuck_fore_a = vec3(0.0);  // ...and how the limb turns above it and beyond it to lie along
uniform vec3 tuck_fore_b = vec3(0.0);  // the body (axis x radians, see fold)
uniform vec3 tuck_hind_a = vec3(0.0);
uniform vec3 tuck_hind_b = vec3(0.0);
uniform vec2 neck = vec2(0.0);         // a head that turns (see nod): z where its neck begins, how long it is
uniform float hip = 0.0;               // >0: z where a tail begins that trails on the ground (see tail)
// a scorpionfish's fin of spines, which stands up with fold: how long the longest is (m), how far
// back the first lies, how much farther the last, and by how much they rise (radians)
uniform vec4 crest = vec4(0.0);

global uniform sampler2D caustics_tex : filter_linear_mipmap, repeat_enable;
global uniform vec3 fish_clock;        // seconds of the fish of the day, of those of the night, how dark it is
#include "res://shaders/cave.gdshaderinc"

instance uniform float swim_phase = 0.0;
instance uniform float swim_amount = 1.0;
instance uniform float turn = 0.0;
instance uniform vec3 dye = vec3(1.0);     // no two seahorses have the same colour
// the whole body bent like a bow, head and tail alike: to its right and up, radians from snout to tail
instance uniform vec2 curl = vec2(0.0);
instance uniform float stride = 1.0;   // how much its limbs beat, next to the rest of it
instance uniform float fold = 0.0;     // 1: its limbs lie along the body, to swim (or a scorpionfish bristles)
instance uniform float dry = 0.0;         // out of the water: dull and darker
instance uniform vec2 nod = vec2(0.0); // the head turned up and to its left, radians
instance uniform vec2 tail = vec2(0.0);   // the end of the tail swung to its right and up (m)
instance uniform float puffed = 0.0;      // 1: a puffer that has filled itself with water
#ifdef JAW
uniform vec3 jaw_hinge = vec3(0.0, -0.34, -0.60);
uniform float jaw_max = 0.62;          // radians
uniform float skull = -0.30;           // the share of the skull in the turn
instance uniform float jaw_open = 0.0;
#endif
#ifdef LOBES
uniform vec3 lobe_root = vec3(0.4, 0.02, -0.78);       // the upper edge of the right one, where it begins
uniform float lobe_long = 0.585;
instance uniform float unroll = 0.0;   // 0: rolled up, to swim; 1: let down, to feed
#endif
#ifdef BIRD
// A penguin lies along the water with its feet behind it, or stands on them with its body
// upright and its head level (scripts/penguin.gd)
uniform vec4 neck_line = vec4(-0.072, 0.066, 0.0, 0.40);   // z where its neck begins, how long it is, how high its middle lies, how far it stretches
uniform vec3 tail_root = vec3(0.0);
uniform vec3 leg_down = vec3(0.0, -0.004, 0.015);          // how far its legs come out of the feathers to stand
instance uniform float stand = 0.0;    // how far its feet are turned down and forward (radians); 0: they trail behind it
instance uniform vec4 steps = vec4(0.0);   // the right foot and the left one, forward and up from where they stand (m)
instance uniform vec2 crane = vec2(0.0);   // its neck raised from the line of the body (radians), and stretched out (0..1)
#endif
#ifdef SCULL
uniform vec4 scull = vec4(0.612, -0.560, 0.88, 0.62);   // how high and how low its paddles turn, how long each is (m), and how far they swing (radians)
uniform vec2 scull_line = vec2(0.37, 0.18);             // z of the middle of their feet, and how far behind that the tips are
#endif
#ifdef SAIL
// Straight rays that turn about their feet to lie along its back
uniform vec4 sail = vec4(0.519, 0.42, 0.62, 1.5708);    // how long the longest is (m), how far back the first leans, how much farther the last, and all of them when it is folded (radians)
uniform vec3 ridge = vec3(-0.264, 0.070, 1.616);        // the line of its back: from this z on it falls by y * (z - x) ^ z
instance uniform float ablaze = 0.0;   // 1: its bars and its dots light up pale blue, as when it hunts
#endif
#ifdef DISC
// A stingray: a wave runs back along the rim of its disc, that lies flat when it rests; its tail
// (parts from 2 on) bends all along as `tail` says, in radians; and the sand it throws over itself
// stays on its back, where the skin holds on to it (the blue of its look map)
uniform vec4 disc = vec4(0.10, 7.0, 0.0, 0.5);          // how high the wave is (m), how fast it turns along the disc (radians/m), z of its middle, its radius (m)
uniform vec3 whip = vec3(0.0, 0.4, 1.3);                // where its tail begins (y and z), how long it is
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;      // as in seafloor.gdshader
uniform sampler2D macro : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform sampler2D grit_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float sunk = 0.0;     // how much of its back the sand covers
instance uniform vec3 dust = vec3(0.2, 0.17, 0.11);     // the colour of that sand (linear)
instance uniform float hump = 0.0;     // its middle raised off the ground, the rim still on it (m)
#endif
#ifdef SPINE
// The body lies along a line of points at even distances from the snout to the tip of the tail,
// in the space of the node, with the way its back points at each, as long as there is daylight
// where it lies: 1 out in the open, next to nothing down in its hole (scripts/moray.gd)
const int KNOTS = 24;
uniform float lying = 0.0;             // 0: straight, as it was modelled
uniform float grown = 1.0;             // its size, next to the model
uniform vec3 spine_at[24];
uniform vec3 spine_up[24];
varying float day;
#endif
#ifdef LEGS
// Every leg bends at its knee so that its foot stands where scripts/crawler.gd has set it down.
// All of it in the space of the model: <id>_rig.json, by tools/blender/fauna_crab.py
uniform vec3 hip_at[10];
uniform vec3 knee_at[10];
uniform vec3 foot_rest[10];            // as it was modelled...
uniform vec3 foot_at[10];              // ...and now
uniform vec3 horn_root = vec3(0.0);    // the right antenna, and where its whip begins
uniform vec3 whip_root = vec3(0.0);
uniform vec3 claw_root = vec3(0.0);    // the right claw
uniform vec3 tail_root = vec3(0.0);
uniform float tail_long = 1.0;
instance uniform vec4 horns = vec4(0.0);   // the right antenna up and outwards, then the left one (radians)
instance uniform vec4 claws = vec4(0.0);   // the same of its claws
instance uniform float flex = 0.0;         // the tail curled under the body (radians)
#endif
#ifdef ARMS
// Eight arms and a body, each along a line of points that scripts/octopus_body.gd draws, in the
// space of the node, with the way its back points at each of them, as long as there is daylight
// there. tools/blender/fauna_octopus.py explains UV2 (10 + i an arm, 20 + i + w the web beyond
// it, 30 the body, 31 and 32 what does not bend, 33 + h papillae) and the maps
uniform vec3 line_at[136];             // 16 of each arm, then 8 of the body
uniform vec3 line_up[136];
uniform float grown = 1.0;
uniform float breath = 0.0;            // how much fuller its mantle is
uniform float eye_roll = 0.0;          // turns its eyes so that the pupils stay level (radians)
uniform float rough_skin = 0.0;        // 0: smooth, 1: every papilla up
uniform vec3 net_tone = vec3(0.050, 0.015, 0.009);      // its colours now: of the dark net...
uniform vec3 patch_tone = vec3(0.57, 0.48, 0.35);       // ...and of the pale patches in it
uniform float spread = 0.22;           // how far the net grows over the patches (0..1)
uniform float cloud = 0.0;             // bands of dark that run over it
const vec3 EYE_AT = vec3(0.0196, 0.0102, 0.0);
const vec3 EYE_LOOK = vec3(0.9426, 0.3205, 0.0943);
varying float day;
#endif
#ifdef WRAITH
instance uniform float glow = 1.0;
instance uniform vec4 glow_color : source_color = vec4(0.25, 0.9, 1.0, 1.0);
#endif

varying vec3 wp;
varying float thin;
varying float caus;
varying float lit_sea;                 // 1: broad day in open water, 0: night, the deep or a cave

float caustic_at(vec2 p, float t) {
	float a = texture(caustics_tex, p / 6.2 + vec2(0.036, 0.020) * t).r;
	float b = texture(caustics_tex, (mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * p) / 8.2 - vec2(0.022, 0.031) * t).r;
	float web = min(a, b) * 2.4 + a * b * 1.9;
	return pow(clamp(web, 0.0, 2.5), 1.42);
}

// The round of a resident fish: an oval that breathes, never quite the same.
vec3 roam_path(float a, float r, float bob, float seed) {
	float e = r * (1.0 + 0.24 * sin(a * 2.0 + seed * 19.0) + 0.12 * sin(TIME * 0.13 + seed * 31.0));
	return vec3(cos(a) * e, bob * sin(a * 1.5 + seed * 23.0 + TIME * 0.21), sin(a) * e * 0.8);
}

mat3 about(vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	float k = 1.0 - c;
	return mat3(vec3(c + axis.x * axis.x * k, axis.y * axis.x * k + axis.z * s, axis.z * axis.x * k - axis.y * s),
		vec3(axis.x * axis.y * k - axis.z * s, c + axis.y * axis.y * k, axis.z * axis.y * k + axis.x * s),
		vec3(axis.x * axis.z * k + axis.y * s, axis.y * axis.z * k - axis.x * s, c + axis.z * axis.z * k));
}

// The turn v (axis x radians) of a right limb, or of a left one (side -1) as in a mirror.
mat3 turned(vec3 v, float side) {
	float a = length(v);
	return about(a > 0.0001 ? v / a * vec3(1.0, side, side) : vec3(1.0, 0.0, 0.0), a);
}

#ifdef BIRD
// How much of the turn of its neck (raised) and of its head (up, sideways) there is at q, 0 where
// the neck begins and 1 where the skull does.
mat3 on_neck(float q, float raised_, vec2 head) {
	return about(vec3(1.0, 0.0, 0.0), raised_ * smoothstep(0.0, 0.62, q) + head.x * smoothstep(0.34, 1.0, q))
		* about(vec3(0.0, 1.0, 0.0), head.y * smoothstep(0.22, 1.0, q));
}
#endif

#ifdef LEGS
// The shortest turn that takes a to b.
mat3 swing(vec3 a, vec3 b) {
	a = normalize(a);
	b = normalize(b);
	vec3 c = cross(a, b);
	float s = length(c);
	return s < 0.0001 ? mat3(1.0) : about(c / s, atan(s, dot(a, b)));
}

// Turns a point of a pair of limbs about its root: way.x up, way.y outwards.
mat3 raised(vec2 way, float side) {
	return about(vec3(0.0, 1.0, 0.0), -side * way.y) * about(vec3(1.0, 0.0, 0.0), way.x);
}
#endif

#ifdef ARMS
// Where a line of points, from `first` to `last`, is k points along it: its axes there (its
// right, its back, onwards) and how much daylight there is.
vec3 on_line(int first, int last, float k, out mat3 axes, out float light) {
	float n = float(last - first);
	k = clamp(k, 0.0, n);
	int i = first + int(min(floor(k), n - 1.0));
	float f = k - float(i - first);
	vec3 a = line_at[max(i - 1, first)], b = line_at[i], c = line_at[i + 1], d = line_at[min(i + 2, last)];
	vec3 m = i == first ? c - b : 0.5 * (c - a);
	vec3 q = i + 1 == last ? c - b : 0.5 * (d - b);
	float g = f * f;
	vec3 on = normalize(b * (6.0 * g - 6.0 * f) + m * (1.0 - 4.0 * f + 3.0 * g) + c * (6.0 * f - 6.0 * g) + q * (3.0 * g - 2.0 * f));
	vec3 up = mix(line_up[i], line_up[i + 1], f);
	light = length(up);
	vec3 side = normalize(cross(on, up));
	axes = mat3(side, cross(side, on), on);
	return b * (1.0 - 3.0 * g + 2.0 * g * f) + m * (f - 2.0 * g + g * f) + c * (3.0 * g - 2.0 * g * f) + q * (g * f - g);
}
#endif

void vertex() {
#ifdef ARMS
	float part = 1.0 - UV2.y;
	vec3 T = TANGENT;
	mat3 r;
	float sun = 1.0;
	if (part < 20.0) {
		int i = int(part - 9.5) * 16;
		vec3 at = on_line(i, i + 15, UV2.x * 15.0, r, sun);
		VERTEX.xy += NORMAL.xy * rough_skin * 0.0011 * (1.0 - UV2.x) * textureLod(look_tex, UV, 2.0).b;
		VERTEX = at + r * vec3(VERTEX.xy, 0.0) * grown;
		NORMAL = r * (NORMAL * vec3(1.0, 1.0, -1.0));
		T = r * (T * vec3(1.0, 1.0, -1.0));
	} else if (part < 29.0) {
		// a sheet from the flank of one arm to that of the next, that sags between them
		float w = part - 20.0;
		int i = int(w + 0.005);
		w = clamp((w - float(i)) / 0.96, 0.0, 1.0);
		int j = (i + 1) % 8;
		mat3 s;
		float other;
		vec3 a = on_line(i * 16, i * 16 + 15, UV2.x * 15.0, r, sun);
		vec3 b = on_line(j * 16, j * 16 + 15, UV2.x * 15.0, s, other);
		a += (r[0] * VERTEX.x + r[1] * VERTEX.y) * grown;
		b += (s[1] * VERTEX.y - s[0] * VERTEX.x) * grown;
		vec3 up = normalize(mix(r[1], s[1], w));
		vec3 on = normalize(mix(r[2], s[2], w));
		vec3 across = b - a;
		vec3 n = cross(across, on);
		n = normalize((dot(n, up) < 0.0 ? -n : n) + up * 0.004);
		sun = mix(sun, other, w);
		VERTEX = mix(a, b, w) - up * VERTEX.z * grown;
		NORMAL = normalize(n * NORMAL.y + normalize(across) * NORMAL.x);
		T = on;
	} else {
		vec3 at = on_line(128, 135, UV2.x * 7.0, r, sun);
		if (part > 31.5 && part < 32.5) {
			vec3 side = vec3(VERTEX.x < 0.0 ? -1.0 : 1.0, 1.0, 1.0);
			mat3 q = about(EYE_LOOK * side, eye_roll * side.x);
			VERTEX = EYE_AT * side + q * (VERTEX - EYE_AT * side);
			NORMAL = q * NORMAL;
			T = q * T;
		}
		bool bends = part < 30.5 || part > 32.5;
		if (bends) {
			VERTEX.xy *= 1.0 + breath * smoothstep(0.32, 0.60, UV2.x) * (1.0 - smoothstep(0.90, 1.0, UV2.x));
			float high = part > 32.5 ? (part - 33.0) / 0.9 * 0.012 * rough_skin - 0.0020 : rough_skin * 0.0018 * textureLod(look_tex, UV, 2.0).b;
			VERTEX.xy += (part > 32.5 ? normalize(VERTEX.xy) : NORMAL.xy) * high;
		}
		VERTEX = at + r * vec3(VERTEX.xy, bends ? 0.0 : -VERTEX.z) * grown;
		NORMAL = r * (NORMAL * vec3(1.0, 1.0, -1.0));
		T = r * (T * vec3(1.0, 1.0, -1.0));
	}
	day = sun;
#else
	float L = max(body_length, 0.01);
	float t = clamp((VERTEX.z - z_head) / L, 0.0, 1.0);
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float own = o.x * 1.7 + o.z * 2.3;
	float glide = 1.0;
	if (flap > 0.0 && time_freq > 0.0) {
		// the rays of a school: each beats its wings in its own time, and glides now and then
		own = fract(sin(float(INSTANCE_ID + 1) * 12.9898) * 43758.5453) * 6.2831853;
		glide = mix(0.22, 1.0, smoothstep(-0.65, 0.0, sin(TIME * 0.45 + own * 2.7)));
	}
	float phase = swim_phase + TIME * time_freq + own * step(0.001, time_freq);
	float asleep = roam * (1.0 - nocturnal) * smoothstep(0.35, 0.9, fish_clock.z);
	float effort = swim_amount * (1.0 - 0.8 * asleep);
	vec3 T = TANGENT;
	float part = 1.0 - UV2.y;
#ifdef BIRD
	if (part < 0.5 || part > 1.5) {
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		if (part > 7.5) {
			// its tail steers, and gives way when it is stood on
			mat3 r = about(vec3(0.0, 1.0, 0.0), tail.x * UV2.x) * about(vec3(1.0, 0.0, 0.0), (tail.y - 0.62 * min(stand, 1.6)) * UV2.x);
			VERTEX = tail_root + r * (VERTEX - tail_root);
			NORMAL = r * NORMAL;
			T = r * T;
		} else if (part > 1.5 && part < 2.5) {
			vec3 ankle = limb_hind * vec3(side, 1.0, 1.0);
			vec2 s = side > 0.0 ? steps.xy : steps.zw;
			float c = cos(stand);
			float n = sin(stand);
			mat3 r = about(vec3(1.0, 0.0, 0.0), (stand - 9.0 * max(s.y, 0.0)) * UV2.x);         // lifted, the toes hang
			VERTEX = ankle + r * (VERTEX - ankle)
				+ (vec3(0.0, -n * s.x - c * s.y, c * s.x - n * s.y) + leg_down * min(stand, 1.0)) * UV2.x;
			NORMAL = r * NORMAL;
			T = r * T;
		} else {
			if (part > 2.5) {
				mat3 r = about(vec3(1.0, 0.0, 0.0), -jaw_open * jaw_max * UV2.x);
				VERTEX = jaw_hinge + r * (VERTEX - jaw_hinge);
				NORMAL = r * NORMAL;
				T = r * T;
			}
			float u = (neck_line.x - VERTEX.z) / neck_line.y;
			if (u > 0.0) {
				// its neck goes on along an arc, or two; the skull is all of a piece
				float k = min(u, 1.0);
				float far = neck_line.y * (1.0 + neck_line.w * crane.y) * k;
				vec3 at = vec3(0.0, neck_line.z, neck_line.x);
				for (int i = 0; i < 7; i++) {
					at -= on_neck((float(i) + 0.5) / 7.0 * k, crane.x, nod)[2] * far / 7.0;
				}
				mat3 r = on_neck(k, crane.x, nod);
				float slim = 1.0 - 0.10 * crane.y * sin(3.1415927 * k);
				VERTEX = at + r * vec3(VERTEX.x * slim, (VERTEX.y - neck_line.z) * slim, u > 1.0 ? VERTEX.z - neck_line.x + neck_line.y : 0.0);
				NORMAL = r * NORMAL;
				T = r * T;
			} else {
				// upright, its weight settles in the belly
				float low = (VERTEX.z - neck_line.x - 0.135) / 0.085;
				VERTEX.xy *= 1.0 + vec2(0.02, VERTEX.y < 0.0 ? 0.12 : 0.02) * min(stand, 1.0) * exp(-low * low);
			}
		}
	} else
#endif
#ifdef LOBES
	if (part > 8.5) {
		// modelled flat, hanging from its upper edge: here it goes on along its own middle, more and
		// more down and inwards when it is let down, and across it is an arc, or rolls up like a scroll
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		float q = (part - 9.0) / 0.96;
		float along = UV2.x * (1.0 - 0.42 * q * (1.0 - unroll));         // rolled up, the inner turns end first: a horn
		float down = lobe_root.y - VERTEX.y;
		float proud = VERTEX.x * side - lobe_root.x;
		float idle = 0.05 * sin(TIME * 0.7 + own + side) * (1.0 - unroll);
		vec3 at = lobe_root;
		vec3 on = vec3(0.0, 0.0, -1.0);
		vec3 low = vec3(0.0, -1.0, 0.0);
		vec3 out_ = vec3(1.0, 0.0, 0.0);
		for (int i = 0; i <= 6; i++) {
			float a = i < 6 ? (float(i) + 0.5) / 6.0 * along : along;
			float pitch = mix(0.20 + 0.10 * a, 0.30 + 1.05 * a, unroll) + idle;
			float yaw = mix(-0.22 + 0.85 * a, 0.05 + 0.55 * a, unroll) + idle;
			on = vec3(-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch));
			low = vec3(sin(yaw) * sin(pitch), -cos(pitch), cos(yaw) * sin(pitch));
			out_ = -cross(on, low);
			if (i < 6) {
				at += on * lobe_long * mix(0.80, 1.0, unroll) * along / 6.0;
			}
		}
		float turns = mix(6.6, -0.75, smoothstep(0.0, 1.0, unroll));
		float w = 0.0;
		for (int i = 0; i < 8; i++) {
			w = (float(i) + 0.5) / 8.0 * q;
			w = turns * (w + 0.22 * w * w);
			at += (low * cos(w) + out_ * sin(w)) * down / 8.0;
		}
		w = turns * (q + 0.22 * q * q);
		vec3 over = low * cos(w) + out_ * sin(w);
		vec3 face = out_ * cos(w) - low * sin(w);
		// let down, the lower corner of its root stays with the jaw, behind and higher
		at += vec3(0.0, 0.10, 0.36) * lobe_long * q * (1.0 - along) * (1.0 - along) * unroll;
		VERTEX = (at + face * proud) * vec3(side, 1.0, 1.0);
		NORMAL = normalize(face * NORMAL.x * side) * vec3(side, 1.0, 1.0);
		T = (on * -T.z + over * -T.y) * vec3(side, 1.0, 1.0);
	} else
#endif
#ifdef JAW
	if (part > 2.5) {
		bool stalk = part > 3.5;
		mat3 r = about(vec3(1.0, 0.0, 0.0), -jaw_open * jaw_max * (stalk ? skull : UV2.x));
		VERTEX = jaw_hinge + r * (VERTEX - jaw_hinge);
		NORMAL = r * NORMAL;
		T = r * T;
		if (stalk) {
			VERTEX += UV2.x * vec3(0.20 * sin(TIME * 0.9 + own), 0.07 * sin(TIME * 1.3), 0.10 * cos(TIME * 0.7));
		}
	} else
#endif
#ifdef LEGS
	if (part > 4.5) {
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		vec3 mirror = vec3(side, 1.0, 1.0);
		if (part < 5.95) {
			int i = int((part - 5.0) * 16.0 + 0.5);
			vec3 h = hip_at[i], k = knee_at[i], f = foot_rest[i];
			float a = distance(h, k), b = distance(k, f);
			vec3 to = foot_at[i] - h;
			vec3 u = normalize(to);
			float d = clamp(length(to), abs(a - b) + 0.05 * a, (a + b) * 0.998);
			float x = (a * a - b * b + d * d) / (2.0 * d);
			vec3 out_ = k - h;                       // its knee stays on the side it is on
			out_ = normalize(out_ - u * dot(out_, u));
			vec3 bent = h + u * x + out_ * sqrt(max(a * a - x * x, 0.0));
			bool lower = UV2.x > 0.5;
			mat3 r = lower ? swing(f - k, h + u * d - bent) : swing(k - h, bent - h);
			VERTEX = lower ? bent + r * (VERTEX - k) : h + r * (VERTEX - h);
			NORMAL = r * NORMAL;
			T = r * T;
		} else if (part < 6.5) {
			mat3 r = raised((side > 0.0 ? claws.xy : claws.zw) * UV2.x, side);
			VERTEX = claw_root * mirror + r * (VERTEX - claw_root * mirror);
			NORMAL = r * NORMAL;
			T = r * T;
		} else if (part < 7.5) {
			// the stem takes some of the turn, the whip the rest, and it never holds still
			vec2 way = side > 0.0 ? horns.xy : horns.zw;
			mat3 r = raised(way * 0.45, side);
			if (UV2.x > -0.5) {
				vec2 idle = vec2(sin(TIME * 0.9 + own + side), sin(TIME * 0.7 + own * 1.7 + side * 2.0)) * 0.10 * UV2.x;
				mat3 q = raised(way * 0.55 + idle, side);
				VERTEX = whip_root * mirror + q * (VERTEX - whip_root * mirror);
				NORMAL = q * NORMAL;
				T = q * T;
			}
			VERTEX = horn_root * mirror + r * (VERTEX - horn_root * mirror);
			NORMAL = r * NORMAL;
			T = r * T;
		} else if (abs(flex) > 0.001) {
			// an arc: the back of the tail on its outside
			float bow = tail_long / flex;
			float a = clamp((VERTEX.z - tail_root.z) / tail_long, 0.0, 1.0) * flex;
			float far = bow + VERTEX.y - tail_root.y;
			VERTEX.yz = vec2(tail_root.y - bow + far * cos(a), tail_root.z + far * sin(a));
			mat3 r = about(vec3(1.0, 0.0, 0.0), a);
			NORMAL = r * NORMAL;
			T = r * T;
		}
	} else
#endif
#ifdef QUILLS
	// what follows moves the root of a spine with the skin; the rest of it is laid on again after
	float quill = part > 2.5 ? UV2.x : 0.0;
	if (part > 2.5) {
		VERTEX -= normalize(vec3(0.0, 0.0, 1.0) - NORMAL * (NORMAL.z - 0.12)) * quill;
		t = clamp((VERTEX.z - z_head) / L, 0.0, 1.0);
	} else
#endif
#ifdef SAIL
	if (part > 2.5) {
		float long_ = sail.x * UV2.x;
		float back = sail.y + sail.z * (part - 3.0) / 0.9;
		float low = mix(back, sail.w, fold);
		vec2 foot = VERTEX.yz - long_ * vec2(cos(back), sin(back));
		VERTEX.yz = foot + long_ * vec2(cos(low), sin(low));
		VERTEX.y -= ridge.y * fold * (pow(max(VERTEX.z - ridge.x, 0.0), ridge.z) - pow(max(foot.y - ridge.x, 0.0), ridge.z));
		// up, it gives way to the water like a flag, the rear of it most
		VERTEX.x += (1.0 - fold) * 0.055 * long_ * sin(phase * 0.8 - 5.0 * VERTEX.z) * (0.4 + t);
	} else
#endif
#ifdef SCULL
	if (part > 1.5) {
		// both paddles go to the same side at once. Each is a wing: every point of it lies at the end
		// of a line that turns more and more, and its front edge leads the way
		float up = VERTEX.y > 0.0 ? 1.0 : -1.0;
		float foot = up > 0.0 ? scull.x : scull.y;
		float out_ = max((VERTEX.y - foot) * up, 0.0);
		float u = min(out_ / scull.z, 1.0);
		float ph = phase - 1.15 * u;
		float a = scull.w * swim_amount * sin(ph) * (0.42 + 0.58 * u) + 0.35 * turn * u;
		float lead = 0.85 * scull.w * swim_amount * cos(ph) * u;
		vec3 at = vec3(0.0, foot, scull_line.x + scull_line.y * u);
		mat3 r = about(vec3(0.0, 0.0, 1.0), -up * a) * about(vec3(0.0, 1.0, 0.0), -lead);
		VERTEX = at + vec3(0.0, min((VERTEX.y - foot) * up, 0.0) * up, 0.0) + r * vec3(VERTEX.x, out_ * up, VERTEX.z - at.z);
		NORMAL = r * NORMAL;
		T = r * T;
	} else
#endif
#ifdef DISC
	if (part > 1.5) {
		float far = VERTEX.z - whip.y;
		float q = clamp(far / whip.z, 0.0, 1.0);
		vec3 at = vec3(0.0, whip.x, whip.y);
		vec2 way = vec2(0.0);
		for (int i = 0; i <= 6; i++) {
			float u = (i < 6 ? (float(i) + 0.5) / 6.0 : 1.0) * q;
			way = tail * (1.0 - (1.0 - u) * (1.0 - u)) + vec2(0.15 * u * swim_amount * sin(phase * 0.5 - 4.0 * u), 0.0);
			if (i < 6) {
				at += vec3(sin(way.x) * cos(way.y), sin(way.y), cos(way.x) * cos(way.y)) * max(far, 0.0) / 6.0;
			}
		}
		mat3 r = about(vec3(0.0, 1.0, 0.0), way.x) * about(vec3(1.0, 0.0, 0.0), -way.y);
		VERTEX = at + r * vec3(VERTEX.x, VERTEX.y - whip.x, min(far, 0.0)) + vec3(0.0, hump, 0.0);
		NORMAL = r * NORMAL;
		T = r * T;
	} else if (part < 0.5) {
		// the wing on the outside of a turn beats more than the other
		float w = UV2.x;
		float ph = phase - (VERTEX.z - z_head) * disc.y;
		float a = disc.x * swim_amount * clamp(1.0 - 0.8 * turn * sign(VERTEX.x), 0.3, 1.5);
		vec2 off = vec2(VERTEX.x, VERTEX.z - disc.z);
		vec2 slope = off / max(length(off), 0.001) * (1.9 * pow(w, 0.55) * (1.0 - 0.45 * w) / disc.w) * (a * sin(ph) - hump);
		slope.y -= a * w * disc.y * cos(ph);
		VERTEX.y += a * w * sin(ph) + hump * (1.0 - w);
		NORMAL = normalize(vec3(NORMAL.x - slope.x * NORMAL.y, NORMAL.y, NORMAL.z - slope.y * NORMAL.y));
	} else
#endif
	if (part > 0.999) {
		// a limb: it turns about its root, the tip a little behind the rest
		bool fore = part < 1.5;
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		vec3 pivot = (fore ? limb_fore : limb_hind) * vec3(side, 1.0, 1.0);
		vec4 beat = fore ? beat_fore : beat_hind;
		float lower = max(UV2.x - 1.0, 0.0);
		float upper = UV2.x - lower;
		if (fold > 0.001) {
			vec3 tuck = (fore ? tuck_fore_a : tuck_hind_a) * fold;
			vec3 joint = (fore ? joint_fore : joint_hind) * vec3(side, 1.0, 1.0);
			mat3 a = turned(tuck * upper, side);
			mat3 b = turned((fore ? tuck_fore_b : tuck_hind_b) * fold, side);
			VERTEX = mix(pivot + a * (VERTEX - pivot), pivot + turned(tuck, side) * (joint - pivot) + b * (VERTEX - joint), lower);
			NORMAL = normalize(mix(a * NORMAL, b * NORMAL, lower));
			T = normalize(mix(a * T, b * T, lower));
		}
		vec3 d = VERTEX - pivot;
		float ph = phase - beat.w * length(d) + (fore ? 0.0 : mix(1.9, 3.1415927, gait)) + (side < 0.0 ? 3.1415927 * gait : 0.0);
		float w = upper * effort * stride * (1.0 - fold);
		float lift = gait > 0.5 ? max(sin(ph), 0.0) : sin(ph);         // a foot does not go into the ground
		mat3 r = about(vec3(0.0, 0.0, 1.0), side * beat.x * lift * w)
			* about(vec3(0.0, 1.0, 0.0), side * beat.y * cos(ph) * w)
			* about(vec3(side, 0.0, 0.0), beat.z * cos(ph) * w);
		VERTEX = pivot + r * d;
		NORMAL = r * NORMAL;
		T = r * T;
	} else {
		VERTEX += NORMAL * UV2.x * flutter * sin(TIME * flutter_speed + own - part * 6.2831853);
		if (crest.x > 0.0 && part > 0.5) {
			float back = crest.y + crest.z * (part - 0.55) / 0.38;
			float up = back - crest.w * fold;
			VERTEX.yz += crest.x * UV2.x * (vec2(cos(up), sin(up)) - vec2(cos(back), sin(back)));
		}
		if (hip > 0.0) {
			float l = z_head + L - hip;
			float k = clamp((VERTEX.z - hip) / l, 0.0, 1.0);
			VERTEX.xy += tail * k * k;
			NORMAL = normalize(vec3(NORMAL.xy, NORMAL.z - dot(NORMAL.xy, tail) * 2.0 * k / l));
		}
		if (neck.y > 0.0) {
			float k = smoothstep(neck.x, neck.x - neck.y, VERTEX.z);
			vec3 nape = vec3(0.0, 0.0, neck.x - 0.35 * neck.y);
			mat3 r = about(vec3(0.0, 1.0, 0.0), nod.y * k) * about(vec3(1.0, 0.0, 0.0), nod.x * k);
			VERTEX = nape + r * (VERTEX - nape);
			NORMAL = r * NORMAL;
			T = r * T;
		}
	}
	if (puffed > 0.001) {
		// flanks and belly go out until it is a ball; the fins go with the skin they stand on, as
		// they are
		bool limb = part > 0.999 && part < 1.5;
		vec3 foot = limb ? limb_fore * vec3(VERTEX.x < 0.0 ? -1.0 : 1.0, 1.0, 1.0) : VERTEX;
		float s = ((foot.z - z_head) / L - 0.37) / 0.34;
		float full = max(1.0 - s * s, 0.0);
		vec2 off = foot.xy - vec2(0.0, 0.03 * L);
		float r = max(length(off), 0.0001);
		vec2 u = off / r;
		float grow = puffed * L * (0.165 * u.x * u.x + (u.y < 0.0 ? 0.205 : 0.065) * u.y * u.y) * min(r / (0.14 * L), 1.0);
		VERTEX.xy += u * grow * full * full * (3.0 - 2.0 * full);
		NORMAL = limb ? NORMAL : normalize(vec3(NORMAL.xy, NORMAL.z + dot(NORMAL.xy, u) * grow * 6.0 * full * (1.0 - full) * 2.0 * s / (0.34 * L)));
	}
#ifdef QUILLS
	VERTEX += normalize(mix(vec3(0.0, 0.0, 1.0) - NORMAL * (NORMAL.z - 0.12), NORMAL, smoothstep(0.0, 0.6, puffed))) * quill;
#endif
	if (flap > 0.0) {
		// ray: wings beat with a wave running from the root to the tip. They bend, and do not get
		// any longer: each point lies at the end of a line that turns up more and more
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		float far = abs(VERTEX.x);
		float ph = phase - VERTEX.z * 0.8 / wing_span;
		float reach = 2.0 * flap / wing_span * swim_amount * glide;
		float sway = sin(phase * 0.5 - VERTEX.z * 2.0) * 0.04 * t * t * L * step(far, 0.12 * wing_span);
		vec2 at = vec2(0.0);
		float a = 0.0;
		for (int i = 0; i <= 6; i++) {
			float u = (i < 6 ? (float(i) + 0.5) / 6.0 : 1.0) * far / wing_span;
			a = reach * u * (sin(ph - u * 1.6) + wing_lift);
			if (i < 6) {
				at += vec2(cos(a), sin(a)) * far / 6.0;
			}
		}
		mat2 bent = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 mirror = vec2(side, 1.0);
		VERTEX.xy = (at + bent[1] * VERTEX.y) * mirror;
		NORMAL.xy = bent * (NORMAL.xy * mirror) * mirror;
		T.xy = bent * (T.xy * mirror) * mirror;
		// the body gives way to them, up and down
		VERTEX.y -= 0.10 * flap * swim_amount * glide * sin(phase - 0.8);
		VERTEX.x += sway;
	} else {
		float k = 6.2831853 / wave_len;
		float a = amp * effort;
		float far = pow(t, stiff);
		float env = still + far;
		float ph = phase - VERTEX.z * k;
		float bend = sin(ph) * a * env;
		// the slope of the bend along z, for the normal
		float d = sin(ph) * a * stiff * far / (max(t, 0.001) * L) - cos(ph) * k * a * env;
		if (upright > 0.5) {
			VERTEX.y += bend;
			NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z - d * NORMAL.y));
		} else {
			VERTEX.x += bend;
			NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z - d * NORMAL.x));
		}
		VERTEX.x += turn * t * t * L * 0.12;
		NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z - turn * 2.0 * t * 0.12 * NORMAL.x));
	}
	float bow = length(curl);
	if (bow > 0.001) {
		vec2 side = curl / bow;
		float a = (0.5 - (VERTEX.z - z_head) / L) * bow;
		float r = L / bow;
		float h = dot(VERTEX.xy, side);
		VERTEX = vec3(VERTEX.xy + side * (r - (r - h) * cos(a) - h), z_head + 0.5 * L - (r - h) * sin(a));
		h = dot(NORMAL.xy, side);
		NORMAL = vec3(NORMAL.xy + side * (h * cos(a) - NORMAL.z * sin(a) - h), NORMAL.z * cos(a) + h * sin(a));
		h = dot(T.xy, side);
		T = vec3(T.xy + side * (h * cos(a) - T.z * sin(a) - h), T.z * cos(a) + h * sin(a));
	}
	if (time_freq > 0.0) {
		// no two fish of a school are the same size, nor point quite the same way
		float id = float(INSTANCE_ID) + 1.0;
		vec3 s = fract(sin(id * vec3(12.9898, 78.233, 37.719)) * 43758.5453);
		VERTEX *= mix(0.78, 1.12, s.x);
		if (roam < 0.5) {
			mat3 r = about(vec3(0.0, 1.0, 0.0), 0.17 * sin(TIME * mix(0.5, 1.0, s.y) + s.z * 40.0) + 0.09 * sin(TIME * 2.1 + s.x * 90.0))
				* about(vec3(1.0, 0.0, 0.0), 0.10 * sin(TIME * mix(0.4, 0.9, s.z) + s.y * 60.0));
			VERTEX = r * VERTEX;
			NORMAL = r * NORMAL;
			T = r * T;
		}
	}
	if (roam > 0.5) {
		// a fish of a small group that lives round one rock: it swims a wandering
		// oval round its instance's origin, all on the GPU, and gives way to the
		// diver. INSTANCE_CUSTOM: radius (m), speed (m/s, signed), place on the
		// round (0..1), how far it rises and sinks (m). It goes by fits and starts,
		// and hangs close over the rock when it sleeps
		float r = max(INSTANCE_CUSTOM.x, 0.1);
		float seed = INSTANCE_CUSTOM.z;
		float u = mix(fish_clock.x, fish_clock.y, nocturnal) * INSTANCE_CUSTOM.y / r;
		float a = seed * 6.2831853 + u + 0.27 * sin(u * 3.0 + seed * 40.0);
		r *= 1.0 - 0.35 * asleep;
		float da = 0.03 * sign(INSTANCE_CUSTOM.y);
		vec3 at = roam_path(a, r, INSTANCE_CUSTOM.w, seed);
		vec3 fwd = normalize(roam_path(a + da, r, INSTANCE_CUSTOM.w, seed) - at);
		vec3 side = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
		mat3 rot = mat3(side, cross(side, fwd), -fwd);
		at.y -= 0.28 * asleep;
		vec3 off = o + at - player_pos;
		float near = length(off);
		at += normalize(off * vec3(1.0, 0.35, 1.0) + vec3(0.0001)) * max(0.0, 2.0 - near) * 0.8;
		VERTEX = rot * VERTEX + at / length(MODEL_MATRIX[0].xyz);
		NORMAL = rot * NORMAL;
		T = rot * T;
	}
#ifdef SPINE
	day = 1.0;
	if (lying > 0.5) {
		float along = (VERTEX.z - z_head) / L * float(KNOTS - 1);
		int i = int(clamp(floor(along), 0.0, float(KNOTS - 2)));
		float f = clamp(along - float(i), 0.0, 1.0);
		vec3 a = spine_at[max(i - 1, 0)], b = spine_at[i], c = spine_at[i + 1], d = spine_at[min(i + 2, KNOTS - 1)];
		// a smooth curve through the points, and what lies ahead of the snout straight on
		vec3 m = 0.5 * (c - a), n = 0.5 * (d - b);
		if (i == 0) { m = c - b; }
		if (i == KNOTS - 2) { n = c - b; }
		float g = f * f;
		vec3 at = b * (1.0 - 3.0 * g + 2.0 * g * f) + m * (f - 2.0 * g + g * f) + c * (3.0 * g - 2.0 * g * f) + n * (g * f - g);
		vec3 back = normalize(b * (6.0 * g - 6.0 * f) + m * (1.0 - 4.0 * f + 3.0 * g) + c * (6.0 * f - 6.0 * g) + n * (3.0 * g - 2.0 * f));
		vec3 up = mix(spine_up[i], spine_up[i + 1], f);
		day = length(up);
		vec3 side = normalize(cross(up, back));
		mat3 r = mat3(side, cross(back, side), back);
		VERTEX = at + r * (vec3(VERTEX.xy, (along - float(i) - f) * L / float(KNOTS - 1)) * grown);
		NORMAL = r * NORMAL;
		T = r * T;
	}
#endif
#endif
	TANGENT = normalize(T - NORMAL * dot(T, NORMAL));
	BINORMAL = cross(NORMAL, TANGENT) * (dot(BINORMAL, BINORMAL) > 0.0 ? sign(dot(cross(NORMAL, TANGENT), BINORMAL) + 0.0001) : 1.0);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 skin = texture(albedo_tex, UV);
	ALPHA = skin.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	vec3 look = texture(look_tex, UV).rgb;
	vec3 nm = texture(normal_tex, UV).xyz * 2.0 - 1.0;
	nm.xy *= normal_scale;
	nm.z = sqrt(max(1.0 - dot(nm.xy, nm.xy), 0.02));
	vec3 smooth_n = NORMAL;
	vec3 n = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	NORMAL = n;
	thin = look.r;
#ifdef ARMS
	// every patch of its skin is as pale as the net round it lets it be
	float dark_net = spread + cloud * (0.5 + 0.5 * sin(dot(wp, vec3(41.0, 23.0, 34.0)) - TIME * 5.5));
	vec3 now = mix(net_tone, patch_tone, smoothstep(dark_net - 0.15, dark_net + 0.15, look.b)) * 1.6;
	skin.rgb *= mix(vec3(1.0), now, clamp(skin.a * 2.0 - 1.0, 0.0, 1.0));
	look.b = 0.0;
	ALPHA = 1.0;
#endif

#ifdef SAIL
	// the alpha of its flank tells its bars (fauna_ocean.py), its blue the dots in them
	float dot_ = smoothstep(0.12, 0.34, skin.b - skin.r);
	float bar = clamp((1.0 - skin.a) * 4.0, 0.0, 1.0) * step(look.r, 0.012);
	float glint = ablaze * max(dot_, 0.48 * bar);
	skin.rgb = mix(skin.rgb, vec3(0.24, 0.58, 0.92), 0.72 * glint);
	look.b = max(look.b * (1.0 - 0.5 * glint), 0.55 * glint);
#endif

#ifdef DISC
	float held = sunk > 0.002 ? smoothstep(1.0 - sunk, 1.14 - sunk, look.b) : 0.0;
	look.b = 0.0;
#endif

	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dark = cave_dark(at);
	lit_sea = smoothstep(0.015, 0.09, cave_sea.g) * (1.0 - dark);
	vec3 col = skin.rgb * brightness * dye * (1.0 - 0.42 * dry);
#ifdef DISC
	if (held > 0.0) {
		// the very sand that lies round it, grain by grain
		vec3 grain = texture(grain_tex, wp.xz / 0.9).rgb;
		vec4 grit = texture(grit_albedo_tex, wp.xz / 1.6);
		float m1 = texture(macro, wp.xz * 0.011).r;
		float m2 = texture(macro, wp.xz * 0.048 + vec2(0.31, 0.7)).r;
		vec3 sand = dust * mix(0.80, 1.14, m1) * mix(0.92, 1.07, m2) * mix(vec3(grain.b * 2.0), grit.rgb / 0.604, smoothstep(0.86, 0.94, grit.a));
		col = mix(col, sand, held);
		look.g = mix(look.g, 0.92, held);
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(mix(n, smooth_n, held), 0.0)).xyz);
		n = normalize((VIEW_MATRIX * vec4(up + vec3(1.0 - grain.r * 2.0, 0.0, 1.0 - grain.g * 2.0) * vec3(0.8, 0.0, 0.8) * held, 0.0)).xyz);
		NORMAL = n;
	}
#endif
	// the torch of an eye used to the dark is set for the rock further on: what swims in
	// front of it would burn white
	col *= mix(1.0, clamp(0.16 + 0.055 * length(VERTEX), 0.20, 0.62), dark);
#ifdef WRAITH
	float shine = look.b;                  // here B is what glows
	look.b = 0.0;
#endif
	ALBEDO = col * (1.0 - 0.62 * look.b);
	ROUGHNESS = clamp(mix(look.g + 0.25 * dark, 0.95, dry), 0.08, 1.0);
	SPECULAR = wet * (1.0 - 0.6 * dark) * (1.0 - 0.75 * dry);
	AO = 1.0 - 0.66 * dark;
#if defined(SPINE) || defined(ARMS)
	AO *= day;
	look.b *= day;
#endif
	FOG = cave_haze(VERTEX, CAMERA_POSITION_WORLD, at);

	// A silver flank is a mirror: it shows the water round it, bright above and dark below
	vec3 back = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
	float sea = step(distance(CAMERA_POSITION_WORLD, player_pos), 4.0);
	vec3 water = mix(vec3(0.30, 0.42, 0.47), cave_sea.rgb * 1.7 + vec3(0.02, 0.03, 0.035), sea);
	water *= mix(0.35, 2.3, smoothstep(-0.55, 0.95, back.y)) * (1.0 - 0.93 * dark);
	EMISSION = col * water * look.b;
#ifdef WRAITH
	EMISSION += glow_color.rgb * glow * shine;
#endif

	float dist = length(wp - CAMERA_POSITION_WORLD);
	caus = caustic_at(wp.xz, TIME) * sea * (1.0 - dark) * exp(-max(-wp.y, 0.0) / 22.0) * (1.0 - smoothstep(-0.35, 0.1, wp.y))
		* (1.0 - smoothstep(26.0, 52.0, dist)) * smoothstep(-0.1, 0.7, (mat3(INV_VIEW_MATRIX) * n).y);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp(ndl, 0.0, 1.0);
	float boost = LIGHT_IS_DIRECTIONAL ? 1.0 + caus * caustic_strength : 1.0;
	vec3 e = ATTENUATION * LIGHT_COLOR;
#if defined(SPINE) || defined(ARMS)
	e *= LIGHT_IS_DIRECTIONAL ? day : mix(0.35, 1.0, day);
#endif
	if (!LIGHT_IS_DIRECTIONAL) {
		// the diver's torch an arm's length away: an animal must not burn white in it, and
		// by day it is lost in the light of the sea
		e /= 1.0 + mix(0.45, 1.1, lit_sea) * max(e.r, max(e.g, e.b));
	}
	// flesh lets a little light round the corner; a fin, right through
	float soft = mix(lit, clamp((ndl + 0.35) / 1.35, 0.0, 1.0), 0.30);
	float through = thin * clamp(0.15 - ndl * 0.85, 0.0, 1.0);
	DIFFUSE_LIGHT += e / PI * (soft * boost + through);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float a = max(ROUGHNESS * ROUGHNESS, 0.004);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += e * lit * SPECULAR_AMOUNT * min(a * a / (PI * d * d) * f * 0.30, 3.0);
}
