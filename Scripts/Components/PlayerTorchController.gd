# res://Scripts/Components/PlayerTorchController.gd
class_name PlayerTorchController
extends Node

## Handheld torch mounted to the Player's Camera3D: the model on one side of the screen, a beam and a glow.
## Press F (action: "toggle_torch") or the HUD Torch button to light or douse it.
## Needs a torch item in the pack (crafted from gems); ItemData.torch_color colours light and flame.
## The torch burns down while lit (GameState.burn_torch): it warns, dims, then goes out.
## Hooks into GameState.is_torch_lit() / SignalBus.torch_toggled so:
##   - PixelFogController parts the fog in a flickering cone of the same colour
##   - RushEnemyController (Azurian / MarshTreeRusher) recoils from torchlight
##   - Regular horror enemies can spot the party from slightly further away

## Share of fuel left at the second warning.
const ALMOST_OUT: float = 0.08
const HELD_TORCH: PackedScene = preload("res://Scenes/3D/HeldTorch.tscn")

@export_group("Input")
@export var toggle_action: StringName = &"toggle_torch"
@export var start_lit: bool = false

@export_group("Held Model")
@export_enum("Left", "Right") var hand_side: String = "Left"
## Where the torch sits in front of the camera, for the right hand (x is mirrored for the left).
@export var held_position: Vector3 = Vector3(0.42, -0.34, -0.75)
## How far it drops out of view when doused or in battle.
@export var lowered_offset: float = 0.55

@export_group("Beam Light (SpotLight3D)")
@export var beam_energy: float = 7.0
@export var beam_range: float = 18.0
@export var beam_angle: float = 46.0
@export var beam_attenuation: float = 1.35

@export_group("Close Glow (OmniLight3D)")
@export var glow_energy: float = 2.8
@export var glow_range: float = 6.5
@export var glow_attenuation: float = 1.6
## Subtle dim light when torch is off so the player isn't 100% blind at their feet.
@export var unlit_ambient_glow: float = 0.12
## Cold glow during a battle without a torch, so enemies stay readable on black nights.
@export var unlit_battle_glow: float = 1.6
@export var unlit_glow_color: Color = Color(0.6, 0.75, 1.0)

## 0 = pure gem colour, 1 = white light.
@export_range(0.0, 1.0, 0.05) var light_whiteness: float = 0.15

@export_group("Flicker")
@export var flicker_range: float = 0.6
@export var flicker_speed: float = 13.0
@export var transition_duration: float = 0.22

var _beam: SpotLight3D = null
var _glow: OmniLight3D = null
var _noise: FastNoiseLite = FastNoiseLite.new()
var _time: float = 0.0
var _lit_blend: float = 0.0
var _tween: Tween = null
var _held: HeldTorch = null
## 0 = in view, 1 = put away for a battle.
var _stowed: float = 0.0
var _stow_tween: Tween = null
var _torch_glow_color: Color = Color.WHITE
var _shown_torch_id: String = ""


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
	_show_active_torch()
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
	_check_torch_still_owned()
	_burn_down(delta)
	_time += delta * flicker_speed
	var n: float = _noise.get_noise_1d(_time)
	_apply_light_energies(n * flicker_range)


func toggle() -> void:
	if not GameState.is_torch_lit() and GameState.get_active_torch() == null:
		SignalBus.show_toast.emit("No torch yet. Craft one from gems.", true)
		return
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
		_glow.omni_range = glow_range
		_glow.omni_attenuation = glow_attenuation
		_glow.shadow_enabled = false
		cam.add_child(_glow)

	_held = HELD_TORCH.instantiate() as HeldTorch
	cam.add_child(_held)
	_place_held()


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
	SignalBus.combat_started.connect(_on_combat_started)
	SignalBus.combat_ended.connect(_on_combat_ended)


## Weapons and the shield use both sides of the screen in battle, so the model is put away. The light stays.
func _on_combat_started(_enemies: Variant, _party: Array, _facing: String) -> void:
	_stow(1.0)


func _on_combat_ended(_victory: bool) -> void:
	_stow(0.0)


