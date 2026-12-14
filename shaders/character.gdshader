shader_type spatial;
render_mode cull_disabled;
// Body and clothing of the diver character (baked maps from
// tools/blender/make_character.py). UV2.x carries the body region of each
// vertex (0 head, 1 torso, 2 upper arm, 3 forearm, 4 hand, 5 thigh, 6 shin,
// 7 foot); regions whose bit is set in hidden_regions are not drawn, which
// hides skin under clothing and everything but the arms in first person.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform int hidden_regions = 0;
uniform float brightness = 1.0;
uniform float rim_amount = 0.15;
uniform float specular_amount = 0.45;
uniform float subsurface = 0.0;

varying flat int region;

void vertex() {
	region = int(UV2.x);
}

void fragment() {
	if (((hidden_regions >> region) & 1) != 0) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * brightness;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = texture(rough_tex, UV).r;
	SPECULAR = specular_amount;
	RIM = rim_amount;
	RIM_TINT = 0.3;
	SSS_STRENGTH = subsurface;
}
