# res://Scripts/Enemies/GlowCrabModel.gd
extends Node3D
## The Glowshell Crab's body: the Marsh Crab model with Shaders/glow_crab.gdshader and a small light.
## One clock drives both, so the skin and the light it throws on the walls pulse on and off together.
## Every crab starts at a random point in the pulse, so a pack never blinks in step.

## The glow_crab.gdshader material worn by every mesh of the crab. Colours are set on it.
@export var body_material: ShaderMaterial
## Seconds from dark to bright and back to dark.
@export_range(0.5, 10.0, 0.1) var pulse_seconds: float = 3.2
## Brightness of the light at the top of the pulse.
@export_range(0.0, 8.0, 0.1) var light_energy: float = 1.6

@onready var _light: OmniLight3D = $Glow as OmniLight3D

var _material: ShaderMaterial = null
var _phase: float = 0.0


func _ready() -> void:
	_phase = randf() * TAU
	pulse_seconds *= randf_range(0.85, 1.15)
	_material = body_material.duplicate() as ShaderMaterial
	for mesh: Node in find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = _material
	_apply()


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * TAU / pulse_seconds, TAU)
	_apply()


func _apply() -> void:
	_light.light_energy = light_energy * pulse_at(_phase)
	_material.set_shader_parameter(&"pulse_phase", _phase)


## 0 = dark, 1 = full glow. Same curve as pulse() in glow_crab.gdshader.
static func pulse_at(phase: float) -> float:
	return smoothstep(0.15, 0.85, 0.5 - 0.5 * cos(phase))
