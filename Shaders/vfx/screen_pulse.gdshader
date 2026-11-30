// res://Shaders/vfx/screen_pulse.gdshader
// Full-screen post pulse: radial chromatic aberration + barrel "punch" distortion + optional
// white impact flash, centred on `center` (0..1 screen UV). Screen-space only (canvas_item,
// hint_screen_texture works in GL Compatibility). Drive `progress` 0 -> 1.
// use_distortion = false skips the screen read entirely and only draws the flash / vignette.
shader_type canvas_item;
render_mode blend_mix;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 secondary : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float seed = 0.0;
uniform vec2 center = vec2(0.5, 0.5);
uniform bool use_distortion = true;
// RGB split at the screen edge, in pixels, at the peak
uniform float aberration_px : hint_range(0.0, 40.0) = 9.0;
// Barrel punch amount (fraction of screen)
uniform float punch : hint_range(-0.2, 0.2) = 0.035;
// White (tint) flash at the start, 0 = none
uniform float flash : hint_range(0.0, 1.0) = 0.0;
// Coloured vignette at the edges (tint), 0 = none
uniform float vignette : hint_range(0.0, 1.0) = 0.25;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		COLOR = vec4(0.0);
	} else {
		// Fast attack, smooth release
		float env = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.12, 1.0, t)) * intensity;
		vec2 d = SCREEN_UV - center;
		float dist = length(d);
		vec2 dir = d / max(dist, 0.0001);
		float edge = smoothstep(0.0, 0.75, dist);
		vec3 col = vec3(0.0);
		float a = 0.0;
		if (use_distortion) {
			vec2 uv = SCREEN_UV - d * punch * env * (1.0 - dist);
			vec2 split = dir * aberration_px * SCREEN_PIXEL_SIZE * env * edge;
			col.r = textureLod(screen_tex, uv + split, 0.0).r;
			col.g = textureLod(screen_tex, uv, 0.0).g;
			col.b = textureLod(screen_tex, uv - split, 0.0).b;
			a = 1.0;
		}
		float f = flash * exp(-t * 14.0);
		float v = vignette * env * edge * edge;
		if (use_distortion) {
			col = mix(col, tint.rgb, clamp(f + v, 0.0, 1.0));
		} else {
			col = tint.rgb;
			a = clamp(f + v, 0.0, 1.0);
		}
		COLOR = vec4(col, a);
	}
}
