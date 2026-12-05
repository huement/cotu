// res://Shaders/vfx/arcane_burst.gdshader
// Spinning hexagram sigil with expanding rings. Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/arcane_burst.gdshaderinc.
shader_type canvas_item;
render_mode blend_add;

#include "res://Shaders/vfx/include/arcane_burst.gdshaderinc"

void fragment() {
	COLOR = vfx_arcane_burst(UV);
}
