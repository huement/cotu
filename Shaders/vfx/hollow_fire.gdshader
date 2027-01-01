shader_type spatial;
render_mode unshaded, blend_add;

group_uniforms Color;
uniform vec3 primary_color : source_color;
uniform vec3 secondary_color : source_color;
uniform vec3 tertiary_color : source_color;
uniform float emission = 2.0;
uniform float core_emission = 8.0;

group_uniforms Noise;
uniform sampler2D noise_texture;
uniform vec2 noise_scale = vec2(1.0);
uniform vec2 noise_scroll = vec2(0.0, 0.5);
uniform float noise_shape : hint_range(0.0, 8.0, 0.1) = 1.0;

group_uniforms Shape;
uniform float wave_frequency = 12.0;
uniform float wave_strength : hint_range(0.0, 1.0, 0.05) = 0.5;
uniform int pixel_scale : hint_range(4, 128, 1) = 16;
uniform vec2 effect_scale = vec2(0.8, 2.0);
uniform vec2 effect_scale_mult = vec2(1.0, 1.0);

uniform float open_amount : hint_range(0.0, 1.0, 0.05) = 1.0;

varying vec3 bb_normal;
varying vec2 view_scale;
varying vec2 center_offset;

vec2 sample_coords(vec2 pos) {
	vec2 half_size = view_scale * 0.5;
	vec2 to_pos = pos * half_size - center_offset;   // real units, measured from the offset center

	// distance from the center to the quad edge on whichever side this pixel is on
	vec2 extent = mix(half_size + center_offset, half_size - center_offset, step(0.0, to_pos));
	vec2 q = to_pos / max(extent, vec2(0.0001));

	return vec2(atan(q.x, q.y) / PI, 1.0 - length(q));
}

void vertex() {

	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			MAIN_CAM_INV_VIEW_MATRIX[0],
			MAIN_CAM_INV_VIEW_MATRIX[1],
			MAIN_CAM_INV_VIEW_MATRIX[2],
			MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);

	bb_normal = normalize(MAIN_CAM_INV_VIEW_MATRIX[2].xyz);
	view_scale = mix(effect_scale, vec2(effect_scale.x), abs(bb_normal.y));

	center_offset = mix(vec2(0.0, (effect_scale.y / 2.0) - effect_scale.x / 2.0), vec2(0.0), abs(bb_normal.y));

	VERTEX.xy *= view_scale;
	VERTEX.xy = mix(VERTEX.xy + center_offset, VERTEX.xy, abs(bb_normal.y));
}

void fragment() {
	// coords
	vec2 base_uv = UV - center_offset;
	vec2 uv = floor(base_uv * (float(pixel_scale) * view_scale) * effect_scale_mult) / (float(pixel_scale) * view_scale * effect_scale_mult - 1.0);
	uv = uv + center_offset;
	uv = uv + vec2(sin(uv.y * wave_frequency + TIME * 10.0) * 0.5 * wave_strength * pow(1.0 - uv.y, 2.0), 0.0);
	vec2 pos = uv * 2.0 - 1.0;

	vec2 coords1 = sample_coords(pos);

	vec2 noise_pos = pos * view_scale - center_offset;
	vec2 coords2 = vec2(atan(noise_pos.x, noise_pos.y)/PI, length(noise_pos));

	// noise
	float view_offset = (atan(bb_normal.x, bb_normal.z) / PI);

	vec2 noise_uv = (coords1 * noise_scale + (noise_scroll * TIME)) + vec2(view_offset, 0.0);
	float noise = texture(noise_texture, noise_uv).r;
	noise = pow(noise, noise_shape);

	// value
	float value =  (coords1.y) - (1.0 - noise) + (coords1.y);
	value = clamp(value - (1.0 - open_amount) * 2.0, 0.0, 1.0);

	//color
	vec3 color = mix(secondary_color, primary_color, value * max(1.0 - bb_normal.y, 0.0));
	color = mix(tertiary_color, color, uv.y);

	float base_emission = mix(emission, core_emission, pow(coords1.y, 4.0)  * max(1.0 - bb_normal.y, 0.0));

	ALBEDO = color * base_emission;

	float alpha = floor(value * 4.0) / 3.0;
	ALPHA = alpha;
}
