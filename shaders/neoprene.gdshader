shader_type spatial;
render_mode cull_disabled;
// Wet neoprene / rubber for the diver's suit and gloves. Procedural knit
// micro-normal, a lighter side panel with stitched seams, wet sheen patches
// and (for gloves) raised grip dots. Expects UV.x around the limb, UV.y along it.

uniform vec3 base_color : source_color = vec3(0.055, 0.065, 0.08);
uniform vec3 panel_color : source_color = vec3(0.12, 0.15, 0.19);
uniform vec3 stitch_color : source_color = vec3(0.22, 0.25, 0.28);
uniform float panel = 1.0;
uniform float knit_scale = 70.0;
uniform float knit_strength = 0.55;
uniform float grip = 0.0;
uniform float wet = 0.6;
uniform float rim_amount = 0.35;
uniform float uv_aspect = 3.0;      // limb length / circumference, keeps the knit square
instance uniform float side = 1.0;  // +1 right arm, -1 left arm (panel on the outer side)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

float knit(vec2 q) {
	// staggered tiny "V" loops of a jersey knit
	vec2 c = vec2(q.x + 0.5 * floor(q.y), q.y);
	vec2 f = fract(c) - 0.5;
	float v = 1.0 - smoothstep(0.15, 0.5, length(f * vec2(1.0, 1.7)));
	return v;
}

float dots(vec2 q) {
	vec2 c = vec2(q.x + 0.5 * floor(q.y), q.y);
	vec2 f = fract(c) - 0.5;
	return 1.0 - smoothstep(0.22, 0.32, length(f));
}

float height(vec2 uv) {
	vec2 q = vec2(uv.x, uv.y * uv_aspect) * knit_scale;
	float h = knit(q) * knit_strength;
	h += dots(q * 0.28) * grip;
	h += (vnoise(uv * vec2(9.0, 9.0 * uv_aspect)) - 0.5) * 0.25; // soft wrinkles
	return h;
}

void fragment() {
	vec2 uv = UV;
	float a = uv.x * TAU;
	float outer = cos(a) * side;
	float pm = smoothstep(0.32, 0.38, outer) * panel;
	vec3 col = mix(base_color, panel_color, pm);
	// stitched seams along the panel edge
	float seam = 1.0 - smoothstep(0.0, 0.012, abs(outer - 0.35));
	float dash = step(0.55, fract(uv.y * uv_aspect * 90.0));
	col = mix(col, stitch_color, seam * dash * panel * 0.6);
	// fine colour variation of the fabric
	col *= 0.88 + 0.24 * vnoise(uv * vec2(40.0, 40.0 * uv_aspect));

	// micro-normal from the height field, faded out where it would alias
	vec2 e = vec2(0.0015, 0.0015 / uv_aspect);
	float h0 = height(uv);
	float hx = height(uv + vec2(e.x, 0.0));
	float hy = height(uv + vec2(0.0, e.y));
	float fw = length(fwidth(uv * knit_scale * vec2(1.0, uv_aspect)));
	float fade = clamp(1.6 - fw * 1.2, 0.0, 1.0);
	vec2 slope = vec2(h0 - hx, h0 - hy) * 3.5 * fade;
	slope -= vec2(0.0, seam * 0.4) * panel;
	NORMAL_MAP = normalize(vec3(slope, 1.0)) * 0.5 + 0.5;

	// wet patches shine, dry fabric stays matte
	float wetm = smoothstep(0.35, 0.75, vnoise(uv * vec2(5.0, 5.0 * uv_aspect) + 3.0)) * wet;
	ALBEDO = col * (1.0 - wetm * 0.25);
	ROUGHNESS = mix(0.72, 0.28, wetm) - h0 * 0.08;
	SPECULAR = 0.45;
	RIM = rim_amount;
	RIM_TINT = 0.5;
}
