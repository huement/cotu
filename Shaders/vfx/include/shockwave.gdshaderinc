// res://Shaders/vfx/include/shockwave.gdshaderinc
// Impact shockwave ring. vfx_shockwave_band() is shared by the screen-distortion
// canvas shader and the additive fallback / spatial shader.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform vec4 secondary : source_color = vec4(1.0, 0.75, 0.45, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float radius : hint_range(0.1, 1.0) = 0.9;
uniform float ring_width : hint_range(0.01, 0.4) = 0.12;
uniform float seed = 0.0;

// x = ring band 0..1, y = fade 0..1
vec2 vfx_shockwave_band(vec2 p) {
	float t = clamp(progress, 0.0, 1.0);
	float r = length(p);
	float rr = radius * vfx_ease_out(t);
	float w = ring_width * mix(0.6, 1.4, t);
	// Slightly uneven ring so it reads as a pressure wave, not a perfect circle
	vec2 dir = p / max(r, 0.0001);
	float wobble = (vfx_noise(dir * 3.0 + vec2(seed)) - 0.5) * 0.06 * t;
	float band = vfx_ring(r, rr + wobble, w);
	float fade = pow(1.0 - t, 1.5);
	return vec2(band, fade);
}

// Additive-style ring (used when screen texture distortion is off, and in 3D).
vec4 vfx_shockwave_ring(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p = (uv - 0.5) * 2.0;
	float r = length(p);
	vec2 bf = vfx_shockwave_band(p);
	float rr = radius * vfx_ease_out(t);
	float inner_fill = smoothstep(rr, 0.0, r) * 0.18;
	float core = exp(-r * r * 30.0) * (1.0 - smoothstep(0.0, 0.2, t));
	float bright = (bf.x + inner_fill) * bf.y + core;
	vec3 col = mix(secondary.rgb, tint.rgb, clamp(bf.x, 0.0, 1.0));
	col = mix(col, vec3(1.0), clamp(core, 0.0, 1.0));
	float a = clamp(bright, 0.0, 1.0) * vfx_edge_mask(p);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
