// res://Shaders/environment/pixel_ground.gdshaderinc
// Shared body of the pixel-art ground shader. Included by:
//   pixel_ground.gdshader         (opaque floor tiles)
//   pixel_ground_cutout.gdshader  (same, plus alpha scissor for path decals)
//
// Pipeline per fragment (all in a stable "art texel" grid, so nothing swims with the camera):
//   1. Pick the anchor space (mesh UV = default, or world XZ) and snap to the art texel grid:
//      texel = floor(uv * texels_per_tile), sampled at the texel centre.
//   2. Sample the source albedo at the texel centre (prefiltered via mip chain or N x N taps).
//   3. Boost detail contrast around the texture's average colour, add per-texel value noise.
//   4. Ordered Bayer dither (4x4 / 8x8) keyed to the integer texel coordinate.
//   5. Quantise: posterize (per-channel steps), nearest palette colour in OKLab (palette strip
//      texture / LUT or uniform colour list) dithered toward the best partner colour, or both.
// Lighting is untouched: the result goes to ALBEDO, the engine lights it as usual.
//
// Compatibility renderer: only GLSL ES 3.0 features; the Bayer matrices are computed with
// float math (no bit ops / integer arrays).

group_uniforms albedo;
/** Tint multiplied with the texture (or the flat colour when no texture is used). */
uniform vec4 albedo_color : source_color = vec4(1.0);
/** Source ground texture (e.g. resources/Textures/grass_green.png). */
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
/** Off = flat albedo_color only (for the Kenney nature tiles, which have no textures). */
uniform bool use_albedo_texture = true;
/** Texture copies per tile (1 = one 256 px texture per 2 m GridMap cell, like M_Grass*). */
uniform float texture_repeats_per_tile : hint_range(0.25, 8.0, 0.25) = 1.0;

group_uniforms pixel_grid;
/** 0 = Mesh UV (default): texel = floor(uv * uv_scale * texels_per_tile), so pieces sharing a UV layout stay on the same
    UV texel grid. 1 = World XZ: grid from world position, aligned across meshes whose UVs do NOT share a layout
    (the Kenney knature tiles / path_wood*.glb). See README "Alignment". */
uniform int snap_space : hint_enum("Mesh UV", "World XZ") = 0;
/** Art texels across one tile (= pixel_density per UV unit in Mesh UV mode). Keep integer (and the same on every ground material) so tile edges land on texel edges. */
uniform float texels_per_tile : hint_range(2.0, 256.0, 1.0) = 32.0;
/** World size of one tile in metres (GridMap cell_size * cell_scale of the mesh = 2 m). World XZ only. */
uniform float tile_size_m : hint_range(0.25, 16.0, 0.25) = 2.0;
/** World-space anchor of the texel grid (metres). GridMap cells start at multiples of tile_size_m, so 0,0 is aligned. */
uniform vec2 world_anchor = vec2(0.0, 0.0);
/** Mesh UV only: multiplies UV so one tile = 1.0 (PlaneMesh UV spans 0..1 per tile, so 1,1). */
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform vec2 uv_offset = vec2(0.0, 0.0);
/** World XZ only: project steep faces (path bevels, banks) on XY / ZY instead of smearing XZ. */
uniform bool side_projection = true;
/** 0 = point (1 tap at texel centre), 1 = mip box filter (1 tap, best when texels_per_tile is a power of two), 2 = N x N supersample. */
uniform int prefilter : hint_enum("Point", "Mip box", "Supersample") = 1;
/** Taps per axis for Supersample. */
uniform int supersample_taps : hint_range(1, 4) = 2;

group_uniforms stylise;
/** Scales each texel's deviation from the texture's average colour (source grass textures are very low contrast). */
uniform float detail_contrast : hint_range(0.0, 8.0, 0.05) = 2.0;
/** Per-texel random brightness variation (stable, keyed to the texel coordinate). */
uniform float texel_noise : hint_range(0.0, 0.5, 0.005) = 0.06;
uniform float brightness : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float saturation : hint_range(0.0, 2.0, 0.01) = 1.0;

group_uniforms dither;
/** 0 = 4x4 Bayer, 1 = 8x8 Bayer. */
uniform int bayer_size : hint_enum("4x4", "8x8") = 0;
/** 0 = no dither (hard bands), 1 = full ordered dither. */
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 0.5;
/** Dither cell size in art texels (1 = per texel; 2 = chunkier pattern). */
uniform float dither_scale : hint_range(1.0, 8.0, 1.0) = 1.0;

