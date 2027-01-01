# res://Scripts/Environment/PixelFogController.gd
class_name PixelFogController
extends Node

## Manages the camera-mounted fullscreen pixel-art depth fog quad.
## Attach to Player (or Camera3D). MapFogProfile nodes automatically push their
## PixelFogConfig presets here when each level loads.

const FOG_SHADER_PATH: String = "res://Shaders/pixel_depth_fog.gdshader"

@export var default_config: PixelFogConfig = null
@export var torch_transition_duration: float = 0.25

var _quad: MeshInstance3D = null
var _material: ShaderMaterial = null
var _active_config: PixelFogConfig = null
var _torch_amount: float = 0.0
var _torch_tween: Tween = null
var _is_night: bool = false
var _noise: FastNoiseLite = FastNoiseLite.new()
var _flicker_time: float = 0.0


func _ready() -> void:
	add_to_group(&"pixel_fog_controller")
	_noise.seed = randi()
	_noise.frequency = 0.45
	_mount_quad()
	_connect_signals()

	if is_instance_valid(GameState) and GameState.has_method("is_torch_lit"):
		_torch_amount = 1.0 if bool(GameState.call("is_torch_lit")) else 0.0
	if is_instance_valid(GameState) and "current_time_period" in GameState:
		_is_night = str(GameState.current_time_period) == "NIGHT"

	if default_config != null:
		apply_config(default_config)
	else:
		clear_fog()


func _process(delta: float) -> void:
	if _material == null or _quad == null or not _quad.visible:
		return
	if _torch_amount > 0.001:
		_flicker_time += delta * 14.0
		var flick: float = 1.0 + _noise.get_noise_1d(_flicker_time) * 0.07
		if GameState.is_torch_lit():
			flick *= GameState.get_torch_strength()
		_material.set_shader_parameter(&"torch_flicker", flick)


func _mount_quad() -> void:
	var cam: Camera3D = _resolve_camera()
	if not is_instance_valid(cam):
		push_warning("PixelFogController: Could not find Camera3D to mount fog quad.")
		return

	_quad = cam.get_node_or_null("PixelFogQuad") as MeshInstance3D
	if _quad == null:
		_quad = MeshInstance3D.new()
		_quad.name = "PixelFogQuad"
		var qm := QuadMesh.new()
		qm.size = Vector2(2.0, 2.0)
		qm.flip_faces = true
		_quad.mesh = qm
		_quad.extra_cull_margin = 16384.0
		_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_quad.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# Keep slightly in front of near clip only as a fallback; vertex shader pins to clip space.
		_quad.position = Vector3(0.0, 0.0, -0.5)
		cam.add_child(_quad)

	var shader: Shader = load(FOG_SHADER_PATH) as Shader
	if shader == null:
		push_warning("PixelFogController: Failed to load %s" % FOG_SHADER_PATH)
		return

	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.render_priority = -10
	_quad.material_override = _material


func _resolve_camera() -> Camera3D:
	var p: Node = get_parent()
	if p is Camera3D:
		return p as Camera3D
	if is_instance_valid(p):
		var cam: Camera3D = p.get_node_or_null("Camera3D") as Camera3D
		if is_instance_valid(cam):
			return cam
	return get_viewport().get_camera_3d()


func _connect_signals() -> void:
	var sb: Node = SignalBus if is_instance_valid(SignalBus) else get_node_or_null("/root/SignalBus")
	if not is_instance_valid(sb):
		return
	if sb.has_signal(&"torch_toggled") and not sb.torch_toggled.is_connected(_on_torch_toggled):
		sb.torch_toggled.connect(_on_torch_toggled)
	if sb.has_signal(&"day_night_changed") and not sb.day_night_changed.is_connected(_on_day_night_changed):
		sb.day_night_changed.connect(_on_day_night_changed)
	if sb.has_signal(&"weather_changed") and not sb.weather_changed.is_connected(_on_weather_changed):
		sb.weather_changed.connect(_on_weather_changed)


