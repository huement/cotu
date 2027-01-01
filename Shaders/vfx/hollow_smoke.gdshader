shader_type spatial;

group_uniforms Color;
uniform vec3 smoke_primary_color : source_color;
uniform vec3 smoke_secondary_color : source_color;

group_uniforms Noise;
uniform sampler2D smoke_noise_texture;
uniform vec2 smoke_noise_scale = vec2(1.0);
uniform vec2 smoke_noise_scroll = vec2(0.0, 0.5);
uniform float smoke_noise_shape : hint_range(0.0, 8.0, 0.1) = 1.0;

group_uniforms Shape;
uniform int pixel_scale : hint_range(4, 128, 1) = 16;
uniform vec2 effect_scale = vec2(1.0, 1.0);
uniform vec2 effect_scale_mult = vec2(1.0, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			MAIN_CAM_INV_VIEW_MATRIX[0],
			MAIN_CAM_INV_VIEW_MATRIX[1],
			MAIN_CAM_INV_VIEW_MATRIX[2],
			MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = floor(UV * (float(pixel_scale)) * effect_scale_mult) / (float(pixel_scale) * effect_scale_mult - 1.0);
	vec2 pos = uv * 2.0 - 1.0;

	float radius = 1.0 - length(pos);

	// noise
	vec2 noise_uv = (uv * smoke_noise_scale + (smoke_noise_scroll * TIME)) + COLOR.r;
	float noise = texture(smoke_noise_texture, noise_uv).r;
	noise = pow(noise, smoke_noise_shape);

	// value
	float decay = abs((1.0 - COLOR.a) * 2.0 - 1.0);

	float value = radius - (1.0 - noise) + radius;
	value = max(value / 2.0 - decay, 0.0);

	// color

	vec3 color = mix(smoke_secondary_color, smoke_primary_color, pow(COLOR.a, 2.0));

	ALBEDO = color;

	float alpha = floor(value * 6.0) / 5.0;
	ALPHA = alpha;


	// normal
	float z = radius;
	vec3 n = normalize(vec3(pos.x, -pos.y, z));

	NORMAL = n;
}
