// Sky above the archipelago through the day: gradient that follows the sun
// (blue day, orange dawn / dusk, dark night), a visible sun disk with glow,
// the moon and stars at night. Driven by Game (scripts/main.gd) every frame.
shader_type sky;

uniform vec3 sun_dir = vec3(0.3, 0.8, 0.4);    // towards the sun
uniform vec3 moon_dir = vec3(-0.3, -0.8, -0.4);
uniform float day = 1.0;       // 0 night .. 1 full day
uniform float dusk = 0.0;      // 0 .. 1 near sunrise / sunset
uniform vec3 zenith_day : source_color = vec3(0.22, 0.47, 0.84);
uniform vec3 horizon_day : source_color = vec3(0.68, 0.82, 0.94);
uniform vec3 zenith_night : source_color = vec3(0.005, 0.01, 0.03);
uniform vec3 horizon_night : source_color = vec3(0.02, 0.04, 0.08);
uniform vec3 dusk_color : source_color = vec3(1.0, 0.45, 0.16);

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 zen = mix(zenith_night, zenith_day, day);
	vec3 hor = mix(horizon_night, horizon_day, day);
	vec3 col = mix(hor, zen, pow(up, 0.55));
	// dawn / dusk: warm band on the horizon on the sun's side
	vec3 sd = normalize(sun_dir);
	float toward = clamp(dot(normalize(vec3(d.x, 0.0, d.z)), normalize(vec3(sd.x, 0.0, sd.z))) * 0.5 + 0.5, 0.0, 1.0);
	float band = exp(-up * 7.0) * dusk * (0.35 + 0.65 * toward * toward);
	col = mix(col, dusk_color, clamp(band, 0.0, 0.9));
	// sun: disk + glow
	float cs = dot(d, sd);
	float disk = smoothstep(0.99955, 0.99975, cs);
	vec3 sun_col = mix(vec3(1.0, 0.55, 0.25), vec3(1.0, 0.97, 0.9), clamp(sd.y * 4.0, 0.0, 1.0));
	float vis = smoothstep(-0.03, 0.02, sd.y);
	col += sun_col * (disk * 22.0 + pow(clamp(cs, 0.0, 1.0), 300.0) * 1.2 + pow(clamp(cs, 0.0, 1.0), 12.0) * 0.18) * vis;
	// below the horizon: the sea's haze colour (the far sea covers it anyway)
	if (d.y < 0.0) {
		col = mix(hor, hor * 0.6, clamp(-d.y * 4.0, 0.0, 1.0));
	}
	float night = 1.0 - day;
	if (night > 0.01 && d.y > 0.0) {
		// stars: one hashed point per direction cell, twinkling
		vec3 cell = floor(d * 260.0);
		float h = hash(cell);
		if (h > 0.9965) {
			vec3 c = (cell + 0.5 + (vec3(hash(cell + 1.3), hash(cell + 2.7), hash(cell + 4.1)) - 0.5) * 0.6) / 260.0;
			float s = smoothstep(0.0022, 0.0, length(d - c * length(d) / length(c)));
			float tw = 0.7 + 0.3 * sin(TIME * (2.0 + h * 40.0) + h * 100.0);
			col += vec3(0.85, 0.9, 1.0) * s * tw * night * smoothstep(0.0, 0.25, d.y) * (h - 0.9965) * 500.0;
		}
		// moon with a soft halo
		vec3 md = normalize(moon_dir);
		float cm = dot(d, md);
		float mdisk = smoothstep(0.99935, 0.9996, cm);
		// craters: darker patches on the disk
		float maria = hash(floor((d - md) * 2400.0)) * 0.15;
		col += (vec3(0.85, 0.88, 0.95) * mdisk * (1.4 - maria) + vec3(0.25, 0.32, 0.45) * pow(clamp(cm, 0.0, 1.0), 400.0) * 0.6) * night * smoothstep(-0.02, 0.03, md.y);
	}
	COLOR = col;
}
