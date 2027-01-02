shader_type canvas_item;

uniform bool inactive = false;
uniform float shine_progress : hint_range(-0.5, 1.5) = -0.5;
uniform float shine_size : hint_range(0.01, 0.8) = 0.25;
uniform vec4 shine_color : source_color = vec4(1.0, 1.0, 0.8, 0.6);
uniform float damage_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 damage_flash_color : source_color = vec4(1.0, 0.1, 0.1, 0.85);
// Identity by default so a single texture sweeps as before. Sliced buttons
// remap each piece into the full control so one band crosses the whole button.
uniform vec2 shine_uv_scale = vec2(1.0, 1.0);
uniform vec2 shine_uv_offset = vec2(0.0, 0.0);

void fragment() {
	// COLOR is the texture times the drawn colour. Sampling TEXTURE alone would paint
	// a Button's StyleBoxFlat and its text solid white (they are white textures, tinted).
	vec4 tex_color = COLOR;

	vec2 sweep_uv = UV * shine_uv_scale + shine_uv_offset;
	float pos = (sweep_uv.x + sweep_uv.y) * 0.5;
	float line_start = shine_progress - (shine_size * 0.5);
	float line_end = shine_progress + (shine_size * 0.5);

	// Calculate smooth band intensity
	float alpha = smoothstep(line_start, shine_progress, pos) - smoothstep(shine_progress, line_end, pos);

	// Blend shine color and damage flash while preserving underlying texture alpha
	vec3 final_rgb = tex_color.rgb + (shine_color.rgb * alpha * shine_color.a * tex_color.a);
	final_rgb = mix(final_rgb, damage_flash_color.rgb, clamp(damage_flash, 0.0, 1.0) * damage_flash_color.a);
	if (inactive) {
		final_rgb = vec3(dot(tex_color.rgb, vec3(0.299, 0.587, 0.114))) * 0.62;
	}
	COLOR = vec4(final_rgb, tex_color.a);
}
