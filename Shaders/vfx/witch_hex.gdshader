// Adapted from the supplied BinbunVFX Vol. 2 RetroMagicFX projectile_front,
// hit, pixel_ring and ground_area shaders for Shards' screen-space effect pool.
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D noise_tex : repeat_enable;
uniform float progress = 0.0;
uniform float intensity = 1.0;
uniform float seed = 0.0;
uniform bool poison = false;
uniform vec4 tint : source_color = vec4(0.1, 0.52, 1.0, 1.0);
uniform vec4 secondary : source_color = vec4(0.8, 1.0, 1.0, 1.0);

float projectile(vec2 p, float t) {
	float radius = 1.0 - length(p);
	float angle = atan(p.x, p.y + 0.0001) / PI;
	float n = texture(noise_tex, vec2(radius * 0.5 + seed - t, angle)).r;
	return clamp(3.0 * radius - (1.0 - n), 0.0, 1.0);
}

void fragment() {
	float t = progress;
	vec2 p = (floor(UV * 160.0) + 0.5) / 80.0 - 1.0;
	float cast = smoothstep(0.0, 0.44, t);
	float burst = smoothstep(0.38, 1.0, t);
	p.y += 0.18 * (1.0 - cast) - 0.17 * burst;
	float r = length(p);
	float angle = atan(p.x, p.y);
	float fade = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.65, 1.0, t));
	float radius = r / (0.11 + 0.24 * cast + 0.59 * burst);
	float twist = poison ? 5.0 * radius : 0.0;
	float streaks = sin(angle * (poison ? 5.0 : 6.0) + twist - t * 7.0)
		+ sin(angle * (poison ? 7.0 : 12.0) + twist - t * 3.5);
	float decay = clamp(burst * 1.4 - radius, 0.0, 1.0);
	float hit = clamp(streaks + (1.0 - radius) * 2.0 - radius - decay * 6.0, 0.0, 1.0);
	float wave = sin((radius + 1.0 - burst) * PI * 1.3 - PI);
	float ring = smoothstep(0.08, 0.4, wave * max(1.0 - radius * radius, 0.0));
	float orb = projectile(p / (0.07 + 0.18 * cast), t) * (1.0 - smoothstep(0.4, 0.61, t));
	float sigil = max(sin(r * TAU * 12.0 - t * 15.0) - r - 0.3, 0.0);
	float value = max(orb, max(hit * cast, ring * 0.6)) + sigil * (1.0 - burst);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * TAU / 6.0 + t * (poison ? 4.0 : 1.0);
		vec2 dir = vec2(cos(a), sin(a));
		vec2 local = p - dir * (0.2 - 0.11 * cast + 0.74 * burst);
		if (poison) {
			value += projectile(local / (0.085 + 0.07 * burst), t);
		} else {
			float shard = abs(dot(local, dir)) * 7.0 + abs(dot(local, vec2(-dir.y, dir.x))) * 25.0;
			value += 1.0 - step(1.0, shard);
		}
	}
	value = floor(clamp(value, 0.0, 1.0) * 6.0) / 6.0;
	vec3 color = mix(tint.rgb, secondary.rgb, value * value);
	COLOR = vec4(color * intensity, fade * sqrt(value));
}
