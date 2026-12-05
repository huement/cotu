// res://Shaders/environment/pixel_ground.gdshader
// Pixel-art ground: texel-grid snapping (world XZ or mesh UV), stable Bayer dither, palette
// quantisation. Opaque version for GridMap floor tiles. Uniforms + docs: pixel_ground.gdshaderinc,
// usage: Shaders/environment/README.md.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://Shaders/environment/pixel_ground.gdshaderinc"
