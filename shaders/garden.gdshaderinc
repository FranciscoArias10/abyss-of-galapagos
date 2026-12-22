// The colours of the garden of Camaño (scripts/camano.gd) for the ground and what grows on it.
// What the green water leaves of the light dulls the greens to olive and the reds to brown.
vec3 garden_light(vec3 c) {
	float red = smoothstep(0.02, 0.40, (c.r - c.g) / max(c.r + c.g, 0.001));
	return c * mix(vec3(1.42, 0.90, 1.35), vec3(0.98, 1.10, 0.98), red);
}