group_uniforms palette;
/** 0 = posterize (per-channel colour steps), 1 = palette strip texture (LUT), 2 = palette_colors uniform list,
    3 = posterize then palette texture (coarse steps first, then snap to the palette). */
uniform int palette_mode : hint_enum("Posterize", "Palette texture", "Palette colours", "Posterize + palette") = 1;
/** Posterize modes: levels per channel (in sRGB space). */
uniform float color_steps : hint_range(2.0, 32.0, 1.0) = 6.0;
/** 1 x N palette strip, nearest filtered (e.g. palettes/forest_20.png). */
uniform sampler2D palette_texture : source_color, filter_nearest, repeat_disable;
/** Colours in palette_texture (its width). */
uniform int palette_size : hint_range(2, 64) = 20;
/** Palette colours mode: up to 8 colours, first palette_color_count are used. */
uniform vec4 palette_colors[8] : source_color;
uniform int palette_color_count : hint_range(2, 8) = 4;
/** 0 = snap to palette exactly; values toward 1 blend back to the unquantised colour (debug / softening). */
uniform float palette_blend : hint_range(0.0, 1.0, 0.01) = 0.0;

group_uniforms surface;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.15;
#ifdef PIXEL_GROUND_ALPHA_SCISSOR
/** Pixels whose (texel-snapped) alpha is below this are discarded. */
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.5;
#endif
group_uniforms;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

// ---------------------------------------------------------------- helpers

// Float-only ordered Bayer matrices (values in [0,1), period 2 / 4 / 8 on integer inputs).
float pg_bayer2(vec2 a) {
	a = floor(a);
	return fract(a.x * 0.5 + a.y * a.y * 0.75);
}

float pg_bayer4(vec2 a) {
	return pg_bayer2(0.5 * a) * 0.25 + pg_bayer2(a);
}

float pg_bayer8(vec2 a) {
	return pg_bayer4(0.5 * a) * 0.25 + pg_bayer2(a);
}

