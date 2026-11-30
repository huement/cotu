// res://Shaders/vfx/slash_arc.gdshader
// Crescent melee slash arc. Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/slash_arc.gdshaderinc.
shader_type canvas_item;
render_mode blend_mix;

#include "res://Shaders/vfx/include/slash_arc.gdshaderinc"

void fragment() {
	COLOR = vfx_slash_arc(UV);
}
