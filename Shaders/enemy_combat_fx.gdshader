// res://Shaders/enemy_combat_fx.gdshader
// Spatial material_overlay shader for 3D battle enemies:
//   fx_mode 0 = Hit flash (impact flash + rim glow)
//   fx_mode 1 = Charging telegraph (pulsing red light + hot crimson rim)
//   fx_mode 2 = Death flash (black-and-white high-contrast strobe)
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_default;

uniform int fx_mode = 0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fx_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float pulse_speed : hint_range(1.0, 40.0) = 7.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	vec3 col = fx_color.rgb;
	float alpha = 0.0;

	if (fx_mode == 0) {
		// Hit flash: bright core + extra rim pop
		col = mix(fx_color.rgb, vec3(1.0), 0.35 + fresnel * 0.45);
		alpha = clamp(intensity * (0.65 + fresnel * 0.55), 0.0, 0.92);
	} else if (fx_mode == 1) {
		// Charging telegraph: rhythmic red pulse + bright crimson Fresnel outline
		float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);
		vec3 core_red = vec3(1.0, 0.12, 0.08);
		vec3 rim_hot = vec3(1.0, 0.45, 0.18);
		col = mix(core_red, rim_hot, fresnel * (0.5 + 0.5 * pulse));
		alpha = clamp(intensity * (0.18 + 0.34 * pulse + fresnel * (0.40 + 0.30 * pulse)), 0.0, 0.90);
	} else {
		// Death strobe: stark black-and-white flash alternating rapidly
		float strobe = step(0.0, sin(TIME * 32.0));
		col = mix(vec3(0.02, 0.02, 0.02), vec3(1.0, 1.0, 1.0), strobe);
		alpha = clamp(intensity * (0.78 + fresnel * 0.22), 0.0, 0.96);
	}

	ALBEDO = col;
	ALPHA = alpha;
}
