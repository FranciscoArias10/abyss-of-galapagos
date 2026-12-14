// Creature skin + swim deformation.
// The mesh is one continuous body pointing down -Z (head at z_head, tail at
// z_head + body_length). A travelling sine wave bends it sideways, growing
// toward the tail (anguilliform swimming); `turn` curves the whole body.
// Normals are corrected with the deformation's Jacobian so lighting and
// shadows stay right. Skin gets a scale pattern, countershading and a wet rim.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(0.06, 0.07, 0.09, 1.0);
uniform float metallic = 0.3;
uniform float roughness = 0.32;
uniform vec4 emission : source_color = vec4(0.0);
uniform float emission_energy = 1.0;
uniform float glow_mask = 0.0;        // 1 = photophores / eyes / lure
uniform float countershade = 0.6;     // lighter belly
uniform vec4 belly_color : source_color = vec4(0.22, 0.2, 0.2, 1.0);
uniform float rim = 0.35;
uniform sampler2D scale_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float scale_density = 2.5;
uniform float scale_strength = 0.45;

uniform float z_head = -2.5;
uniform float body_length = 14.5;
uniform float wave_len = 7.0;
uniform float amp = 0.55;
uniform float time_freq = 0.0;        // >0: animate from TIME (multimesh fish)

instance uniform float swim_phase = 0.0;
instance uniform float swim_amount = 1.0;
instance uniform float turn = 0.0;
instance uniform float glow = 1.0;
instance uniform vec4 glow_color : source_color = vec4(0.25, 0.9, 1.0, 1.0);

varying vec3 lpos;
varying float body_t;

void vertex() {
	lpos = VERTEX;
	float L = max(body_length, 0.01);
	float t = clamp((VERTEX.z - z_head) / L, 0.0, 1.0);
	body_t = t;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = swim_phase + TIME * time_freq + (o.x * 1.7 + o.z * 2.3) * step(0.001, time_freq);
	float k = 6.2831853 / wave_len;
	float a = amp * swim_amount;
	float env = 0.06 + t * t;
	float ph = phase - VERTEX.z * k;
	float off = sin(ph) * a * env + turn * t * t * L * 0.12;
	// derivative of the offset along z (for the normal)
	float denv = 2.0 * t / L;
	float d = sin(ph) * a * denv - cos(ph) * k * a * env + turn * 2.0 * t * 0.12;
	VERTEX.x += off;
	NORMAL = normalize(vec3(NORMAL.x, NORMAL.y, NORMAL.z - d * NORMAL.x));
}

void fragment() {
	// countershading: darker back, paler belly
	float belly = smoothstep(0.1, -0.5, lpos.y);
	vec3 col = mix(albedo.rgb, belly_color.rgb, belly * countershade);
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	// scale pattern projected on the flanks
	vec3 tn = texture(scale_tex, vec2(lpos.z, lpos.y) * scale_density).xyz * 2.0 - 1.0;
	mat3 mv = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 T = normalize(mv * vec3(0.0, 0.0, 1.0));
	vec3 B = normalize(mv * vec3(0.0, 1.0, 0.0));
	float side = abs(dot(NORMAL, normalize(mv * vec3(1.0, 0.0, 0.0))));
	NORMAL = normalize(NORMAL + (T * tn.x + B * tn.y) * scale_strength * side * (1.0 - glow_mask));
	RIM = rim;
	RIM_TINT = 0.6;
	EMISSION = emission.rgb * emission_energy * (1.0 - glow_mask) + glow_mask * glow_color.rgb * glow;
}
