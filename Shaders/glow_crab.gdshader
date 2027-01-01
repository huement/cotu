// res://Shaders/glow_crab.gdshader
// Glowshell Crab: recolours the Marsh Crab's texture atlas and lights up its veins.
// The atlas is 4 x 2 tiles: shell, flesh, eye / bone, scales. Each tile gets its own colour, and
// the red veins and blood already painted in the texture become the glowing parts.
// GlowCrabModel.gd moves pulse_phase, so the skin and the crab's light pulse together.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;

group_uniforms skin;
uniform vec3 shell_color : source_color = vec3(0.10, 0.38, 0.46);
uniform vec3 flesh_color : source_color = vec3(0.36, 0.12, 0.52);
uniform vec3 bone_color : source_color = vec3(0.46, 0.66, 0.74);
uniform vec3 scale_color : source_color = vec3(0.10, 0.12, 0.34);

group_uniforms glow;
uniform vec3 vein_glow : source_color = vec3(0.10, 1.0, 0.85);
uniform vec3 flesh_glow : source_color = vec3(0.85, 0.20, 1.0);
uniform vec3 eye_glow : source_color = vec3(0.75, 1.0, 0.25);
uniform float glow_strength : hint_range(0.0, 8.0) = 1.25;
/// Radians. 0 = dark, PI = brightest.
uniform float pulse_phase = 2.4;
/// How far the glow lags across the body, so it washes over the crab instead of blinking.
uniform float ripple : hint_range(0.0, 3.0) = 0.9;

varying float ripple_offset;

void vertex() {
	ripple_offset = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - NODE_POSITION_WORLD);
}

// Same curve as GlowCrabModel.pulse_at(): fully off at the bottom, held bright at the top.
float pulse(float phase) {
	return smoothstep(0.15, 0.85, 0.5 - 0.5 * cos(phase));
}

void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float lum = dot(tex, vec3(0.30, 0.59, 0.11));
	float red = smoothstep(0.05, 0.35, tex.r - max(tex.g, tex.b));
	ivec2 tile = ivec2(floor(fract(UV) * vec2(4.0, 2.0)));
	float beat = pulse(pulse_phase - ripple_offset * ripple);

	vec3 base;
	vec3 glow;
	if (tile.y == 0 && tile.x == 0) {
		base = shell_color * lum * 3.0;
		glow = vein_glow * red;
	} else if (tile.y == 0 && tile.x == 1) {
		base = flesh_color * (lum * 3.0 + 0.05);
		glow = flesh_glow * smoothstep(0.22, 0.75, tex.r);
	} else if (tile.y == 0) {
		base = mix(tex, tex.ggr, 0.7);
		glow = eye_glow * red;
		beat = max(beat, 0.35); // the eyes never go fully dark
	} else if (tile.x == 0) {
		base = bone_color * lum * 1.4;
		glow = vein_glow * red * 0.8;
	} else {
		base = scale_color * (lum * 5.0 + 0.1);
		glow = flesh_glow * smoothstep(0.02, 0.12, lum) * 0.25;
	}

	ALBEDO = base * (1.0 - 0.5 * beat * clamp(dot(glow, vec3(0.34)), 0.0, 1.0));
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	EMISSION = glow * beat * glow_strength;
}
