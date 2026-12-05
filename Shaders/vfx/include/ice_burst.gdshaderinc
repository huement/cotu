// res://Shaders/vfx/include/ice_burst.gdshaderinc
// Faceted ice shards spike out radially, frost ring expands, then the shards shatter away.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.45, 0.82, 1.0, 1.0);
// Facet highlight / frost colour
uniform vec4 secondary : source_color = vec4(0.92, 0.98, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float radius : hint_range(0.1, 1.0) = 0.85;
uniform int shard_count : hint_range(3, 24) = 9;
// Noise UV distortion amount (jagged shard edges)
uniform float distortion : hint_range(0.0, 0.3) = 0.035;
uniform float seed = 0.0;

// One ring of shards. Returns x = mask, y = facet shade.
vec2 vfx_ice_shards(vec2 p, float r, float R, float count, float offset, float len_scale, float s) {
	float a = atan(p.y, p.x);
	float f = (a + VFX_PI) / VFX_TAU * count + offset;
	float sector = floor(f);
	float local = fract(f) - 0.5; // -0.5..0.5 across the sector
	float L = R * len_scale * (0.6 + 0.4 * vfx_hash1(sector + s * 7.0));
	float along = clamp(r / max(L, 0.0001), 0.0, 1.0);
	float half_w = 0.42 * (1.0 - along); // tapers to a point
	float m = smoothstep(half_w, half_w - 0.06, abs(local)) * step(r, L) * step(0.02, half_w);
	float shade = local > 0.0 ? 1.0 : 0.62; // two-tone facet
	return vec2(m, shade * (0.75 + 0.25 * along));
}

vec4 vfx_ice_burst(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p0 = (uv - 0.5) * 2.0;
	// Slight noise distortion gives the shards jagged, crystalline edges
	vec2 p = vfx_distort(p0, distortion, seed);
	float r = length(p);

	float grow = vfx_ease_out(min(t / 0.3, 1.0));
	float fade = 1.0 - smoothstep(0.65, 1.0, t);
	float R = radius * grow;
	float count = float(shard_count);

	vec2 big = vfx_ice_shards(p, r, R, count, seed, 1.0, seed);
	vec2 small = vfx_ice_shards(p, r, R, count, seed + 0.5, 0.6, seed + 3.0);
	float mask = max(big.x, small.x * 0.85);
	float shade = big.x > 0.0 ? big.y : small.y;

	// Shatter: dissolve the shards with blocky noise in the back half
	float shatter = smoothstep(0.45, 0.95, t);
	float crack = vfx_noise_tex(p * 9.0 + vec2(seed * 3.1));
	mask *= step(shatter, crack * 0.95 + 0.05);

	// Frost ring and cold mist
	float ring = vfx_ring(r, radius * vfx_ease_out(t) * 1.05, 0.05 + 0.05 * t) * (1.0 - t);
	float mist = smoothstep(R * 1.1, 0.0, r) * vfx_fbm_tex(p * 2.5 + vec2(seed, t)) * 0.45 * fade;
	float core = exp(-r * r * 22.0) * (1.0 - smoothstep(0.0, 0.25, t));

	// Twinkling glints on a coarse grid
	vec2 cell = floor(p * 7.0);
	float g = vfx_hash(cell + vec2(seed));
	float glint = step(0.93, g) * smoothstep(0.12, 0.0, length(fract(p * 7.0) - 0.5)) * sin(t * VFX_PI) * step(r, R * 1.15);

	vec3 shard_col = mix(tint.rgb * 0.7, secondary.rgb, shade - 0.55);
	vec3 col = tint.rgb * 0.8;
	col = mix(col, shard_col, mask);
	col = mix(col, secondary.rgb, clamp(ring + core + glint, 0.0, 1.0));

	float a = clamp(mask * 0.95 * fade + ring + mist + core + glint, 0.0, 1.0) * vfx_edge_mask(p0);
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
