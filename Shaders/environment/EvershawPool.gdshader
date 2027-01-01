shader_type spatial;

void fragment() {
	vec2 p = floor(UV * 96.0) / 96.0;
	float r = sin(p.y * 75.0 + sin(p.x * 19.0 + TIME) + TIME * 1.6);
	float wave = step(0.85, r) * step(0.3, sin(31.0 * p.x - 15.0 * p.y + TIME));
	ALBEDO = mix(vec3(0.022, 0.11, 0.125), vec3(0.16, 0.36, 0.31), wave);
	ROUGHNESS = 0.32;
}
