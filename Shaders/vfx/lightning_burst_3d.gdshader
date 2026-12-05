// res://Shaders/vfx/lightning_burst_3d.gdshader
// Noise-displaced forking lightning bolts that re-strike. World-space (spatial) version: unshaded camera-facing quad drawn over geometry.
// Drive `progress` 0 -> 1. Uniforms live in include/lightning_burst.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

#include "res://Shaders/vfx/include/lightning_burst.gdshaderinc"

// Face the camera (keeps the node's scale). Turn off to lay the quad flat / orient it yourself.
uniform bool billboard = true;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec4 c = vfx_lightning_burst(UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
