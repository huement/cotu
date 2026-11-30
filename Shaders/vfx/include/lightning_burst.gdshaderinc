// res://Shaders/vfx/include/lightning_burst.gdshaderinc
// Jagged, noise-displaced lightning bolts fork out from the centre and re-strike (flicker)
// a few times, with forks, a crackling core and a thin shock ring.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.3, 1.0);
// Bolt core colour
uniform vec4 secondary : source_color = vec4(0.9, 0.96, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float radius : hint_range(0.1, 1.0) = 0.9;
uniform int bolt_count : hint_range(1, 12) = 6;
// Re-strikes per effect (bolt shapes re-randomise this many times)
uniform float flicker_steps : hint_range(1.0, 30.0) = 9.0;
// Sideways noise displacement of each bolt
uniform float jaggedness : hint_range(0.0, 0.6) = 0.22;
uniform float bolt_width : hint_range(0.002, 0.06) = 0.012;
uniform float seed = 0.0;

// One bolt along +x from the origin in rotated space q. Returns brightness.
float vfx_bolt(vec2 q, float len, float phase, float jag, float width) {
	if (q.x < 0.0 || q.x > len) {
		return 0.0;
	}
	float x = q.x / len;
	// Two noise octaves: big kinks + fine crackle; pinned to 0 at the root
	float offset = (vfx_noise_tex(vec2(x * 5.0, phase)) - 0.5) * jag * 2.0;
	offset += (vfx_noise_tex(vec2(x * 23.0, phase + 7.0)) - 0.5) * jag * 0.5;
	offset *= smoothstep(0.0, 0.15, x);
	float d = abs(q.y - offset);
	float taper = 1.0 - x * 0.7;
	return vfx_line(d, width * taper) * smoothstep(1.0, 0.85, x);
}

vec4 vfx_lightning_burst(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p = (uv - 0.5) * 2.0;
	float r = length(p);
	float fade = 1.0 - smoothstep(0.55, 1.0, t);
	float step_i = floor(t * flicker_steps);
	float strike_t = fract(t * flicker_steps);
	// Each strike flashes bright then decays; occasional dark gaps sell the flicker
	float strike = mix(1.0, 0.35, strike_t) * step(0.18, vfx_hash1(step_i + seed * 3.0));
	float reach = vfx_ease_out(min(t / 0.15, 1.0));

	float bolts = 0.0;
	for (int i = 0; i < bolt_count; i++) {
		float fi = float(i) + seed * 5.0;
		float ang = (float(i) + vfx_hash1(fi + step_i * 0.37) * 0.7) / float(bolt_count) * VFX_TAU;
		float len = radius * reach * (0.6 + 0.4 * vfx_hash1(fi * 2.3 + step_i));
		vec2 q = vfx_rotate(p, -ang);
		float phase = fi * 3.7 + step_i * 1.3;
		bolts += vfx_bolt(q, len, phase, jaggedness * len, bolt_width);
		// A fork splitting off part-way along
		vec2 fq = vfx_rotate(q - vec2(len * 0.45, 0.0), -0.6 + 1.2 * vfx_hash1(fi + step_i));
		bolts += vfx_bolt(fq, len * 0.4, phase + 11.0, jaggedness * len * 0.5, bolt_width * 0.7) * 0.7;
	}
	bolts *= strike;

	float core = exp(-r * r * 18.0) * (0.6 + 0.4 * strike) * fade;
	float ring = vfx_ring(r, radius * vfx_ease_out(t), 0.03) * (1.0 - t) * 0.6;
	float haze = smoothstep(radius, 0.0, r) * 0.12 * strike * fade;

	float bright = (bolts + core + ring) * fade + haze;
	vec3 col = mix(tint.rgb, secondary.rgb, clamp(bolts * 0.6 + core, 0.0, 1.0));
	float a = clamp(bright, 0.0, 1.0) * vfx_edge_mask(p);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
