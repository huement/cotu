// res://Shaders/vfx/lightning_burst.gdshader
// Noise-displaced forking lightning bolts that re-strike. Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/lightning_burst.gdshaderinc.
shader_type canvas_item;
render_mode blend_add;

#include "res://Shaders/vfx/include/lightning_burst.gdshaderinc"

void fragment() {
	COLOR = vfx_lightning_burst(UV);
}
