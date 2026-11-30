// res://Shaders/environment/pixel_ground_cutout.gdshader
// Same as pixel_ground.gdshader plus alpha scissor (texel-snapped alpha), for path decals /
// overlay quads whose albedo texture has transparent edges. Stays in the opaque pipeline.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_schlick_ggx;

#define PIXEL_GROUND_ALPHA_SCISSOR
#include "res://Shaders/environment/pixel_ground.gdshaderinc"
