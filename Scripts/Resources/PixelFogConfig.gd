# res://Scripts/Resources/PixelFogConfig.gd
class_name PixelFogConfig
extends Resource

## Inspector-configurable preset for the retro pixel-art depth + ground-mist fog shader.
## Assign to a MapFogProfile node in any outdoor, cave, or dungeon scene.

@export var enabled: bool = true

@export_group("Distance Fog")
@export var fog_color: Color = Color(0.05, 0.08, 0.07, 1.0)
@export var fog_far_color: Color = Color(0.015, 0.025, 0.022, 1.0)
@export_range(0.0, 40.0, 0.25) var fog_start: float = 2.5
@export_range(1.0, 80.0, 0.5) var fog_end: float = 16.0
@export_range(0.0, 2.0, 0.02) var fog_density: float = 1.0
@export_range(0.0, 1.0, 0.05) var affect_sky: float = 0.45

@export_group("Ground Mist")
@export_range(0.0, 1.0, 0.02) var ground_mist_strength: float = 0.65
@export_range(-5.0, 10.0, 0.1) var ground_mist_height: float = 1.35
@export_range(0.1, 6.0, 0.05) var ground_mist_falloff: float = 1.2
@export var mist_color: Color = Color(0.16, 0.24, 0.21, 1.0)
@export_range(0.05, 2.0, 0.02) var mist_noise_scale: float = 0.28
@export_range(0.0, 2.0, 0.02) var mist_scroll_speed: float = 0.22

@export_group("Pixel Art Dither")
@export_range(60.0, 360.0, 1.0) var pixel_rows: float = 180.0
@export_range(2.0, 32.0, 1.0) var fog_steps: float = 8.0
@export_range(0.0, 1.0, 0.02) var dither_strength: float = 0.55

@export_group("Torch Cut-Through")
@export_range(2.0, 35.0, 0.5) var torch_cut_range: float = 15.0
@export_range(0.0, 1.0, 0.02) var torch_cut_strength: float = 0.72
@export_range(0.0, 0.99, 0.01) var torch_cone_cos: float = 0.55
@export var torch_warm_tint: Color = Color(1.0, 0.76, 0.48, 1.0)

@export_group("Night Override (Outdoors)")
## When true and DayNightCycle reports night, fog tightens and darkens automatically.
@export var darken_at_night: bool = false
@export var night_fog_color: Color = Color(0.015, 0.022, 0.03, 1.0)
@export var night_fog_far_color: Color = Color(0.005, 0.008, 0.012, 1.0)
@export_range(0.25, 1.0, 0.05) var night_end_multiplier: float = 0.72
