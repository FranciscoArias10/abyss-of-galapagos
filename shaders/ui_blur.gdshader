// Frosted-glass backdrop for menus: blurs what is behind (the live/paused
// game) but keeps it readable, with a cool tint and a soft vignette.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float lod = 2.6;
uniform vec4 tint : source_color = vec4(0.02, 0.09, 0.13, 0.32);
uniform float vignette = 0.55;
uniform float side_shade = 0.0;   // darken the left edge (behind a side panel)

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod) * 0.75;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.36;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), lod).rgb * 0.16;
	c += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), lod).rgb * 0.16;
	c = mix(c, tint.rgb, tint.a);
	vec2 q = SCREEN_UV - 0.5;
	c *= 1.0 - vignette * dot(q, q) * 1.6;
	c *= 1.0 - side_shade * (1.0 - smoothstep(0.0, 0.45, SCREEN_UV.x));
	COLOR = vec4(c, 1.0);
}
