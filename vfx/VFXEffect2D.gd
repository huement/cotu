# res://vfx/VFXEffect2D.gd
class_name VFXEffect2D
extends Node2D
## Self-playing screen-space shader effect. The scene root is this Node2D (its position is
## the effect centre, in canvas pixels) with a child ColorRect "Quad" carrying a ShaderMaterial
## whose `progress` uniform is tweened 0 -> 1 over `duration`.
##
## Drop the scene anywhere under a CanvasLayer and it plays itself (auto_play), emits `finished`
## and frees itself. VFXManager turns free_on_finish off to pool screen effects.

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
## Uniform scale multiplier on top of `size_px`.
@export_range(0.05, 8.0, 0.01) var effect_scale: float = 1.0
## Quad side length in canvas pixels.
@export_range(8.0, 4096.0, 1.0) var size_px: float = 320.0
@export var auto_play: bool = true
@export var free_on_finish: bool = true
## Extra raw uniform overrides {uniform_name: value}.
@export var shader_overrides: Dictionary = {}
## Cover the whole viewport (post-style effects such as screen_pulse). The shader's `center`
## uniform is set from this node's position.
@export var fullscreen: bool = false
## GPUParticles2D children: AUTO = GPU unless ProjectSettings shards/vfx/cpu_particles or web.
@export var particle_mode: VFXParticles.Mode = VFXParticles.Mode.AUTO

var _material: ShaderMaterial = null
var _tween: Tween = null
var _playing: bool = false
var _seed: float = -1.0
var _defaults: Dictionary = {}
var _particles: Array[Node] = []

@onready var _quad: ColorRect = get_node_or_null(^"Quad") as ColorRect


func _ready() -> void:
	_capture_defaults()
	_particles = VFXParticles.prepare(self, particle_mode)
	_ensure_material()
	_apply_layout()
	set_progress(0.0)
	if auto_play:
		play.call_deferred()


## Applies a VFXManager params Dictionary (see VFXParams for keys). Each call starts from the
## exported (inspector) values, so a pooled instance never keeps the previous play's params.
func configure(params: Dictionary) -> void:
	_restore_defaults()
	duration = maxf(0.05, VFXParams.get_float(params, "duration", duration))
	delay = maxf(0.0, VFXParams.get_float(params, "delay", delay))
	color = VFXParams.get_color(params, "color", color)
	secondary_color = VFXParams.get_color(params, "secondary_color", secondary_color)
	intensity = VFXParams.get_float(params, "intensity", intensity)
	effect_scale = VFXParams.get_float(params, "scale", effect_scale)
	size_px = VFXParams.get_float(params, "size", size_px)
	free_on_finish = VFXParams.get_bool(params, "free_on_finish", free_on_finish)
	_seed = VFXParams.get_float(params, "seed", -1.0)
	# Degrees, clockwise. Every play resets it (pooled instances never keep the last angle).
	rotation_degrees = 0.0 if fullscreen else VFXParams.get_float(params, "rotation", 0.0)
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
	VFXParticles.tint_2d(_particles, color)
	VFXParticles.stop(_particles)
	_kill_tween()
	set_progress(0.0)
	show()
	_playing = true
	_tween = create_tween()
	if delay > 0.0:
		_tween.tween_interval(delay)
	_tween.tween_callback(_start_particles)
	_tween.tween_method(set_progress, 0.0, 1.0, duration)
	# Let the last particles die before reporting finished.
	var tail: float = VFXParticles.max_lifetime(_particles) - duration
	if tail > 0.0:
		_tween.tween_interval(tail)
	_tween.tween_callback(_on_done)


## Total seconds from play() to `finished` (delay + duration + particle tail).
func get_total_time() -> float:
	return delay + maxf(duration, VFXParticles.max_lifetime(_particles))


## Ends the effect now. emits `finished` (and frees when free_on_finish) if it was playing.
func stop() -> void:
	var was_playing: bool = _playing
	VFXParticles.stop(_particles)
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


func get_particles() -> Array[Node]:
	return _particles


func _start_particles() -> void:
	VFXParticles.start(_particles)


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
		"intensity": intensity, "effect_scale": effect_scale, "size_px": size_px,
		"free_on_finish": free_on_finish, "shader_overrides": shader_overrides.duplicate(),
		"fullscreen": fullscreen,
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
		_quad = get_node_or_null(^"Quad") as ColorRect
	if _quad == null:
		return
	var src: ShaderMaterial = _quad.material as ShaderMaterial
	if src == null:
		push_warning("VFXEffect2D %s: Quad has no ShaderMaterial" % name)
		return
	# Own copy so pooled / concurrent instances never share uniforms.
	_material = src.duplicate() as ShaderMaterial
	_quad.material = _material


func _apply_layout() -> void:
	if _quad == null:
		return
	_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quad.color = Color.WHITE
	if fullscreen:
		var view: Vector2 = get_viewport_rect().size
		scale = Vector2.ONE
		_quad.size = view
		_quad.position = -position
		if _material != null and view.x > 0.0 and view.y > 0.0:
			_material.set_shader_parameter(&"center", position / view)
		return
	_quad.size = Vector2(size_px, size_px)
	_quad.position = -_quad.size * 0.5
	scale = Vector2.ONE * effect_scale


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
