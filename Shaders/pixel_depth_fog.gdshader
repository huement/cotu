// res://Shaders/pixel_depth_fog.gdshader
// Configurable retro pixel-art depth + ground-mist + torch-cut fog shader.
// Uses pure alpha blending (no screen_texture copy) so the sky, clouds, moon,
// and lightning flashes remain 100% visible in GL Compatibility, Mobile, and Forward+.
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

group_uniforms fog_distance;
uniform bool fog_enabled = true;
uniform vec4 fog_color : source_color = vec4(0.34, 0.40, 0.38, 1.0);
uniform vec4 fog_far_color : source_color = vec4(0.45, 0.50, 0.49, 1.0);
uniform float fog_start : hint_range(0.0, 40.0, 0.25) = 4.0;
uniform float fog_end : hint_range(1.0, 80.0, 0.5) = 26.0;
uniform float fog_density : hint_range(0.0, 2.0, 0.02) = 0.88;
uniform float affect_sky : hint_range(0.0, 1.0, 0.05) = 0.15;

group_uniforms ground_mist;
uniform float ground_mist_strength : hint_range(0.0, 1.0, 0.02) = 0.65;
uniform float ground_mist_height : hint_range(-5.0, 10.0, 0.1) = 1.45;
uniform float ground_mist_falloff : hint_range(0.1, 6.0, 0.05) = 1.35;
uniform vec4 mist_color : source_color = vec4(0.54, 0.60, 0.56, 1.0);
uniform float mist_noise_scale : hint_range(0.05, 2.0, 0.02) = 0.24;
uniform float mist_scroll_speed : hint_range(0.0, 2.0, 0.02) = 0.20;

group_uniforms pixel_style;
uniform float pixel_rows : hint_range(60.0, 360.0, 1.0) = 180.0;
uniform float fog_steps : hint_range(2.0, 32.0, 1.0) = 8.0;
uniform float dither_strength : hint_range(0.0, 1.0, 0.02) = 0.55;

group_uniforms torch_cut;
uniform float torch_active : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float torch_cut_range : hint_range(2.0, 35.0, 0.5) = 15.0;
uniform float torch_cut_strength : hint_range(0.0, 1.0, 0.02) = 0.72;
uniform float torch_cone_cos : hint_range(0.0, 0.99, 0.01) = 0.55;
uniform float torch_flicker : hint_range(0.7, 1.3, 0.01) = 1.0;
uniform vec3 torch_warm_tint : source_color = vec3(1.0, 0.76, 0.48);

group_uniforms weather_tint;
uniform float storm_amount : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec3 storm_fog_tint : source_color = vec3(0.20, 0.25, 0.30);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float bayer4x4(vec2 cell) {
	int x = int(mod(cell.x, 4.0));
	int y = int(mod(cell.y, 4.0));
	int idx = y * 4 + x;
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.62 * value_noise(p);
	v += 0.38 * value_noise(p * 2.13 + vec2(7.3, -4.1));
	return v;
}

