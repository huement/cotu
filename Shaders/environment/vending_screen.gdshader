// res://Shaders/environment/vending_screen.gdshader
// Glowing, flickering "screen" for the keypad planes on the vending machine
// (KeypadTop / KeypadBottom in resources/Objects/rusted_vending.glb).
//
// The planes sit just in front of the painted keypad, so this shader is ADDITIVE and unshaded:
// it brightens and tints what is behind it instead of covering it, so the keypad stays readable.
// Brightness comes from `power`, which VendingScreenGlow.gd drives every frame (hum, random
// stutters and short blackouts) and keeps in sync with the machine's OmniLight3D.
// Values above 1.0 also bloom when a WorldEnvironment has glow enabled.
// GL Compatibility safe (GLSL ES 3.0).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

/** Screen tint. */
uniform vec4 screen_color : source_color = vec4(0.25, 1.0, 0.82, 1.0);
/** Overall brightness at full power. */
uniform float intensity : hint_range(0.0, 4.0, 0.01) = 0.55;
/** Current flicker level, 0 = off, 1 = normal. Set by VendingScreenGlow.gd. */
uniform float power : hint_range(0.0, 2.0, 0.01) = 1.0;
/** Number of horizontal scanlines across the plane (0 = none). */
uniform float scanline_count : hint_range(0.0, 200.0, 1.0) = 48.0;
/** How dark the gaps between scanlines get. */
uniform float scanline_strength : hint_range(0.0, 1.0, 0.01) = 0.35;
/** Scanline crawl speed (lines per second). */
uniform float scanline_speed : hint_range(-20.0, 20.0, 0.1) = 2.0;
/** Brightness of the thin bar that rolls down the screen now and then. */
uniform float roll_bar_strength : hint_range(0.0, 2.0, 0.01) = 0.6;
/** Seconds for the roll bar to travel top to bottom. */
uniform float roll_bar_period : hint_range(0.5, 20.0, 0.1) = 3.5;
/** Soft dark edge so the glow reads as a lit panel, not a flat sticker. */
uniform float edge_softness : hint_range(0.0, 0.5, 0.01) = 0.12;
/** Extra brightness at the plane's centre. */
uniform float center_boost : hint_range(0.0, 2.0, 0.01) = 0.35;

void fragment() {
	vec2 uv = UV;

	// Rounded-rectangle edge falloff.
	vec2 edge = min(uv, 1.0 - uv);
	float frame = edge_softness > 0.0 ? smoothstep(0.0, edge_softness, min(edge.x, edge.y)) : 1.0;

	// Scanlines that slowly crawl.
	float lines = 1.0;
	if (scanline_count > 0.0) {
		float s = sin((uv.y * scanline_count + TIME * scanline_speed) * 6.2831853);
		lines = 1.0 - scanline_strength * (0.5 + 0.5 * s);
	}

	// Thin bright bar rolling down the screen.
	float bar_pos = fract(TIME / roll_bar_period);
	float bar = exp(-pow((uv.y - bar_pos) * 18.0, 2.0)) * roll_bar_strength;

	// Hot centre.
	float d = length(uv - 0.5) * 1.41421356;
	float centre = 1.0 + center_boost * (1.0 - d * d);

	float glow = intensity * power * frame * (lines * centre + bar);
	ALBEDO = screen_color.rgb * glow;
}
