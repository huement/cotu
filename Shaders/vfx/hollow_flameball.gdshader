shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;

group_uniforms Color;
uniform vec3 primary_color : source_color;
uniform vec3 secondary_color : source_color;
uniform vec3 tertiary_color : source_color;
uniform float emission = 2.0;

group_uniforms Noise;
uniform sampler2D noise_texture;
uniform vec2 noise_scale = vec2(1.0);
uniform vec2 noise_scroll = vec2(0.0, 0.5);
uniform float noise_shape : hint_range(0.0, 8.0, 0.1) = 1.0;

group_uniforms Shape;
uniform int pixel_scale : hint_range(4, 128, 1) = 16;
uniform vec2 effect_scale = vec2(1.0, 1.0);
uniform vec2 effect_scale_mult = vec2(1.0, 1.0);

uniform float open_amount : hint_range(0.0, 1.0, 0.05) = 1.0;

void vertex(){
	float wave = sin(UV.y * TAU + TIME * PI);

	VERTEX.xz *= 1.0 + wave * 0.2;
}

void fragment() {
	vec2 base_uv = UV * vec2(2.0, 1.0);
	vec2 uv = floor(base_uv * (float(pixel_scale) * vec2(effect_scale.y, effect_scale.x)) * effect_scale_mult) / (float(pixel_scale) * vec2(effect_scale.y, effect_scale.x) * effect_scale_mult - 1.0);

	// noise
	vec2 noise_uv = (uv * noise_scale + (noise_scroll * TIME));
	float noise = texture(noise_texture, noise_uv).r;
	noise = pow(noise, noise_shape);

	// value
	float mask = smoothstep(0.1, 0.8, uv.y);

	float value = clamp(mask - (1.0 - noise) + (mask) - (1.0 - open_amount) * 2.0, 0.0, 1.0);
	value = clamp(value, 0.0, 1.0);

	// color
	vec3 color = mix(secondary_color, primary_color, value);
	color = mix(tertiary_color, color, mask);

	// A head-on shot needs a bright core and a contrasting rim against daylight.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float band = floor(clamp(facing + (noise - .5) * .46, 0., 1.) * 5.) / 5.;
	ALBEDO = mix(tertiary_color, color * emission, band * band);

	float alpha = value;

	ALPHA = alpha;
}
