// res://Shaders/environment/pixel_grass.gdshader
// Pixel-art grass sprites for GrassScatter (Scripts/Environment/grass_scatter.gd).
//
// One MultiMesh draws every grass sprite in a level with one QuadMesh (bottom-anchored, 0..h in Y).
// Each instance picks its sprite from a horizontal atlas (resources/grass/pixel_grass_atlas.png).
// Per-instance INSTANCE_CUSTOM:
//   x = atlas cell index (0..atlas_cells-1)
//   y = horizontal flip (< 0 = mirrored)
//   z = wind phase (radians)
//   w = tint step (-1, 0, +1: one shade darker / normal / lighter)
//
// Look:
//   - Y-axis billboards (Doom / Daggerfall style): the sprite always faces the camera, so the pixel
//     grid is never sheared or seen edge-on, which is what made the old 3D tufts read as "not pixel art".
//   - Nearest-filtered, hard alpha cut, no mipmaps: crisp pixels at any distance.
//   - Wind is stop-motion: time is quantised to wind_fps and the top of the sprite moves in whole
//     sprite pixels, like hand-animated frames.
//   - Lit with an up-facing normal, so grass shades exactly like the ground it stands on.
//   - Far sprites fade out with an ordered (Bayer) dither instead of alpha blending.
// GL Compatibility safe (GLSL ES 3.0).
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
/** Number of sprite cells across the atlas. */
uniform int atlas_cells : hint_range(1, 32) = 8;
/** Pixels per atlas cell side (used to snap wind to whole pixels). */
uniform float sprite_px : hint_range(4.0, 128.0, 1.0) = 32.0;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;

group_uniforms wind;
/** Sway at the sprite's top, in sprite pixels. 0 = still. */
uniform float wind_px : hint_range(0.0, 4.0, 0.5) = 1.0;
uniform float wind_speed : hint_range(0.0, 8.0, 0.05) = 1.6;
/** Animation frames per second for the stepped sway. */
uniform float wind_fps : hint_range(1.0, 30.0, 1.0) = 6.0;
/** How much neighbouring sprites share a gust (world-space wave). */
uniform float gust_scale : hint_range(0.0, 2.0, 0.01) = 0.35;

group_uniforms colour;
/** Brightness change for one tint step (instance custom w). */
uniform float tint_step : hint_range(0.0, 0.5, 0.01) = 0.1;
uniform float frost_amount = 0.0;
uniform float brightness : hint_range(0.0, 2.0, 0.01) = 1.0;

group_uniforms distance_fade;
/** Distance (m) where the dithered fade begins and where sprites are fully gone. fade_end <= 0 disables. */
uniform float fade_start : hint_range(0.0, 200.0, 0.5) = 22.0;
uniform float fade_end : hint_range(0.0, 200.0, 0.5) = 30.0;
group_uniforms;

varying float v_cell;
varying float v_tint;

float pgr_bayer2(vec2 a) {
	a = floor(a);
	return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float pgr_bayer4(vec2 a) {
	return pgr_bayer2(0.5 * a) * 0.25 + pgr_bayer2(a);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = vec3(cam.x - origin.x, 0.0, cam.z - origin.z);
	float len_tc = length(to_cam);
	to_cam = len_tc > 1e-4 ? to_cam / len_tc : vec3(0.0, 0.0, 1.0);
	vec3 right = vec3(to_cam.z, 0.0, -to_cam.x);

	// Height fraction from UV (QuadMesh: UV.y = 0 at the top edge).
	float h = 1.0 - UV.y;
	float quad_w = 2.0 * max(abs(VERTEX.x), 1e-4);

	// Stop-motion sway: quantised time, whole-pixel offset at the top.
	float t = floor(TIME * wind_fps) / wind_fps;
	float wave = sin(t * wind_speed + INSTANCE_CUSTOM.z + (origin.x + origin.z) * gust_scale);
	float sway_px = floor(wave * wind_px + 0.5);
	float px_m = quad_w * sx / sprite_px;
	float sway = sway_px * px_m * h;

	vec3 world = origin + right * (VERTEX.x * sx + sway) + vec3(0.0, VERTEX.y * sy, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);

	float u = INSTANCE_CUSTOM.y < 0.0 ? 1.0 - UV.x : UV.x;
	UV = vec2(u, UV.y);
	v_cell = floor(INSTANCE_CUSTOM.x + 0.5);
	v_tint = brightness * (1.0 + INSTANCE_CUSTOM.w * tint_step);
}

void fragment() {
	float cells = float(max(atlas_cells, 1));
	// Clamp inside the cell so a nearest sample never bleeds into the neighbour sprite.
	float half_px = 0.5 / sprite_px;
	vec2 uv = vec2((clamp(UV.x, half_px, 1.0 - half_px) + v_cell) / cells, clamp(UV.y, half_px, 1.0 - half_px));
	vec4 c = texture(atlas, uv);
	if (c.a < alpha_cut) {
		discard;
	}
	if (fade_end > 0.0) {
		float d = length(VERTEX);
		float f = clamp((d - fade_start) / max(fade_end - fade_start, 1e-3), 0.0, 1.0);
		// Bayer values are in [0, 1): f = 0 keeps every pixel, f = 1 drops every pixel.
		if (f > pgr_bayer4(floor(FRAGCOORD.xy / 2.0))) {
			discard;
		}
	}
	vec3 frost = vec3(c.g * .37, c.g * .88, c.g * 1.55);
	ALBEDO = mix(c.rgb, frost, frost_amount) * v_tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
