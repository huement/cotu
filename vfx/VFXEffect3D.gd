# res://vfx/VFXEffect3D.gd
class_name VFXEffect3D
extends Node3D
## Self-playing world-space shader effect. The scene root is this Node3D (its position is the
## effect centre) with a child MeshInstance3D "Quad" (1x1 QuadMesh) whose material_override is a
## spatial ShaderMaterial (camera-facing, unshaded, no depth test). `progress` is tweened 0 -> 1
## over `duration`. Plays itself (auto_play), emits `finished`, frees itself.

signal finished

@export var effect_id: StringName = &""
## Seconds for progress 0 -> 1.
@export_range(0.05, 10.0, 0.01) var duration: float = 0.6
## Seconds to wait before progress starts moving.
@export_range(0.0, 5.0, 0.01) var delay: float = 0.0
## Main shader colour (`tint`). Alpha 0 keeps the shader's default palette.
@export var color: Color = VFXParams.KEEP_COLOR
## Highlight shader colour (`secondary`). Alpha 0 keeps the shader default.
@export var secondary_color: Color = VFXParams.KEEP_COLOR
@export_range(0.0, 4.0, 0.01) var intensity: float = 1.0
## Uniform scale multiplier on top of `world_size`.
@export_range(0.05, 8.0, 0.01) var effect_scale: float = 1.0
## Quad side length in metres.
@export_range(0.05, 50.0, 0.01) var world_size: float = 1.6
@export var auto_play: bool = true
@export var free_on_finish: bool = true
## Extra raw uniform overrides {uniform_name: value}.
@export var shader_overrides: Dictionary = {}

var _material: ShaderMaterial = null
var _tween: Tween = null
var _playing: bool = false
var _seed: float = -1.0
var _defaults: Dictionary = {}

@onready var _quad: MeshInstance3D = get_node_or_null(^"Quad") as MeshInstance3D


func _ready() -> void:
	_capture_defaults()
	_ensure_material()
	_apply_layout()
	set_progress(0.0)
	if auto_play:
		play.call_deferred()


## Applies a VFXManager params Dictionary (see VFXParams; "size" is metres here). Each call
## starts from the exported (inspector) values.
func configure(params: Dictionary) -> void:
	_restore_defaults()
	duration = maxf(0.05, VFXParams.get_float(params, "duration", duration))
	delay = maxf(0.0, VFXParams.get_float(params, "delay", delay))
	color = VFXParams.get_color(params, "color", color)
	secondary_color = VFXParams.get_color(params, "secondary_color", secondary_color)
	intensity = VFXParams.get_float(params, "intensity", intensity)
	effect_scale = VFXParams.get_float(params, "scale", effect_scale)
	world_size = VFXParams.get_float(params, "size", world_size)
	free_on_finish = VFXParams.get_bool(params, "free_on_finish", free_on_finish)
	_seed = VFXParams.get_float(params, "seed", -1.0)
	var overrides: Dictionary = VFXParams.get_dict(params, "shader")
	if not overrides.is_empty():
		shader_overrides = shader_overrides.duplicate()
		shader_overrides.merge(overrides, true)
	if is_inside_tree():
		_apply_layout()


func play() -> void:
	if not is_inside_tree():
		return
	_ensure_material()
	_apply_layout()
	var seed_value: float = _seed if _seed >= 0.0 else randf() * 100.0
	VFXParams.apply_to_material(_material, color, secondary_color, intensity, seed_value, shader_overrides)
	_kill_tween()
	set_progress(0.0)
	show()
	_playing = true
	_tween = create_tween()
	if delay > 0.0:
		_tween.tween_interval(delay)
	_tween.tween_method(set_progress, 0.0, 1.0, duration)
	_tween.tween_callback(_on_done)


## Ends the effect now; emits `finished` (and frees when free_on_finish) if it was playing.
func stop() -> void:
	var was_playing: bool = _playing
	_kill_tween()
	set_progress(0.0)
	_playing = false
	if was_playing:
		_finish()


func is_playing() -> bool:
	return _playing


func set_progress(value: float) -> void:
	_ensure_material()
	if _material != null:
		_material.set_shader_parameter(&"progress", clampf(value, 0.0, 1.0))


func get_progress() -> float:
	if _material == null:
		return 0.0
	var v: Variant = _material.get_shader_parameter(&"progress")
	return float(v) if v != null else 0.0


func get_material_instance() -> ShaderMaterial:
	_ensure_material()
	return _material


func _on_done() -> void:
	_tween = null
	_playing = false
	set_progress(0.0)
	_finish()


func _finish() -> void:
	finished.emit()
	if free_on_finish:
		queue_free()
	else:
		hide()


func _capture_defaults() -> void:
	if not _defaults.is_empty():
		return
	_defaults = {
		"duration": duration, "delay": delay, "color": color, "secondary_color": secondary_color,
		"intensity": intensity, "effect_scale": effect_scale, "world_size": world_size,
		"free_on_finish": free_on_finish, "shader_overrides": shader_overrides.duplicate(),
	}


func _restore_defaults() -> void:
	_capture_defaults()
	for key: Variant in _defaults.keys():
		var v: Variant = _defaults[key]
		set(StringName(str(key)), (v as Dictionary).duplicate() if v is Dictionary else v)


func _ensure_material() -> void:
	if _material != null:
		return
	if _quad == null:
		_quad = get_node_or_null(^"Quad") as MeshInstance3D
	if _quad == null:
		return
	var src: ShaderMaterial = _quad.material_override as ShaderMaterial
	if src == null:
		push_warning("VFXEffect3D %s: Quad has no ShaderMaterial material_override" % name)
		return
	_material = src.duplicate() as ShaderMaterial
	_quad.material_override = _material


func _apply_layout() -> void:
	if _quad == null:
		return
	var s: float = maxf(0.01, world_size * effect_scale)
	_quad.scale = Vector3(s, s, s)
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Billboarding happens in the vertex shader; keep the quad from being frustum-culled early.
	_quad.extra_cull_margin = s


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
