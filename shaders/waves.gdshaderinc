// Sea surface: a sum of Gerstner waves (sharp crests, round troughs).
// Must match Water.WAVES in scripts/water.gd, which the diver's buoyancy uses.
// direction (x, z), wavelength m, amplitude m
const int WAVE_COUNT = 5;
const vec4 WAVE_DEF[5] = vec4[5](
	vec4(0.80, 0.60, 44.0, 0.30),
	vec4(0.95, 0.31, 22.0, 0.17),
	vec4(-0.30, 0.95, 11.0, 0.085),
	vec4(0.70, -0.71, 6.5, 0.045),
	vec4(0.20, 0.98, 3.7, 0.022)
);
const float WAVE_ORBIT = 2.2;   // horizontal / vertical orbit ratio: crest sharpness

// Displacement of the surface point that rests at p (world xz) at time t.
// Also returns the surface normal.
vec3 gerstner(vec2 p, float t, float amp_scale, out vec3 normal) {
	vec3 d = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	for (int i = 0; i < WAVE_COUNT; i++) {
		vec4 w = WAVE_DEF[i];
		vec2 dir = normalize(w.xy);
		float k = 6.2831853 / w.z;
		float om = sqrt(9.81 * k);
		float A = w.w * amp_scale;
		float c = A * WAVE_ORBIT;
		float th = k * dot(dir, p) - om * t;
		float s = sin(th);
		float co = cos(th);
		d.xz += dir * c * co;
		d.y += A * s;
		n.xz -= dir * k * A * co;
		n.y -= k * c * s;
	}
	normal = normalize(n);
	return d;
}

// Height of the surface above the world point (x, z): finds the rest point
// whose displaced position lands there (a few fixed-point steps).
float sea_height(vec2 xz, float t) {
	vec3 nn;
	vec2 p = xz;
	for (int it = 0; it < 3; it++) {
		vec3 d = gerstner(p, t, 1.0, nn);
		p = xz - d.xz;
	}
	return gerstner(p, t, 1.0, nn).y;
}
