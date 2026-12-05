# res://vfx/VFXParams.gd
class_name VFXParams
extends RefCounted
## Shared, pure helpers for VFXEffect2D / VFXEffect3D: reading the `params` Dictionary
## that VFXManager.play() forwards, and pushing common values into a ShaderMaterial.
##
## Recognised params keys (all optional):
##   "duration": float      seconds for progress 0 -> 1
##   "delay": float         seconds to wait before starting
##   "color": Color         -> shader `tint`
##   "secondary_color": Color -> shader `secondary`
##   "intensity": float     -> shader `intensity`
##   "scale": float         uniform node scale multiplier
##   "size": float          quad side (px for screen effects, metres for world effects)
##   "rotation": float      degrees, clockwise (screen effects only)
##   "seed": float          -> shader `seed` (randomised per play when absent)
##   "shader": Dictionary   raw uniform overrides {uniform_name: value}
##   "free_on_finish": bool

## A colour with alpha 0 means "keep the shader's default palette".
const KEEP_COLOR: Color = Color(0.0, 0.0, 0.0, 0.0)


static func get_float(params: Dictionary, key: String, fallback: float) -> float:
	if not params.has(key):
		return fallback
	var v: Variant = params[key]
	if v is float or v is int:
		return float(v)
	return fallback


static func get_color(params: Dictionary, key: String, fallback: Color) -> Color:
	if params.has(key) and params[key] is Color:
		return params[key] as Color
	return fallback


static func get_bool(params: Dictionary, key: String, fallback: bool) -> bool:
	if params.has(key) and params[key] is bool:
		return bool(params[key])
	return fallback


static func get_dict(params: Dictionary, key: String) -> Dictionary:
	if params.has(key) and params[key] is Dictionary:
		return params[key] as Dictionary
	return {}


## Pushes tint / secondary / intensity / seed and raw overrides into `mat`.
static func apply_to_material(mat: ShaderMaterial, tint: Color, secondary: Color, intensity: float, seed_value: float, overrides: Dictionary) -> void:
	if mat == null:
		return
	if tint.a > 0.0:
		mat.set_shader_parameter(&"tint", tint)
	if secondary.a > 0.0:
		mat.set_shader_parameter(&"secondary", secondary)
	mat.set_shader_parameter(&"intensity", intensity)
	mat.set_shader_parameter(&"seed", seed_value)
	for key: Variant in overrides.keys():
		mat.set_shader_parameter(StringName(str(key)), overrides[key])