void fragment() {
	if (!fog_enabled || fog_density <= 0.001) {
		discard;
	}

	// Snap fog calculation to a crisp pixel-art grid
	float aspect = VIEWPORT_SIZE.x / max(VIEWPORT_SIZE.y, 1.0);
	vec2 grid = vec2(max(1.0, floor(pixel_rows * aspect)), pixel_rows);
	vec2 px_cell = floor(SCREEN_UV * grid);
	vec2 snapped_uv = (px_cell + 0.5) / grid;

	float raw_depth = texture(depth_texture, snapped_uv).r;
	bool is_sky = false;

	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(snapped_uv * 2.0 - 1.0, raw_depth * 2.0 - 1.0);
	is_sky = raw_depth >= 0.9999;
	#else
	vec3 ndc = vec3(snapped_uv * 2.0 - 1.0, raw_depth);
	is_sky = raw_depth <= 0.0001;
	#endif

	if (is_sky && affect_sky <= 0.001) {
		discard;
	}

	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= max(view_pos.w, 0.00001);
	float linear_dist = length(view_pos.xyz);

	vec4 world_pos = INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0);

	// 1. Distance fog factor (for sky, only softly haze the lower horizon so clouds & lightning stay clear)
	float dist_t = 0.0;
	if (!is_sky) {
		float denom = max(0.01, fog_end - fog_start);
		dist_t = clamp((linear_dist - fog_start) / denom, 0.0, 1.0);
		dist_t = clamp(pow(dist_t, 0.9) * fog_density, 0.0, 1.0);
	} else {
		vec3 world_dir = normalize((INV_VIEW_MATRIX * vec4(view_pos.xyz, 0.0)).xyz);
		float horizon_band = 1.0 - smoothstep(0.0, 0.28, max(0.0, world_dir.y));
		dist_t = clamp(affect_sky * horizon_band * fog_density, 0.0, 1.0);
	}

	// 2. Drifting low-lying ground mist (works indoors AND outdoors)
	float mist_t = 0.0;
	if (!is_sky && ground_mist_strength > 0.001) {
		float height_band = clamp((ground_mist_height - world_pos.y) / max(0.05, ground_mist_falloff), 0.0, 1.0);
		if (height_band > 0.001) {
			vec2 drift_uv = world_pos.xz * mist_noise_scale + vec2(TIME * mist_scroll_speed, TIME * mist_scroll_speed * 0.55);
			float wisp = fbm2(drift_uv);
			float near_fade = smoothstep(0.8, 3.6, linear_dist);
			mist_t = height_band * smoothstep(0.28, 0.88, wisp) * ground_mist_strength * near_fade;
		}
	}

	// 3. Torchlight fog cut-through (warm beam parts the fog ahead of the camera)
	float torch_clear = 0.0;
	if (!is_sky && torch_active > 0.001 && torch_cut_strength > 0.001) {
		vec3 view_dir = normalize(view_pos.xyz);
		float cone_dot = clamp(-view_dir.z, 0.0, 1.0);
		float cone_mask = smoothstep(torch_cone_cos, min(0.999, torch_cone_cos + 0.35), cone_dot);
		float close_glow = 1.0 - smoothstep(1.5, 5.5, linear_dist);
		float beam_falloff = 1.0 - smoothstep(1.0, torch_cut_range * torch_flicker, linear_dist);
		torch_clear = max(cone_mask * beam_falloff, close_glow * 0.55) * torch_active * torch_cut_strength;
	}

	float combined_fog = clamp(max(dist_t, mist_t) * (1.0 - torch_clear), 0.0, 1.0);
	if (combined_fog <= 0.002) {
		discard;
	}

	// 4. Retro Bayer dithering + quantized banding
	float bayer = bayer4x4(px_cell) - 0.5;
	float dithered = clamp(combined_fog + (bayer * dither_strength) / max(2.0, fog_steps), 0.0, 1.0);
	float quantized = floor(dithered * fog_steps + 0.5) / fog_steps;
	if (quantized <= 0.001) {
		discard;
	}

	// Blend fog near/far colors + ground mist tint + subtle storm darkening + warm torch scatter
	vec3 base_fog_col = mix(fog_color.rgb, fog_far_color.rgb, dist_t);
	float mist_ratio = clamp(mist_t / max(0.001, max(dist_t, mist_t)), 0.0, 1.0);
	vec3 final_fog_col = mix(base_fog_col, mist_color.rgb, mist_ratio * 0.65);

	if (storm_amount > 0.01) {
		final_fog_col = mix(final_fog_col, storm_fog_tint, storm_amount * 0.45);
	}

	if (torch_clear > 0.01) {
		final_fog_col = mix(final_fog_col, final_fog_col + torch_warm_tint * 0.14, torch_clear);
	}

	ALBEDO = final_fog_col;
	ALPHA = quantized;
}
