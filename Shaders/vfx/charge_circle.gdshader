// res://Shaders/vfx/charge_circle.gdshader
// Casting charge-up rune ring (progress = charge fill). Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/charge_circle.gdshaderinc.
shader_type canvas_item;
render_mode blend_add;

#include "res://Shaders/vfx/include/charge_circle.gdshaderinc"

void fragment() {
	COLOR = vfx_charge_circle(UV);
}
