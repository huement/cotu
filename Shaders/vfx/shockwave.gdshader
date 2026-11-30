// res://Shaders/vfx/shockwave.gdshader
// Impact shockwave. Screen-space (canvas_item) version.
// use_distortion = true: refracts the screen behind it through the ring (hint_screen_texture,
// supported by canvas_item shaders in GL Compatibility) and adds a faint rim glow.
// use_distortion = false: plain alpha-blended glowing ring (cheap fallback, e.g. low-end / web).
// Drive `progress` 0 -> 1. Shared uniforms live in include/shockwave.gdshaderinc.
shader_type canvas_item;
render_mode blend_mix;

#include "res://Shaders/vfx/include/shockwave.gdshaderinc"

uniform bool use_distortion = true;
// Max pixel displacement of the refraction at the ring's crest
uniform float distortion_px : hint_range(0.0, 96.0) = 28.0;
// Rim glow added on top of the refracted image
uniform float rim_glow : hint_range(0.0, 2.0) = 0.45;
// Small RGB split along the ring for a chunky CRT feel
uniform float chromatic : hint_range(0.0, 1.0) = 0.35;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		COLOR = vec4(0.0);
	} else if (!use_distortion) {
		COLOR = vfx_shockwave_ring(UV);
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		vec2 dir = p / max(r, 0.0001);
		vec2 bf = vfx_shockwave_band(p);
		float push = bf.x * bf.y * intensity;
		vec2 off = dir * push * distortion_px * SCREEN_PIXEL_SIZE;
		vec2 split = off * chromatic;
		vec3 scene;
		scene.r = textureLod(screen_tex, SCREEN_UV - off - split, 0.0).r;
		scene.g = textureLod(screen_tex, SCREEN_UV - off, 0.0).g;
		scene.b = textureLod(screen_tex, SCREEN_UV - off + split, 0.0).b;
		vec3 col = scene + tint.rgb * bf.x * bf.y * rim_glow * intensity;
		// Alpha only where the wave is: the rest of the quad stays the untouched scene
		float a = clamp(bf.x * 4.0 * bf.y, 0.0, 1.0) * vfx_edge_mask(p);
		COLOR = vec4(col, a);
	}
}
