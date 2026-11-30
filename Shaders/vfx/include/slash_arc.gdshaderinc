// res://Shaders/vfx/include/slash_arc.gdshaderinc
// Crescent melee arc: the blade edge sweeps along a circular arc, then the trail erodes away.
#include "res://Shaders/vfx/include/vfx_common.gdshaderinc"

uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Glow / trail colour
uniform vec4 tint : source_color = vec4(0.85, 0.92, 1.0, 1.0);
// Hot edge colour
uniform vec4 secondary : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
// Arc radius, fraction of quad half-size
uniform float radius : hint_range(0.2, 0.95) = 0.72;
// Angular span of the swing
uniform float arc_degrees : hint_range(30.0, 300.0) = 150.0;
// Rotation of the whole arc (0 = centred on the top)
uniform float angle_degrees : hint_range(-180.0, 180.0) = 20.0;
// Max thickness of the crescent at its middle
uniform float thickness : hint_range(0.01, 0.4) = 0.13;
// Portion of the animation spent drawing the swing
uniform float draw_portion : hint_range(0.05, 0.9) = 0.35;
// 1 = sweep clockwise, -1 = counter-clockwise (mirror for back-hand swings)
uniform float direction : hint_range(-1.0, 1.0) = 1.0;
// How fast the streak texture scrolls along the arc (arc-UV units per unit progress)
uniform float scroll_speed : hint_range(0.0, 60.0) = 18.0;
uniform float streak_density : hint_range(1.0, 80.0) = 30.0;
// Softness of the alpha-dissolve edge
uniform float dissolve_softness : hint_range(0.01, 0.5) = 0.12;
// White flash strength when the swing lands
uniform float hit_flash : hint_range(0.0, 1.5) = 0.45;
uniform float seed = 0.0;

vec4 vfx_slash_arc(vec2 uv) {
	float t = clamp(progress, 0.0, 1.0);
	if (t <= 0.0 || t >= 1.0) {
		return vec4(0.0);
	}
	vec2 p = (uv - 0.5) * 2.0;
	p.x *= direction >= 0.0 ? 1.0 : -1.0;
	// Rotate so the arc's middle points up (-y is up on canvas uv)
	p = vfx_rotate(p, -radians(angle_degrees));
	float r = length(p);
	float span = radians(arc_degrees);
	// Angle measured from straight up, growing clockwise on screen
	float ang = atan(p.x, -p.y);
	float s = (ang + span * 0.5) / span; // 0..1 along the arc

	if (s < 0.0 || s > 1.0) {
		return vec4(0.0);
	}

	float draw_t = clamp(t / draw_portion, 0.0, 1.0);
	float head = vfx_ease_out(draw_t) * 1.08;
	float tail = smoothstep(draw_portion * 0.6, 1.0, t) * 1.08;
	float drawn = smoothstep(head, head - 0.06, s) * smoothstep(tail - 0.08, tail, s);

	// Crescent: thicker in the middle, sharp at both tips, a bit thicker near the head
	float taper = pow(sin(VFX_PI * s), 0.8);
	float head_boost = 1.0 + 0.6 * exp(-pow((s - head) * 8.0, 2.0)) * (1.0 - draw_t * 0.5);
	float w = thickness * taper * head_boost;
	// Offset inner edge: blade hugs the outer radius
	float across = (radius - r) / max(w, 0.0001); // 0 at outer edge, 1 at inner edge
	float band = smoothstep(-0.15, 0.05, across) * smoothstep(1.0, 0.35, across);
	float edge = smoothstep(0.35, 0.0, abs(across - 0.08));

	// UV-scrolling speed streaks: the arc's (s, across) space is its UV; streaks scroll along s
	vec2 arc_uv = vec2(s, across);
	float streak = vfx_noise_tex(vec2(arc_uv.x * streak_density - t * scroll_speed + seed * 5.0, arc_uv.y * 2.5));
	band *= 0.7 + 0.45 * streak;

	float fade = 1.0 - smoothstep(draw_portion, 1.0, t);
	// Hit flash right as the swing completes
	float flash = exp(-pow((t - draw_portion) * 10.0, 2.0)) * hit_flash * smoothstep(0.0, 0.1, taper);

	// Alpha dissolve: noise threshold sweeps up after the swing lands, with a hot burning edge
	float dis = mix(-0.2, 1.05, smoothstep(draw_portion, 1.0, t));
	float dn = vfx_noise_tex(vec2(arc_uv.x * 14.0 + seed, arc_uv.y * 3.0 - t * scroll_speed * 0.25));
	float keep = smoothstep(dis, dis + dissolve_softness, dn);
	float burn = smoothstep(dis + dissolve_softness * 2.0, dis + dissolve_softness, dn) * keep * step(0.0, dis);

	vec3 col = mix(tint.rgb, secondary.rgb, clamp(edge * 1.2 + burn + flash, 0.0, 1.0));
	float a = clamp((band * 0.85 + edge) * drawn * mix(0.55, 1.0, fade) + flash * band, 0.0, 1.0);
	a *= keep;
	return vec4(col * intensity, clamp(a * min(intensity, 1.0), 0.0, 1.0));
}
