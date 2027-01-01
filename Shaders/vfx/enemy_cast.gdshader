// Binbun Vol. 2 RetroMagicFX projectile_front, ground_area and spark,
// adapted for a pooled canvas quad spanning the caster and target.
shader_type canvas_item;
render_mode unshaded, blend_add;

uniform sampler2D noise_tex : repeat_enable;
uniform float progress = 0.0;
uniform float intensity = 1.0;
uniform float seed = 0.0;
uniform vec4 tint : source_color = vec4(0.68, 0.32, 1.0, 1.0);
uniform vec2 travel = vec2(0.0, 0.24);
uniform float extent = 1.0;

float missile(vec2 p, float t) {
	float radius = 1.0 - length(p);
	float angle = atan(p.x, p.y + 0.0001) / PI;
	float n = texture(noise_tex, vec2(radius * 0.5 - t + seed, angle)).r;
	return clamp(3.0 * radius - (1.0 - n), 0.0, 1.0);
}

void fragment() {
	float t = progress;
	vec2 p = (UV - 0.5 + travel * 0.5) * extent;
	p = (floor(p * 220.0) + 0.5) / 220.0;
	float phase = smoothstep(0.24, 1.0, t);
	float charge = smoothstep(0.0, 0.28, t);
	float radius = length(p) / (0.08 + 0.18 * charge);
	float wave = max(sin(radius * TAU * 4.0 - t * 9.0) - radius, 0.0);
	float value = floor(wave * 6.0) / 5.0 * (1.0 - phase);
	vec2 path = travel * extent;
	vec2 head = path * phase;
	float size = 0.04 + 0.064 * charge + 0.045 * phase;
	value += missile((p - head) / size, t);
	for (int i = 1; i <= 5; i++) {
		float f = float(i) / 6.0;
		vec2 tail = path * smoothstep(0.24, 1.0, t - f * 0.38);
		value += missile((p - tail) / (size * (1.0 - f)), t) * 0.42 * (1.0 - f);
	}
	for (int i = 0; i < 8; i++) {
		float a = float(i) * TAU / 8.0 + t * 3.0;
		vec2 spark = vec2(cos(a), sin(a)) * (0.2 - phase * 0.12);
		value += max(1.0 - length(p - spark) / 0.018, 0.0) * (1.0 - phase);
	}
	value = floor(clamp(value, 0.0, 1.0) * 7.0) / 7.0;
	vec3 color = mix(tint.rgb, vec3(1.0), value * value * 0.72);
	COLOR = vec4(color * intensity, sqrt(value) * charge * (1.0 - smoothstep(0.9, 1.0, t)));
}