func apply_config(config: PixelFogConfig) -> void:
	# A newly loaded daytime cycle starts at false and sends no dawn event.
	if config != null and config.darken_at_night:
		_is_night = DayNightCycle.is_night_at(GameState.world_time)
	_active_config = config
	if _quad == null or _material == null:
		_mount_quad()
	if _quad == null or _material == null:
		return

	if config == null or not config.enabled:
		clear_fog()
		return

	_quad.visible = true
	_push_config_uniforms()


func clear_fog() -> void:
	_active_config = null
	if _quad != null:
		_quad.visible = false
	if _material != null:
		_material.set_shader_parameter(&"fog_enabled", false)


func _push_config_uniforms() -> void:
	if _material == null or _active_config == null:
		return

	var c: PixelFogConfig = _active_config
	var use_night: bool = c.darken_at_night and _is_night
	var near_col: Color = c.night_fog_color if use_night else c.fog_color
	var far_col: Color = c.night_fog_far_color if use_night else c.fog_far_color
	var end_dist: float = c.fog_end * (c.night_end_multiplier if use_night else 1.0)

	_material.set_shader_parameter(&"fog_enabled", c.enabled)
	_material.set_shader_parameter(&"fog_color", near_col)
	_material.set_shader_parameter(&"fog_far_color", far_col)
	_material.set_shader_parameter(&"fog_start", c.fog_start)
	_material.set_shader_parameter(&"fog_end", maxf(c.fog_start + 1.0, end_dist))
	_material.set_shader_parameter(&"fog_density", c.fog_density)
	_material.set_shader_parameter(&"affect_sky", c.affect_sky)

	_material.set_shader_parameter(&"ground_mist_strength", c.ground_mist_strength)
	_material.set_shader_parameter(&"ground_mist_height", c.ground_mist_height)
	_material.set_shader_parameter(&"ground_mist_falloff", c.ground_mist_falloff)
	_material.set_shader_parameter(&"mist_color", c.mist_color)
	_material.set_shader_parameter(&"mist_noise_scale", c.mist_noise_scale)
	_material.set_shader_parameter(&"mist_scroll_speed", c.mist_scroll_speed)

	_material.set_shader_parameter(&"pixel_rows", c.pixel_rows)
	_material.set_shader_parameter(&"fog_steps", c.fog_steps)
	_material.set_shader_parameter(&"dither_strength", c.dither_strength)

	_material.set_shader_parameter(&"torch_active", _torch_amount)
	_material.set_shader_parameter(&"torch_cut_range", c.torch_cut_range)
	_material.set_shader_parameter(&"torch_cut_strength", c.torch_cut_strength)
	_material.set_shader_parameter(&"torch_cone_cos", c.torch_cone_cos)
	_push_torch_tint()


## The fog around the party glows in the colour of the carried torch.
func _push_torch_tint() -> void:
	if _material == null:
		return
	var tint: Color = GameState.get_torch_color()
	_material.set_shader_parameter(&"torch_warm_tint", Vector3(tint.r, tint.g, tint.b))


func _on_torch_toggled(is_lit: bool) -> void:
	_push_torch_tint()
	var target: float = 1.0 if is_lit else 0.0
	if _torch_tween != null and _torch_tween.is_running():
		_torch_tween.kill()
	_torch_tween = create_tween()
	_torch_tween.tween_method(_set_torch_amount, _torch_amount, target, maxf(0.05, torch_transition_duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_torch_amount(val: float) -> void:
	_torch_amount = val
	if _material != null:
		_material.set_shader_parameter(&"torch_active", _torch_amount)


func _on_day_night_changed(is_night: bool) -> void:
	_is_night = is_night
	if _active_config != null and _active_config.darken_at_night:
		_push_config_uniforms()


func _on_weather_changed(storm_amt: float) -> void:
	if _material != null:
		_material.set_shader_parameter(&"storm_amount", clampf(storm_amt, 0.0, 1.0))
