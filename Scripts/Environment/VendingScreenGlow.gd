# res://Scripts/Environment/VendingScreenGlow.gd
class_name VendingScreenGlow
extends Node3D

## Makes the vending machine's keypad screens glow and flicker so players can tell it works.
##
## Put this node inside the vending machine scene. It finds the screen planes by name in the
## imported model (KeypadTop / KeypadBottom from rusted_vending.blend), gives each one its own
## copy of `screen_material` (vending_screen.gdshader), and every frame drives the shader's
## `power` and the brightness of `light` with the same flicker curve:
##   - a fast low "hum" so the screen never looks perfectly still,
##   - random stutters (a few quick dips) every few seconds,
##   - a rare short blackout that snaps back on.
## Each screen gets its own slightly offset flicker so they don't pulse in lockstep.

## Root of the imported model to search for the screen planes.
@export var model_root: Node3D
## Names of the MeshInstance3D nodes to turn into screens.
@export var screen_node_names: PackedStringArray = PackedStringArray(["KeypadTop", "KeypadBottom"])
## Shader material applied to each screen (duplicated per screen).
@export var screen_material: ShaderMaterial
## Optional light in front of the keypad that flickers with the screens.
@export var light: OmniLight3D
## Light energy at full power.
@export var light_energy: float = 0.45

@export_group("Flicker")
## Turn off to show a dead, unpowered machine.
@export var powered: bool = true:
	set(value):
		powered = value
		_apply_power_state()
## Strength of the constant fast shimmer (0 = steady).
@export_range(0.0, 0.5, 0.01) var hum_amount: float = 0.07
## Shimmer speed.
@export_range(0.5, 60.0, 0.5) var hum_speed: float = 23.0
## Average seconds between stutters.
@export_range(0.2, 30.0, 0.1) var stutter_interval: float = 2.6
## How long a stutter lasts.
@export_range(0.05, 2.0, 0.01) var stutter_duration: float = 0.35
## Chance that an event is a full blackout instead of a stutter.
@export_range(0.0, 1.0, 0.01) var blackout_chance: float = 0.18
## Seed for the flicker pattern; 0 = random every run.
@export var flicker_seed: int = 0

var _screens: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _phase: Array[float] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _time: float = 0.0
var _next_event_at: float = 0.0
var _event_start: float = -100.0
var _event_is_blackout: bool = false
var _base_light_energy: float = 0.0


func _ready() -> void:
	if flicker_seed != 0:
		_rng.seed = flicker_seed
	else:
		_rng.randomize()
	_base_light_energy = light_energy
	_collect_screens()
	_schedule_next_event()
	_apply_power_state()


## Returns the screen meshes this node drives (for tests / debugging).
func get_screens() -> Array[MeshInstance3D]:
	return _screens


func _collect_screens() -> void:
	_screens.clear()
	_materials.clear()
	_phase.clear()
	var root: Node = model_root if is_instance_valid(model_root) else get_parent()
	if root == null or screen_material == null:
		return
	for screen_name: String in screen_node_names:
		var mesh: MeshInstance3D = root.find_child(screen_name, true, false) as MeshInstance3D
		if mesh == null:
			push_warning("VendingScreenGlow: no MeshInstance3D named '%s' under %s" % [screen_name, root.name])
			continue
		var mat: ShaderMaterial = screen_material.duplicate() as ShaderMaterial
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_screens.append(mesh)
		_materials.append(mat)
		_phase.append(_rng.randf() * TAU)


func _schedule_next_event() -> void:
	_next_event_at = _time + stutter_interval * _rng.randf_range(0.4, 1.6)


func _process(delta: float) -> void:
	if not powered:
		return
	_time += delta
	if _time >= _next_event_at:
		_event_start = _time
		_event_is_blackout = _rng.randf() < blackout_chance
		_schedule_next_event()

	var event_level: float = _event_level()
	var light_sum: float = 0.0
	for i: int in range(_materials.size()):
		var p: float = _phase[i]
		var hum: float = sin(_time * hum_speed + p) * 0.6 + sin(_time * hum_speed * 2.37 + p * 1.7) * 0.4
		var level: float = maxf(0.0, (1.0 + hum * hum_amount) * event_level)
		_materials[i].set_shader_parameter(&"power", level)
		light_sum += level
	if is_instance_valid(light):
		var avg: float = light_sum / float(maxi(1, _materials.size()))
		light.light_energy = _base_light_energy * avg


## 1.0 normally; dips during a stutter, drops to ~0 during a blackout.
func _event_level() -> float:
	var t: float = _time - _event_start
	var dur: float = stutter_duration * (1.6 if _event_is_blackout else 1.0)
	if t < 0.0 or t > dur:
		return 1.0
	if _event_is_blackout:
		# Off, then a quick double-blink back on.
		var k: float = t / dur
		if k < 0.7:
			return 0.03
		return 1.0 if fmod(t * 30.0, 2.0) < 1.0 else 0.2
	# Stutter: hard on/off chops at ~20 Hz with random depth.
	var step: int = int(t * 20.0)
	var depth: float = 0.25 + 0.5 * absf(sin(float(step) * 12.9898 + _event_start * 78.233))
	return depth if step % 2 == 0 else 1.0


func _apply_power_state() -> void:
	if not is_inside_tree():
		return
	var level: float = 1.0 if powered else 0.0
	for mat: ShaderMaterial in _materials:
		mat.set_shader_parameter(&"power", level)
	for mesh: MeshInstance3D in _screens:
		mesh.visible = powered
	if is_instance_valid(light):
		light.visible = powered
		light.light_energy = _base_light_energy * level
