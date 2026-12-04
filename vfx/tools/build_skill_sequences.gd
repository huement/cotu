extends SceneTree
## Regenerates the skill VFX templates in res://vfx/sequences/ (overwrites them), the ones the
## `shader` column of Data/Skills.csv points at that are not starters (see build_starter_sequences.gd):
##   godot --headless --path . -s res://vfx/tools/build_skill_sequences.gd
## Then recompile the skills:  godot --headless --path . -s res://Scripts/Utilities/BuildSkills.gd
## Templates are plain resources: after this, tune them in the Inspector instead.
##
## The pattern for damage skills: several hits (slashes, claw rakes, impacts) and then an explosion
## on each spot that was hit. Everything is on HIT (fires when the damage lands; ALL_ENEMY skills
## play it once per enemy). Offsets are pixels at 720p from the enemy row anchor.

const ORANGE: Color = Color(1.0, 0.45, 0.1)
const GOLD: Color = Color(1.0, 0.85, 0.3)
const STEEL: Color = Color(0.55, 0.8, 1.0)
const RED: Color = Color(1.0, 0.2, 0.2)
const ACID: Color = Color(0.45, 1.0, 0.25)
const TEAL: Color = Color(0.25, 0.95, 0.85)
const NO_COLOR: Color = Color(0, 0, 0, 0)

const HIT := VFXStep.Phase.HIT
const CAST := VFXStep.Phase.CAST
const TARGET := VFXStep.Anchor.TARGET


func _init() -> void:
	# Kinetic Slam (shield bash, BASH): a heavy shockwave with a freeze, then two gold detonations
	# either side of the impact (the stun).
	_save(&"kinetic_slam", [
		_step(HIT, &"shockwave", 0.00, Vector2(0, 10), 1.1, NO_COLOR, {"hit_stop": 0.08, "pulse": 0.7}),
		_step(HIT, &"fire_burst", 0.12, Vector2(-45, -10), 0.45, GOLD),
		_step(HIT, &"fire_burst", 0.20, Vector2(45, 15), 0.45, GOLD),
		_step(HIT, &"lightning_burst", 0.24, Vector2(0, -40), 0.4, GOLD, {"duration": 0.45}),
	])
	# Seismic Palm (BASH): two palm strikes, each a ring that goes off, then two ground bursts.
	_save(&"seismic_palm", [
		_step(HIT, &"shockwave", 0.00, Vector2(-30, 0), 0.8, NO_COLOR, {"hit_stop": 0.06}),
		_step(HIT, &"shockwave", 0.12, Vector2(30, 20), 1.0, NO_COLOR, {"pulse": 0.9}),
		_step(HIT, &"fire_burst", 0.22, Vector2(-30, 0), 0.5, ORANGE),
		_step(HIT, &"fire_burst", 0.30, Vector2(30, 20), 0.55, ORANGE),
	])
	# Targeting Lock (RANGED): a red reticle locks onto the enemy as the skill is used, then the
	# round lands: a quick streak, a spark burst and a shock ring.
	_save(&"targeting_lock", [
		_step(CAST, &"charge_circle", 0.00, Vector2.ZERO, 0.55, RED, {"anchor": TARGET, "duration": 0.4}),
		_step(HIT, &"slash_arc", 0.00, Vector2.ZERO, 0.6, RED, {"rotation": -5.0, "hit_stop": 0.05}),
		_step(HIT, &"lightning_burst", 0.04, Vector2.ZERO, 0.5, RED, {"duration": 0.4}),
		_step(HIT, &"shockwave", 0.10, Vector2.ZERO, 0.55, NO_COLOR, {"pulse": 0.5}),
	])
	# Plasma Spit (ACID, ALL_ENEMY): per enemy, two acid splashes that burst, then a fizzing ring.
	_save(&"plasma_spit", [
		_step(HIT, &"arcane_burst", 0.00, Vector2(-25, -10), 0.45, ACID),
		_step(HIT, &"arcane_burst", 0.08, Vector2(25, 15), 0.45, ACID),
		_step(HIT, &"ice_burst", 0.14, Vector2(0, 5), 0.4, ACID, {"pulse": 0.4}),
	])
	# Feral Pounce (BLADE, claws): three parallel claw rakes, then two bursts on the wounds.
	_save(&"feral_pounce", [
		_step(HIT, &"slash_arc", 0.00, Vector2(-35, -10), 0.75, NO_COLOR, {"rotation": -60.0, "hit_stop": 0.05}),
		_step(HIT, &"slash_arc", 0.04, Vector2(0, 0), 0.75, NO_COLOR, {"rotation": -60.0}),
		_step(HIT, &"slash_arc", 0.08, Vector2(35, 10), 0.75, NO_COLOR, {"rotation": -60.0}),
		_step(HIT, &"fire_burst", 0.18, Vector2(-20, -5), 0.45, ORANGE),
		_step(HIT, &"fire_burst", 0.25, Vector2(20, 5), 0.45, ORANGE, {"pulse": 0.5}),
	])
	# Deadly Throw (RANGED, knife / star): two blades cross on impact, then two steel bursts.
	_save(&"deadly_throw", [
		_step(HIT, &"slash_arc", 0.00, Vector2(-15, 0), 0.65, STEEL, {"rotation": -40.0, "hit_stop": 0.05}),
		_step(HIT, &"slash_arc", 0.06, Vector2(15, 10), 0.65, STEEL, {"rotation": 40.0, "flip": true}),
		_step(HIT, &"ice_burst", 0.14, Vector2(-15, 0), 0.4, STEEL),
		_step(HIT, &"ice_burst", 0.20, Vector2(15, 10), 0.4, STEEL, {"pulse": 0.5}),
	])
	# Dual Flask (RANGED, two flasks): two flasks shatter one after the other, a fire burst and an
	# alchemical one, then a ring as they mix.
	_save(&"dual_flask", [
		_step(HIT, &"fire_burst", 0.00, Vector2(-40, 0), 0.6, ORANGE, {"hit_stop": 0.05}),
		_step(HIT, &"arcane_burst", 0.12, Vector2(40, 10), 0.6, TEAL),
		_step(HIT, &"shockwave", 0.22, Vector2(0, 5), 0.8, NO_COLOR, {"pulse": 0.8}),
	])
	quit(0)


## opts: rotation, flip, hit_stop, pulse, anchor, duration.
func _step(phase: VFXStep.Phase, effect: StringName, time: float, offset: Vector2, scale: float = 1.0,
		color: Color = NO_COLOR, opts: Dictionary = {}) -> VFXStep:
	var s := VFXStep.new()
	s.phase = phase
	s.effect = effect
	s.time = time
	s.offset = offset
	s.scale = scale
	s.color = color
	s.rotation = float(opts.get("rotation", 0.0))
	s.flip = bool(opts.get("flip", false))
	s.hit_stop = float(opts.get("hit_stop", 0.0))
	s.pulse = float(opts.get("pulse", 0.0))
	s.anchor = int(opts.get("anchor", TARGET)) as VFXStep.Anchor
	s.duration = float(opts.get("duration", 0.0))
	return s


func _save(id: StringName, steps: Array[VFXStep], replace_default: bool = true) -> void:
	var seq := VFXSequence.new()
	seq.id = id
	seq.replace_default = replace_default
	seq.steps = steps
	var path: String = VFXSequence.path_for(str(id))
	var err: Error = ResourceSaver.save(seq, path)
	print("build_skill_sequences: ", path, " -> ", error_string(err))
