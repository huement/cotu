// res://Shaders/environment/OldScript.gdshader
// Rows of pixel runes cut into a stone face, glowing from inside (OldScriptStatue.tscn).
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, shadows_disabled;
uniform vec3 glow : source_color = vec3(.25, .95, 1.);
uniform vec2 letters = vec2(6., 7.);

float hash(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

void fragment() {
	vec2 at = UV * letters;
	vec2 letter = floor(at);
	// 4 x 6 pixel glyphs with a one pixel gap.
	vec2 pixel = floor(fract(at) * vec2(5., 7.));
	float ink = step(pixel.x, 3.) * step(pixel.y, 5.);
	float stem = step(abs(pixel.x - floor(hash(letter) * 4.)), .1);
	float bar = step(abs(pixel.y - floor(hash(letter + 3.) * 6.)), .1);
	float chip = step(.66, hash(letter * 7. + pixel));
	ink *= max(max(stem, bar), chip) * step(.12, hash(letter + 11.));
	float pulse = .65 + .35 * sin(TIME * 1.1 + letter.y * .7);
	ALBEDO = vec3(0.);
	EMISSION = glow * pulse * 1.5;
	ALPHA = ink * .95;
}
