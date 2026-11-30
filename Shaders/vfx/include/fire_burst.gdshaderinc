// res://Shaders/vfx/include/fire_burst.gdshaderinc
// Expanding ball of flame tongues that hollows out, with flying embers.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Main flame colour (mid heat)
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.08, 1.0);
// Hottest colour (core / tongue tips at peak)
uniform vec4 secondary : source_color = vec4(1.0, 0.93, 0.55, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
// Max radius of the fireball, fraction of the quad half-size
uniform float radius : hint_range(0.1, 1.0) = 0.78;
// Higher = more, smaller flame tongues
uniform float turbulence : hint_range(0.5, 6.0) = 2.6;
uniform int ember_count : hint_range(0, 24) = 14;
// Noise UV distortion amount (heat haze)
uniform float distortion : hint_range(0.0, 0.4) = 0.08;
uniform float seed = 0.0;

vec4 vfx_fire_burst(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p0 = (uv - 0.5) * 2.0;
	// Heat-haze: noise-distorted sampling space, stronger as the fire spreads and rises
	vec2 p = vfx_distort(p0 + vec2(0.0, t * 0.15), distortion * (0.4 + t), seed + t * 2.0);
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);

	float grow = vfx_ease_out(min(t / 0.45, 1.0));
	float fade = 1.0 - smoothstep(0.5, 1.0, t);
	float R = radius * mix(0.25, 1.0, grow);

	// Flame tongues: boundary pushed out by noise sampled on the direction vector (no atan seam)
	float n = vfx_fbm_tex(dir * turbulence + vec2(seed, seed * 0.37) + vec2(0.0, -t * 3.0));
	float boundary = R * (0.62 + 0.55 * n);
	float body = smoothstep(boundary, boundary * 0.55, r);

	// Hollow centre as the burst burns out
	float hole = R * 0.85 * smoothstep(0.3, 1.0, t);
	body *= smoothstep(hole * 0.7, hole + 0.05, r);

	float churn = vfx_fbm_tex(p * 3.5 + vec2(seed * 1.7, -t * 4.0));
	float heat = body * (0.55 + 0.7 * churn) * fade;

	// White-hot flash in the first frames
	float core = exp(-r * r * 14.0) * (1.0 - smoothstep(0.0, 0.3, t));

	// Embers flung outward
	float sparks = 0.0;
	for (int i = 0; i < ember_count; i++) {
		float fi = float(i) + seed * 13.0;
		float ang = vfx_hash1(fi * 1.31) * VFX_TAU;
		float spd = 0.55 + 0.6 * vfx_hash1(fi * 2.77);
		float rr = radius * spd * vfx_ease_out(t) * 1.25;
		vec2 sp = vec2(cos(ang), sin(ang)) * rr + vec2(0.0, -0.12 * t * t);
		float sz = 0.035 * (1.0 - t);
		sparks += smoothstep(sz, 0.0, length(p - sp));
	}
	sparks *= fade;

	vec3 ember_col = tint.rgb * vec3(0.55, 0.25, 0.2);
	vec3 col = mix(ember_col, tint.rgb, smoothstep(0.15, 0.55, heat));
	col = mix(col, secondary.rgb, smoothstep(0.6, 1.0, heat + core));
	col = mix(col, secondary.rgb, clamp(sparks, 0.0, 1.0) * 0.6);

	float a = clamp(heat * 1.3 + core + sparks, 0.0, 1.0) * vfx_edge_mask(p0);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