func _stow(target: float) -> void:
	if _stow_tween != null:
		_stow_tween.kill()
	_stow_tween = create_tween()
	_stow_tween.tween_method(_set_stowed, _stowed, target, 0.3)


func _set_stowed(value: float) -> void:
	_stowed = value
	_place_held()
	_apply_light_energies(0.0)


## Only burns while exploring: battles and menus don't cost light.
func _burn_down(delta: float) -> void:
	if not GameState.is_torch_lit() or GameState.current_mode != GameState.Mode.EXPLORING:
		return
	var torch_name: String = GameState.get_active_torch().item_name
	var before: float = GameState.get_torch_fuel()
	if GameState.burn_torch(delta):
		var hint: String = "Light another!" if GameState.get_active_torch() != null else "You have no more torches."
		SignalBus.show_toast.emit("%s burned out. %s" % [torch_name, hint], true)
		return
	var fuel: float = GameState.get_torch_fuel()
	if before > GameState.TORCH_LOW_FUEL and fuel <= GameState.TORCH_LOW_FUEL:
		SignalBus.show_toast.emit("%s is burning low." % torch_name, true)
	elif before > ALMOST_OUT and fuel <= ALMOST_OUT:
		SignalBus.show_toast.emit("%s is almost out!" % torch_name, true)
	if is_instance_valid(_held):
		_held.set_flame_strength(GameState.get_torch_strength())


## Sold or dropped while burning: switch to another torch in the pack, or go dark.
func _check_torch_still_owned() -> void:
	if not GameState.is_torch_lit():
		return
	var torch: ItemData = GameState.get_active_torch()
	if torch == null:
		GameState.set_torch_lit(false)
	elif torch.item_id != _shown_torch_id:
		GameState.select_torch(torch.item_id)


func _show_active_torch() -> void:
	var torch: ItemData = GameState.get_active_torch()
	_shown_torch_id = torch.item_id if torch != null else ""
	var color: Color = GameState.get_torch_color()
	# A little white in the light, or a pure red torch would turn green grass black.
	if is_instance_valid(_beam):
		_beam.light_color = color.lerp(Color.WHITE, light_whiteness)
	if is_instance_valid(_glow):
		_torch_glow_color = color.lerp(Color.WHITE, light_whiteness)
	if is_instance_valid(_held):
		_held.set_flame_color(color)
		_held.set_flame_strength(GameState.get_torch_strength())


func _place_held() -> void:
	if not is_instance_valid(_held):
		return
	var side: float = -1.0 if hand_side == "Left" else 1.0
	var shown: float = _lit_blend * (1.0 - _stowed)
	_held.visible = shown > 0.01
	_held.position = Vector3(held_position.x * side, held_position.y - lowered_offset * (1.0 - shown), held_position.z)
	_held.rotation = Vector3(0.0, 0.0, -0.12 * side)


func _on_torch_toggled(is_lit: bool) -> void:
	if is_lit:
		_show_active_torch()
	var target: float = 1.0 if is_lit else 0.0
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_lit_blend, _lit_blend, target, maxf(0.05, transition_duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_lit_blend(val: float) -> void:
	_lit_blend = val
	_place_held()
	_apply_light_energies(0.0)


func _apply_light_energies(flicker_delta: float) -> void:
	# A dying torch is dimmer and stutters harder.
	var strength: float = GameState.get_torch_strength() if GameState.is_torch_lit() else 1.0
	flicker_delta *= lerpf(3.5, 1.0, strength)
	if is_instance_valid(_beam):
		var e: float = maxf(0.0, (beam_energy * strength + flicker_delta) * _lit_blend)
		_beam.light_energy = e
		_beam.visible = e > 0.005
	if is_instance_valid(_glow):
		var g: float = lerpf(lerpf(unlit_ambient_glow, unlit_battle_glow, _stowed), maxf(0.0, glow_energy * strength + flicker_delta * 0.45), _lit_blend)
		_glow.light_energy = g
		_glow.light_color = unlit_glow_color.lerp(_torch_glow_color, _lit_blend)
		_glow.visible = g > 0.005
