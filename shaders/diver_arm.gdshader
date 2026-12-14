shader_type spatial;
render_mode cull_disabled;
// Skinned diver arm (Blender model): baked albedo / normal / roughness of the
// wet neoprene suit and rubber glove, with a soft rim so the dark suit still
// reads against the water, and a little extra wet sheen.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform float brightness = 0.55;
uniform float rim_amount = 0.25;

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb * brightness;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = texture(rough_tex, UV).r;
	SPECULAR = 0.45;
	RIM = rim_amount;
	RIM_TINT = 0.3;
}
