# res://vfx/VFXStep.gd
class_name VFXStep
extends Resource
## One timed effect inside a VFXSequence (skill / spell VFX template).

enum Phase {
	## When the skill / spell is used (charge-ups, heals, buffs, anything on the party side).
	CAST,
	## Each time its damage lands on an enemy (once per enemy hit; misses play nothing).
	HIT,
}

enum Anchor {
	## The enemy row (VFXManager.enemy_anchor). Extra hits of an ALL_ENEMY ability spread sideways.
	TARGET,
	## The party / caster side (VFXManager.caster_anchor).
	CASTER,
	## Centre of the screen.
	SCREEN_CENTER,
}

@export var phase: Phase = Phase.HIT
## Effect id from VFXRegistry.EFFECTS: fire_burst, ice_burst, arcane_burst, lightning_burst,
## slash_arc, charge_circle, shockwave, screen_pulse.
@export var effect: StringName = &"slash_arc"
## Seconds after the phase starts (the cast, or the hit landing).
@export_range(0.0, 5.0, 0.01) var time: float = 0.0
@export var anchor: Anchor = Anchor.TARGET
## Pixel offset from the anchor (at 1280x720; scaled with the viewport height).
@export var offset: Vector2 = Vector2.ZERO
@export_range(0.05, 8.0, 0.01) var scale: float = 1.0
## Degrees, clockwise (angle of a slash, tilt of a ring).
@export_range(-180.0, 180.0, 1.0) var rotation: float = 0.0
## Alpha 0 = keep the effect's own colours.
@export var color: Color = Color(0, 0, 0, 0)
@export_range(0.0, 4.0, 0.01) var intensity: float = 1.0
## 0 = the effect's default duration.
@export_range(0.0, 5.0, 0.01) var duration: float = 0.0
## Mirror the effect (slash_arc swings the other way).
@export var flip: bool = false
## Real-time hit-stop when this step fires (0 = none).
@export_range(0.0, 0.3, 0.005) var hit_stop: float = 0.0
## Chromatic pulse strength when this step fires (0 = none).
@export_range(0.0, 4.0, 0.05) var pulse: float = 0.0
## Raw shader uniform overrides {uniform_name: value}.
@export var shader: Dictionary = {}


## VFXManager.play() params for this step (position is resolved by the manager).
func to_params(delay_offset: float = 0.0) -> Dictionary:
	var p: Dictionary = {"delay": time + delay_offset, "scale": scale, "intensity": intensity, "rotation": rotation}
	if color.a > 0.0:
		p["color"] = color
	if duration > 0.0:
		p["duration"] = duration
	var sh: Dictionary = shader.duplicate()
	if flip:
		sh["direction"] = -1.0
	if not sh.is_empty():
		p["shader"] = sh
	return p
