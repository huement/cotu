# res://Scripts/Components/PlayerTorchController.gd
class_name PlayerTorchController
extends Node

## Toggleable handheld torch / lantern mounted to the Player's Camera3D.
## Press F (action: "toggle_torch") to light or douse the torch.
## Hooks into GameState.is_torch_lit() / SignalBus.torch_toggled so:
##   - PixelFogController parts the fog in a warm flickering cone
##   - RushEnemyController (Azurian / MarshTreeRusher) recoils from torchlight
##   - Regular horror enemies can spot the party from slightly further away

@export_group("Input")
@export var toggle_action: StringName = &"toggle_torch"
@export var start_lit: bool = false

@export_group("Beam Light (SpotLight3D)")
@export var beam_color: Color = Color(1.0, 0.76, 0.44, 1.0)
@export var beam_energy: float = 2.6
@export var beam_range: float = 18.0
@export var beam_angle: float = 46.0
@export var beam_attenuation: float = 1.35

@export_group("Close Glow (OmniLight3D)")
@export var glow_color: Color = Color(1.0, 0.64, 0.32, 1.0)
@export var glow_energy: float = 0.85
@export var glow_range: float = 6.5
@export var glow_attenuation: float = 1.6
## Subtle dim light when torch is off so the player isn't 100% blind at their feet.
@export var unlit_ambient_glow: float = 0.12

@export_group("Flicker")
@export var flicker_range: float = 0.22
@export var flicker_speed: float = 13.0
@export var transition_duration: float = 0.22

var _beam: SpotLight3D = null
var _glow: OmniLight3D = null
var _noise: FastNoiseLite = FastNoiseLite.new()
var _time: float = 0.0
var _lit_blend: float = 0.0
var _tween: Tween = null


func _ready() -> void:
	add_to_group(&"player_torch")
	_noise.seed = randi()
	_noise.frequency = 0.35
	_setup_lights()
	_connect_signals()

	if is_instance_valid(GameState) and GameState.has_method("set_torch_lit"):
		var initial_lit: bool = start_lit or bool(GameState.call("is_torch_lit"))
		_lit_blend = 1.0 if initial_lit else 0.0
		GameState.call("set_torch_lit", initial_lit)
	else:
		_lit_blend = 1.0 if start_lit else 0.0
	_apply_light_energies(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if KeyboardModal.is_any_open():
		return
	if InputMap.has_action(toggle_action) and event.is_action_pressed(toggle_action):
		toggle()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _lit_blend <= 0.001:
		return
	_time += delta * flicker_speed
	var n: float = _noise.get_noise_1d(_time)
	_apply_light_energies(n * flicker_range)


func toggle() -> void:
	var now_lit: bool = not _is_lit()
	if is_instance_valid(GameState) and GameState.has_method("set_torch_lit"):
		GameState.call("set_torch_lit", now_lit)
	else:
		_on_torch_toggled(now_lit)

	var sb: Node = SignalBus if is_instance_valid(SignalBus) else get_node_or_null("/root/SignalBus")
	if is_instance_valid(sb) and sb.has_signal(&"show_toast"):
		sb.show_toast.emit("Torch lit." if now_lit else "Torch doused.", false)


func _is_lit() -> bool:
	if is_instance_valid(GameState) and GameState.has_method("is_torch_lit"):
		return bool(GameState.call("is_torch_lit"))
	return _lit_blend > 0.5


func _setup_lights() -> void:
	var cam: Camera3D = _resolve_camera()
	if not is_instance_valid(cam):
		push_warning("PlayerTorchController: Could not find Camera3D.")
		return

	# Remove legacy always-on FelineTorch if WorldSceneInitializer spawned one
	var legacy: Node = cam.get_node_or_null("FelineTorch")
	if is_instance_valid(legacy):
		legacy.queue_free()

	_beam = cam.get_node_or_null("PlayerTorchBeam") as SpotLight3D
	if _beam == null:
		_beam = SpotLight3D.new()
		_beam.name = "PlayerTorchBeam"
		_beam.position = Vector3(0.22, -0.18, -0.15)
		_beam.light_color = beam_color
		_beam.spot_range = beam_range
		_beam.spot_angle = beam_angle
		_beam.spot_attenuation = beam_attenuation
		_beam.shadow_enabled = false
		cam.add_child(_beam)

	_glow = cam.get_node_or_null("PlayerTorchGlow") as OmniLight3D
	if _glow == null:
		_glow = OmniLight3D.new()
		_glow.name = "PlayerTorchGlow"
		_glow.position = Vector3(0.18, -0.12, -0.25)
		_glow.light_color = glow_color
		_glow.omni_range = glow_range
		_glow.omni_attenuation = glow_attenuation
		_glow.shadow_enabled = false
		cam.add_child(_glow)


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
	if is_instance_valid(sb) and sb.has_signal(&"torch_toggled"):
		if not sb.torch_toggled.is_connected(_on_torch_toggled):
			sb.torch_toggled.connect(_on_torch_toggled)


func _on_torch_toggled(is_lit: bool) -> void:
	var target: float = 1.0 if is_lit else 0.0
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_lit_blend, _lit_blend, target, maxf(0.05, transition_duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_lit_blend(val: float) -> void:
	_lit_blend = val
	_apply_light_energies(0.0)


func _apply_light_energies(flicker_delta: float) -> void:
	if is_instance_valid(_beam):
		var e: float = maxf(0.0, (beam_energy + flicker_delta) * _lit_blend)
		_beam.light_energy = e
		_beam.visible = e > 0.005
	if is_instance_valid(_glow):
		var g: float = lerpf(unlit_ambient_glow, maxf(0.0, glow_energy + flicker_delta * 0.45), _lit_blend)
		_glow.light_energy = g
		_glow.visible = g > 0.005
