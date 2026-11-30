// res://Shaders/vfx/include/vfx_common.gdshaderinc
// Shared helpers for the procedural combat VFX shaders (no textures).
// Every effect uses uv 0..1 over its quad; p = (uv - 0.5) * 2.0 maps that to -1..1.
#ifndef VFX_COMMON_INC
#define VFX_COMMON_INC

#define VFX_PI 3.14159265359
#define VFX_TAU 6.28318530718

float vfx_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vfx_hash1(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

float vfx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = vfx_hash(i);
	float b = vfx_hash(i + vec2(1.0, 0.0));
	float c = vfx_hash(i + vec2(0.0, 1.0));
	float d = vfx_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float vfx_fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * vfx_noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return v;
}

// Optional FastNoiseLite-backed NoiseTexture2D (embedded as a sub-resource in the effect scenes).
// noise_tex_mix = 0 -> pure procedural value noise; 1 -> the texture. Shaders still work with
// no texture assigned (the hint makes it white and noise_tex_mix defaults to 0).
uniform sampler2D noise_tex : hint_default_white, repeat_enable, filter_linear;
uniform float noise_tex_mix : hint_range(0.0, 1.0) = 0.0;

// Seamless-ish noise lookup: one tile of noise_tex spans 8 units of p.
float vfx_noise_tex(vec2 p) {
	float procedural = vfx_noise(p);
	if (noise_tex_mix <= 0.0) {
		return procedural;
	}
	return mix(procedural, texture(noise_tex, p * 0.125).r, noise_tex_mix);
}

float vfx_fbm_tex(vec2 p) {
	float procedural = vfx_fbm(p);
	if (noise_tex_mix <= 0.0) {
		return procedural;
	}
	return mix(procedural, texture(noise_tex, p * 0.0625).r, noise_tex_mix);
}

// Noise-driven UV distortion (heat haze / turbulence), amplitude in p units.
vec2 vfx_distort(vec2 p, float amount, float phase) {
	float nx = vfx_fbm_tex(p * 1.7 + vec2(phase, 3.1));
	float ny = vfx_fbm_tex(p * 1.7 + vec2(5.7, -phase));
	return p + (vec2(nx, ny) - 0.5) * 2.0 * amount;
}

float vfx_ease_out(float t) {
	float k = 1.0 - clamp(t, 0.0, 1.0);
	return 1.0 - k * k * k;
}

vec2 vfx_rotate(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Signed distance to an equilateral triangle of circumradius-ish r (Inigo Quilez).
float vfx_sd_triangle(vec2 p, float r) {
	float k = sqrt(3.0);
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) {
		p = vec2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
	}
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y);
}

// Thin glowing line from a signed distance.
float vfx_line(float sd, float width) {
	return exp(-abs(sd) / max(width, 0.0001));
}

// Gaussian ring band around radius rr.
float vfx_ring(float r, float rr, float width) {
	float d = (r - rr) / max(width, 0.0001);
	return exp(-d * d);
}

// Two counter-rotated triangles = a hexagram sigil.
float vfx_hexagram(vec2 p, float r, float width) {
	float a = vfx_line(vfx_sd_triangle(p, r), width);
	float b = vfx_line(vfx_sd_triangle(-p, r), width);
	return max(a, b);
}

// Round soft-edge mask so effects never show the quad's square edge.
float vfx_edge_mask(vec2 p) {
	return smoothstep(1.0, 0.92, length(p));
}

#endif
