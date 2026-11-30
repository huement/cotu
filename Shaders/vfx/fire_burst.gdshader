// res://Shaders/vfx/fire_burst.gdshader
// Expanding fireball with embers. Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/fire_burst.gdshaderinc.
shader_type canvas_item;
render_mode blend_add;

#include "res://Shaders/vfx/include/fire_burst.gdshaderinc"

void fragment() {
	COLOR = vfx_fire_burst(UV);
}
