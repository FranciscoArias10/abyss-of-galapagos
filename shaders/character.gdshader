shader_type spatial;
render_mode cull_disabled;
// Body and clothing of the diver character (baked maps from
// tools/blender/make_character.py). UV2.x carries the body region of each
// vertex (0 head, 1 torso, 2 upper arm, 3 forearm, 4 hand, 5 thigh, 6 shin,
// 7 foot); regions whose bit is set in hidden_regions are not drawn, which
// hides skin under clothing and the head in first person. front_only (first
// person) also drops the inner faces, so the camera never sees inside the
// body. The shadow pass always draws the whole diver.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap;
uniform int hidden_regions = 0;
uniform bool front_only = false;
// first person: the torso this close to the eyes (shoulders, collar) is not
// drawn either; the belly, arms and legs are
uniform float near_torso = 0.0;
uniform float brightness = 1.0;
uniform float rim_amount = 0.15;
uniform float specular_amount = 0.45;
uniform float subsurface = 0.0;
// the glow of the water and the bright sand around the diver: keeps the shaded
// side of a dark suit readable
uniform vec3 fill = vec3(0.0);

varying flat int region;
varying float rel_eye_y;

void vertex() {
	region = int(UV2.x);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rel_eye_y = wp.y - CAMERA_POSITION_WORLD.y;
}

void fragment() {
	if (!IN_SHADOW_PASS && (((hidden_regions >> region) & 1) != 0 || (front_only && !FRONT_FACING))) {
		discard;
	}
	// Only clip the collar/neck rim right beside the eyes — keep the chest wall solid when looking down!
	if (!IN_SHADOW_PASS && ((region == 1 && rel_eye_y > -0.15 && length(VERTEX) < near_torso) || (region == 2 && length(VERTEX) < near_torso * 0.50))) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * brightness;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = texture(rough_tex, UV).r;
	SPECULAR = specular_amount;
	RIM = rim_amount;
	RIM_TINT = 0.3;
	SSS_STRENGTH = subsurface;
	// strongest from the sand below, weakest on what faces the surface: it models the shapes
	float down = 0.5 - 0.5 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	EMISSION = ALBEDO * fill * (0.2 + 0.8 * down * down);
}
