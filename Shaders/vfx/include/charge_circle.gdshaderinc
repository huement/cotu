// res://Shaders/vfx/include/charge_circle.gdshaderinc
// Casting charge-up: a rune ring that lights up cell by cell as `progress` fills,
// a sweeping fill arc, a counter-rotating sigil and a release flash at the end.
// Drive progress 0..1 over the charge duration.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.45, 0.75, 1.0, 1.0);
// Lit rune / release flash colour
uniform vec4 secondary : source_color = vec4(0.95, 0.98, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float radius : hint_range(0.2, 0.95) = 0.82;
uniform int rune_count : hint_range(4, 32) = 16;
// Full turns of the rune band over the charge
uniform float spin_turns : hint_range(-4.0, 4.0) = 0.5;
uniform float seed = 0.0;

// Pseudo-glyph: lights a few strokes of a 3x3 grid chosen by hash bits.
float vfx_glyph(vec2 q, float id) {
	// q in 0..1 inside the glyph cell
	vec2 g = q * 3.0;
	vec2 gi = floor(g);
	vec2 gf = fract(g) - 0.5;
	float on = step(0.45, vfx_hash(gi + vec2(id * 3.7, id * 1.3)));
	float stroke_h = smoothstep(0.22, 0.1, abs(gf.y));
	float stroke_v = smoothstep(0.22, 0.1, abs(gf.x));
	float pick = vfx_hash(gi.yx + vec2(id));
	float stroke = pick > 0.5 ? stroke_h : stroke_v;
	float inside = step(0.0, q.x) * step(q.x, 1.0) * step(0.0, q.y) * step(q.y, 1.0);
	return on * stroke * inside;
}

vec4 vfx_charge_circle(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p = (uv - 0.5) * 2.0;
	float r = length(p);
	float appear = smoothstep(0.0, 0.12, t);
	float end_fade = 1.0 - smoothstep(0.94, 1.0, t);

	// Fill angle 0..1 clockwise from the top
	float ang01 = fract(atan(p.x, -p.y) / VFX_TAU + 1.0);

	// Outer + inner guide rings
	float outer = vfx_ring(r, radius, 0.012);
	float inner = vfx_ring(r, radius * 0.7, 0.01);
	float fill = vfx_ring(r, radius + 0.04, 0.02) * smoothstep(t + 0.005, t - 0.005, ang01);

	// Rune band between the two rings, rotating
	float band_in = radius * 0.73;
	float band_out = radius * 0.97;
	vec2 rp = vfx_rotate(p, spin_turns * t * VFX_TAU + seed);
	float rang01 = fract(atan(rp.x, -rp.y) / VFX_TAU + 1.0);
	float count = float(rune_count);
	float cell_f = rang01 * count;
	float cell = floor(cell_f);
	vec2 q = vec2(fract(cell_f), (r - band_in) / (band_out - band_in));
	q = (q - 0.5) / 0.7 + 0.5; // padding inside each cell
	float glyph = vfx_glyph(q, cell + seed * 17.0);
	float lit = step(cell / count, t);
	float lit_pop = exp(-pow((t - cell / count) * count * 0.6, 2.0));
	float runes = glyph * mix(0.25, 1.0, lit) * (1.0 + lit_pop);

	// Counter-rotating inner sigil grows with the charge
	vec2 sp = vfx_rotate(p, -spin_turns * t * VFX_TAU * 1.5);
	float sigil = vfx_hexagram(sp, radius * 0.36, 0.01) * smoothstep(0.1, 0.8, t);

	// Core gathers light; release flash right at the end
	float core = exp(-r * r * mix(40.0, 9.0, t)) * t * 0.8;
	float flash = exp(-pow((t - 0.96) * 28.0, 2.0)) * smoothstep(radius * 1.1, 0.0, r);

	float bright = (outer * 0.7 + inner * 0.5 + fill * 1.2 + runes + sigil * 0.8) * appear * end_fade + core * end_fade + flash;
	vec3 col = mix(tint.rgb, secondary.rgb, clamp(fill + runes * lit * 0.6 + flash + core, 0.0, 1.0));
	float a = clamp(bright, 0.0, 1.0) * vfx_edge_mask(p);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
