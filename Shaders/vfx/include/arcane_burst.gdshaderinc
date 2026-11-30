// res://Shaders/vfx/include/arcane_burst.gdshaderinc
// Spinning hexagram sigil + staggered expanding rings + orbiting motes.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.68, 0.32, 1.0, 1.0);
uniform vec4 secondary : source_color = vec4(1.0, 0.82, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float radius : hint_range(0.1, 1.0) = 0.85;
uniform int ring_count : hint_range(1, 6) = 3;
// Sigil turns over the whole effect
uniform float spin : hint_range(-4.0, 4.0) = 0.6;
uniform int mote_count : hint_range(0, 32) = 16;
uniform float seed = 0.0;

vec4 vfx_arcane_burst(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p = (uv - 0.5) * 2.0;
	float r = length(p);
	float fade = 1.0 - smoothstep(0.6, 1.0, t);
	float appear = smoothstep(0.0, 0.12, t);

	// Staggered shock rings
	float rings = 0.0;
	for (int i = 0; i < ring_count; i++) {
		float ti = clamp((t - float(i) * 0.12) / 0.7, 0.0, 1.0);
		float rr = radius * vfx_ease_out(ti);
		rings += vfx_ring(r, rr, 0.035 + 0.04 * ti) * (1.0 - ti) * step(0.001, ti);
	}

	// Sigil: hexagram inside a ticked circle, spinning, swelling slightly
	float sig_scale = mix(0.55, 0.7, vfx_ease_out(t));
	vec2 sp = vfx_rotate(p, spin * t * VFX_TAU + seed);
	float hex = vfx_hexagram(sp, sig_scale * 0.5, 0.012);
	float circle = vfx_ring(r, sig_scale, 0.018);
	float a_s = atan(sp.y, sp.x);
	float ticks = smoothstep(0.75, 1.0, abs(sin(a_s * 12.0))) * vfx_ring(r, sig_scale + 0.07, 0.025);
	float sigil = (hex + circle + ticks * 0.8) * appear * fade;

	// Orbiting motes drifting outward
	float motes = 0.0;
	for (int i = 0; i < mote_count; i++) {
		float fi = float(i) + seed * 11.0;
		float ang = vfx_hash1(fi * 1.7) * VFX_TAU + t * spin * 4.0;
		float rr = radius * (0.25 + 0.8 * vfx_hash1(fi * 3.1)) * mix(0.4, 1.0, vfx_ease_out(t));
		vec2 mp = vec2(cos(ang), sin(ang)) * rr;
		motes += smoothstep(0.03, 0.0, length(p - mp)) * (0.5 + 0.5 * sin(t * 20.0 + fi));
	}
	motes *= fade;

	float core = exp(-r * r * 10.0) * (1.0 - smoothstep(0.0, 0.35, t)) * 0.9;
	float glow = smoothstep(radius, 0.0, r) * 0.18 * fade;

	float bright = clamp(sigil + rings + motes + core, 0.0, 1.5);
	vec3 col = mix(tint.rgb, secondary.rgb, clamp(bright - 0.4, 0.0, 1.0));
	float a = clamp(bright + glow, 0.0, 1.0) * vfx_edge_mask(p);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