// Stable hash of an integer-valued texel coordinate -> [0,1).
float pg_hash(vec2 p) {
	p = mod(p, 4096.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float pg_cbrt(float x) {
	return sign(x) * pow(abs(x), 1.0 / 3.0);
}

// Linear sRGB -> OKLab (perceptual space for nearest-colour matching).
vec3 pg_linear_to_oklab(vec3 c) {
	float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
	float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
	float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
	l = pg_cbrt(l);
	m = pg_cbrt(m);
	s = pg_cbrt(s);
	return vec3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

vec3 pg_linear_to_srgb(vec3 c) {
	return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 pg_srgb_to_linear(vec3 c) {
	return pow(clamp(c, 0.0, 1.0), vec3(2.2));
}

vec4 pg_palette_entry(float i, float count) {
	if (palette_mode != 2) {
		return textureLod(palette_texture, vec2((i + 0.5) / count, 0.5), 0.0);
	}
	// palette_mode == 2: dynamic indexing of a uniform array is fine in GLSL ES 3.0.
	return palette_colors[int(i)];
}

// Palette quantisation in OKLab with ordered dithering between two colours:
//   c1 = nearest palette colour.
//   c2 = the palette colour whose segment c1..c2 passes closest to the input (i.e. the colour
//        that best cancels the residual), lightly penalised by distance so neighbours win.
//   The Bayer threshold picks c2 for the projected share t of texels. Choosing the partner by
//   residual direction (not plain "second nearest") keeps e.g. dirt dithering between browns
//   instead of picking up a random green that happens to be second closest.
vec3 pg_quantize_palette(vec3 col, float threshold) {
	float count = palette_mode == 2 ? float(palette_color_count) : float(palette_size);
	vec3 lab = pg_linear_to_oklab(col);
	float d1 = 1e9;
	vec3 c1 = col;
	vec3 lab1 = lab;
	for (int i = 0; i < 64; i++) {
		float fi = float(i);
		if (fi >= count) {
			break;
		}
		vec3 pc = pg_palette_entry(fi, count).rgb;
		vec3 pl = pg_linear_to_oklab(pc);
		vec3 dl = pl - lab;
		float d = dot(dl, dl);
		if (d < d1) {
			d1 = d;
			c1 = pc;
			lab1 = pl;
		}
	}
	vec3 residual = lab - lab1;
	if (dither_strength <= 0.0 || dot(residual, residual) < 1e-8) {
		return c1;
	}
	float best = 1e9;
	float t_best = 0.0;
	vec3 c2 = c1;
	for (int i = 0; i < 64; i++) {
		float fi = float(i);
		if (fi >= count) {
			break;
		}
		vec3 pc = pg_palette_entry(fi, count).rgb;
		vec3 dir = pg_linear_to_oklab(pc) - lab1;
		float len2 = dot(dir, dir);
		if (len2 < 1e-8) {
			continue;
		}
		float s = dot(residual, dir) / len2;
		if (s <= 0.0) {
			continue;
		}
		s = min(s, 1.0);
		vec3 miss = residual - dir * s;
		float score = dot(miss, miss) + 0.05 * len2;
		if (score < best) {
			best = score;
			t_best = s;
			c2 = pc;
		}
	}
	return threshold < t_best * dither_strength ? c2 : c1;
}

vec3 pg_quantize_steps(vec3 col, float threshold) {
	float levels = max(color_steps - 1.0, 1.0);
	vec3 s = pg_linear_to_srgb(col);
	vec3 offset = vec3((threshold - 0.5) * dither_strength);
	s = floor(s * levels + 0.5 + offset) / levels;
	return pg_srgb_to_linear(s);
}

// Pick the 2D anchor coordinate in "tile units" (1.0 = one tile).
vec2 pg_tile_coord(vec2 uv) {
	if (snap_space == 0) {
		return uv * uv_scale + uv_offset;
	}
	vec3 p = v_world_pos;
	vec2 proj = p.xz;
	if (side_projection) {
		vec3 n = abs(normalize(v_world_normal));
		if (n.y < 0.5) {
			proj = n.x > n.z ? vec2(p.z, -p.y) : vec2(p.x, -p.y);
		}
	}
	return (proj - world_anchor) / tile_size_m;
}

vec4 pg_sample_albedo(vec2 snapped_tile, float texel_size_tile) {
	vec2 tex_uv = snapped_tile * texture_repeats_per_tile;
	if (prefilter == 2) {
		vec4 acc = vec4(0.0);
		float n = float(clamp(supersample_taps, 1, 4));
		float span = texel_size_tile * texture_repeats_per_tile;
		for (int y = 0; y < 4; y++) {
			if (float(y) >= n) {
				break;
			}
			for (int x = 0; x < 4; x++) {
				if (float(x) >= n) {
					break;
				}
				vec2 o = (vec2(float(x), float(y)) + 0.5) / n - 0.5;
				acc += textureLod(albedo_texture, tex_uv + o * span, 0.0);
			}
		}
		return acc / (n * n);
	}
	float lod = 0.0;
	if (prefilter == 1) {
		vec2 tex_px = vec2(textureSize(albedo_texture, 0));
		// Source pixels covered by one art texel; its log2 is the mip whose texels match ours.
		float footprint = tex_px.x * texture_repeats_per_tile * texel_size_tile;
		lod = log2(max(footprint, 1.0));
	}
	return textureLod(albedo_texture, tex_uv, lod);
}

// ---------------------------------------------------------------- stages

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float tpt = max(texels_per_tile, 1.0);
	vec2 tile = pg_tile_coord(UV);
	vec2 texel = floor(tile * tpt);                 // integer art texel coordinate
	vec2 snapped = (texel + 0.5) / tpt;             // centre of that texel, tile units
	float texel_size = 1.0 / tpt;

	vec4 base = albedo_color;
	if (use_albedo_texture) {
		vec4 tex = pg_sample_albedo(snapped, texel_size);
		// Average colour of the whole texture = last mip level.
		vec2 tsz = vec2(textureSize(albedo_texture, 0));
		vec3 mean = textureLod(albedo_texture, vec2(0.5), log2(max(tsz.x, tsz.y))).rgb;
		vec3 detailed = mean + (tex.rgb - mean) * detail_contrast;
		base = vec4(max(detailed, vec3(0.0)) * albedo_color.rgb, tex.a * albedo_color.a);
	}

	vec3 col = base.rgb;
	col *= 1.0 + (pg_hash(texel) - 0.5) * 2.0 * texel_noise;
	col *= brightness;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = max(mix(vec3(luma), col, saturation), vec3(0.0));

	vec2 dcell = floor(texel / max(dither_scale, 1.0));
	float threshold = bayer_size == 1 ? pg_bayer8(dcell) : pg_bayer4(dcell);

	vec3 q;
	if (palette_mode == 0) {
		q = pg_quantize_steps(col, threshold);
	} else if (palette_mode == 3) {
		// Posterize first (no dither: threshold 0.5 = zero offset), then dither onto the palette.
		q = pg_quantize_palette(pg_quantize_steps(col, 0.5), threshold);
	} else {
		q = pg_quantize_palette(col, threshold);
	}
	ALBEDO = mix(q, col, palette_blend);
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
#ifdef PIXEL_GROUND_ALPHA_SCISSOR
	ALPHA = base.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
#endif
}
