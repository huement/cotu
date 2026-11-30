// res://Shaders/vfx/ice_burst.gdshader
// Faceted ice shards that spike out and shatter. Screen-space (canvas_item) version for the VFX CanvasLayer.
// Drive `progress` 0 -> 1. Uniforms live in include/ice_burst.gdshaderinc.
shader_type canvas_item;
render_mode blend_mix;

#include "res://Shaders/vfx/include/ice_burst.gdshaderinc"

void fragment() {
	COLOR = vfx_ice_burst(UV);
}
