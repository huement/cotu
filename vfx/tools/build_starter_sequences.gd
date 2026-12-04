extends SceneTree
## Regenerates the starter VFX templates in res://vfx/sequences/ (overwrites them):
##   godot --headless --path . -s res://vfx/tools/build_starter_sequences.gd
## Templates are plain resources: after this, tune them in the Inspector instead.

const ORANGE: Color = Color(1.0, 0.45, 0.1)
const GOLD: Color = Color(1.0, 0.85, 0.3)
const VIOLET: Color = Color(0.6, 0.25, 0.95)
const GREEN: Color = Color(0.35, 0.95, 0.55)
const NO_COLOR: Color = Color(0, 0, 0, 0)


func _init() -> void:
	_save(&"overdrive_strike", true, [
		# Three fast slashes, then an explosion where each one cut.
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.00, Vector2(-50, -25), 0.9, NO_COLOR, false, 0.06, 0.0, VFXStep.Anchor.TARGET, 0.0, -35.0),
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.08, Vector2(50, 15), 0.9, NO_COLOR, true, 0.0, 0.0, VFXStep.Anchor.TARGET, 0.0, 30.0),
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.16, Vector2(0, 35), 1.0, NO_COLOR, false, 0.0, 0.0, VFXStep.Anchor.TARGET, 0.0, 95.0),
		_step(VFXStep.Phase.HIT, &"fire_burst", 0.26, Vector2(-50, -25), 0.45, ORANGE),
		_step(VFXStep.Phase.HIT, &"fire_burst", 0.33, Vector2(50, 15), 0.45, ORANGE),
		_step(VFXStep.Phase.HIT, &"fire_burst", 0.40, Vector2(0, 35), 0.65, ORANGE, false, 0.0, 0.8),
	])
	_save(&"shadow_flurry", true, [
		# Two crossing slashes, two dark bursts on the cuts.
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.00, Vector2(-30, 0), 0.85, NO_COLOR, false, 0.05, 0.0, VFXStep.Anchor.TARGET, 0.0, -50.0),
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.07, Vector2(30, 10), 0.85, NO_COLOR, true, 0.0, 0.0, VFXStep.Anchor.TARGET, 0.0, 50.0),
		_step(VFXStep.Phase.HIT, &"arcane_burst", 0.18, Vector2(-30, 0), 0.5, VIOLET),
		_step(VFXStep.Phase.HIT, &"arcane_burst", 0.26, Vector2(30, 10), 0.5, VIOLET, false, 0.0, 0.5),
	])
	_save(&"blade_storm", true, [
		# Played on every enemy hit (ALL_ENEMY): an X of slashes and a small shockwave.
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.00, Vector2.ZERO, 0.6, NO_COLOR, false, 0.05, 0.0, VFXStep.Anchor.TARGET, 0.0, -40.0),
		_step(VFXStep.Phase.HIT, &"slash_arc", 0.06, Vector2(0, 20), 0.6, NO_COLOR, false, 0.0, 0.0, VFXStep.Anchor.TARGET, 0.0, 115.0),
		_step(VFXStep.Phase.HIT, &"shockwave", 0.14, Vector2.ZERO, 0.5),
	])
	_save(&"fire_bolt", true, [
		_step(VFXStep.Phase.CAST, &"charge_circle", 0.00, Vector2.ZERO, 0.8, ORANGE, false, 0.0, 0.0, VFXStep.Anchor.CASTER, 0.35),
		_step(VFXStep.Phase.HIT, &"fire_burst", 0.00, Vector2.ZERO, 0.9, ORANGE, false, 0.0, 0.6),
	])
	_save(&"static_nova", true, [
		_step(VFXStep.Phase.CAST, &"charge_circle", 0.00, Vector2.ZERO, 0.9, GOLD, false, 0.0, 0.0, VFXStep.Anchor.CASTER, 0.35),
		_step(VFXStep.Phase.HIT, &"lightning_burst", 0.00, Vector2.ZERO, 0.8, GOLD, false, 0.0, 1.0),
		_step(VFXStep.Phase.HIT, &"shockwave", 0.10, Vector2.ZERO, 0.6),
	])
	_save(&"purr_heal", true, [
		# Heals never hit an enemy, so everything is on CAST, over the party.
		_step(VFXStep.Phase.CAST, &"charge_circle", 0.00, Vector2.ZERO, 0.9, GREEN, false, 0.0, 0.0, VFXStep.Anchor.CASTER, 0.4),
		_step(VFXStep.Phase.CAST, &"arcane_burst", 0.32, Vector2.ZERO, 0.8, GREEN, false, 0.0, 0.0, VFXStep.Anchor.CASTER),
	])
	quit(0)


func _step(phase: VFXStep.Phase, effect: StringName, time: float, offset: Vector2, scale: float = 1.0,
		color: Color = NO_COLOR, flip: bool = false, hit_stop: float = 0.0, pulse: float = 0.0,
		anchor: VFXStep.Anchor = VFXStep.Anchor.TARGET, duration: float = 0.0, rotation: float = 0.0) -> VFXStep:
	var s := VFXStep.new()
	s.phase = phase
	s.effect = effect
	s.time = time
	s.offset = offset
	s.scale = scale
	s.color = color
	s.flip = flip
	s.hit_stop = hit_stop
	s.pulse = pulse
	s.anchor = anchor
	s.duration = duration
	s.rotation = rotation
	return s


func _save(id: StringName, replace_default: bool, steps: Array[VFXStep]) -> void:
	var seq := VFXSequence.new()
	seq.id = id
	seq.replace_default = replace_default
	seq.steps = steps
	var path: String = VFXSequence.path_for(str(id))
	var err: Error = ResourceSaver.save(seq, path)
	print("build_starter_sequences: ", path, " -> ", error_string(err))
