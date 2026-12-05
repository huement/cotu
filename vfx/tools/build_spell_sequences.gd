extends SceneTree
## Regenerates the spell VFX templates in res://vfx/sequences/ (overwrites them):
##   godot --headless --path . -s res://vfx/tools/build_spell_sequences.gd
## One template per spell in Data/Spells.csv (the `shader` column names it). Static Nova uses the
## starter `static_nova` template from build_starter_sequences.gd. After this, tune the .tres in
## the Inspector instead.
##
## Timing: CombatManager waits `spell_windup` (0.35 s) between the cast and the damage, so CAST
## steps fill that gap (charge circle at the caster) and HIT steps fire on every enemy hit.
## Heals, buffs and debuffs never emit an enemy hit, so all their steps are on CAST: heals / buffs
## at the CASTER anchor, debuffs at the TARGET anchor about 0.32 s in.

const FIRE: Color = Color(1.0, 0.45, 0.1)
const PLASMA: Color = Color(1.0, 0.35, 0.55)
const ICE: Color = Color(0.45, 0.8, 1.0)
const GOLD: Color = Color(1.0, 0.85, 0.3)
const HOLY: Color = Color(1.0, 0.95, 0.7)
const VIOLET: Color = Color(0.6, 0.25, 0.95)
const PSY: Color = Color(1.0, 0.4, 0.85)
const GREEN: Color = Color(0.35, 0.95, 0.55)
const SHIELD: Color = Color(0.4, 0.85, 1.0)
const ACID: Color = Color(0.6, 0.95, 0.2)
const TOXIN: Color = Color(0.5, 0.85, 0.35)
const SMOKE: Color = Color(0.62, 0.6, 0.66)
const ADRENALINE: Color = Color(1.0, 0.3, 0.25)
const VOLT: Color = Color(0.55, 0.9, 1.0)

const CAST := VFXStep.Phase.CAST
const HIT := VFXStep.Phase.HIT
const TARGET := VFXStep.Anchor.TARGET
const CASTER := VFXStep.Anchor.CASTER
const CENTER := VFXStep.Anchor.SCREEN_CENTER


func _init() -> void:
	# --- Archanist ---------------------------------------------------------
	_save(&"plasma_dart", [
		_charge(PLASMA, 0.8),
		_s(HIT, &"fire_burst", 0.0, {"color": PLASMA, "scale": 0.85, "pulse": 0.5, "hit_stop": 0.04}),
		_s(HIT, &"shockwave", 0.06, {"color": PLASMA, "scale": 0.45}),
	])
	_save(&"plasma_double_dart", [
		# Two darts, two blasts on every enemy.
		_charge(PLASMA, 1.0),
		_s(HIT, &"fire_burst", 0.0, {"color": PLASMA, "scale": 0.55, "offset": Vector2(-35, -15), "pulse": 0.6}),
		_s(HIT, &"fire_burst", 0.09, {"color": FIRE, "scale": 0.55, "offset": Vector2(35, 15)}),
		_s(HIT, &"shockwave", 0.14, {"color": PLASMA, "scale": 0.5}),
	])
	_save(&"overclock_shield", [
		_charge(SHIELD, 1.0, 0.4),
		_s(CAST, &"shockwave", 0.3, {"anchor": CASTER, "color": SHIELD, "scale": 1.4}),
		_s(CAST, &"arcane_burst", 0.34, {"anchor": CASTER, "color": SHIELD, "scale": 1.0}),
		_s(CAST, &"lightning_burst", 0.42, {"anchor": CASTER, "color": VOLT, "scale": 0.5, "intensity": 0.7}),
	])
	_save(&"cryo_blast", [
		_charge(ICE, 0.8),
		_s(HIT, &"ice_burst", 0.0, {"color": ICE, "scale": 0.95, "pulse": 0.5, "hit_stop": 0.05}),
		_s(HIT, &"shockwave", 0.08, {"color": ICE, "scale": 0.5}),
	])
	_save(&"cryo_explosion", [
		_charge(ICE, 1.1),
		_s(HIT, &"ice_burst", 0.0, {"color": ICE, "scale": 1.05, "pulse": 0.9, "hit_stop": 0.05}),
		_s(HIT, &"shockwave", 0.1, {"color": ICE, "scale": 0.8}),
	])
	_save(&"arcane_cataclysm", [
		# The Archanist finisher: a big circle, then rune blast + fire + quake on every enemy.
		_charge(VIOLET, 1.3, 0.4),
		_s(CAST, &"arcane_burst", 0.18, {"anchor": CENTER, "color": VIOLET, "scale": 1.6, "intensity": 0.6}),
		_s(HIT, &"arcane_burst", 0.0, {"color": VIOLET, "scale": 1.1, "pulse": 1.4, "hit_stop": 0.08}),
		_s(HIT, &"fire_burst", 0.1, {"color": FIRE, "scale": 0.75}),
		_s(HIT, &"shockwave", 0.16, {"color": VIOLET, "scale": 1.0}),
	])

	# --- Soulwright --------------------------------------------------------
	_save(&"nano_repair", [
		_charge(GREEN, 0.9),
		_s(CAST, &"arcane_burst", 0.32, {"anchor": CASTER, "color": GREEN, "scale": 0.85}),
		_s(CAST, &"lightning_burst", 0.4, {"anchor": CASTER, "color": GREEN, "scale": 0.4, "intensity": 0.6}),
	])
	_save(&"adrenaline_surge", [
		_charge(ADRENALINE, 0.9, 0.3),
		_s(CAST, &"shockwave", 0.26, {"anchor": CASTER, "color": ADRENALINE, "scale": 0.9}),
		_s(CAST, &"lightning_burst", 0.3, {"anchor": CASTER, "color": GOLD, "scale": 0.6, "pulse": 0.4}),
	])
	_save(&"aegis_grid", [
		_charge(GOLD, 1.2, 0.4),
		_s(CAST, &"shockwave", 0.3, {"anchor": CASTER, "color": GOLD, "scale": 1.5}),
		_s(CAST, &"arcane_burst", 0.36, {"anchor": CASTER, "color": HOLY, "scale": 1.1}),
	])
	_save(&"revive_protocol", [
		# Defibrillator jolt, then a golden bloom.
		_charge(HOLY, 1.1, 0.45),
		_s(CAST, &"lightning_burst", 0.36, {"anchor": CASTER, "color": HOLY, "scale": 0.7, "pulse": 0.6}),
		_s(CAST, &"arcane_burst", 0.44, {"anchor": CASTER, "color": GOLD, "scale": 1.1}),
		_s(CAST, &"shockwave", 0.48, {"anchor": CASTER, "color": GOLD, "scale": 1.2}),
	])
	_save(&"radiant_smite", [
		_charge(HOLY, 1.0),
		_s(HIT, &"lightning_burst", 0.0, {"color": HOLY, "scale": 0.9, "pulse": 0.8, "hit_stop": 0.05}),
		_s(HIT, &"arcane_burst", 0.08, {"color": GOLD, "scale": 0.7}),
	])

	# --- Maester -----------------------------------------------------------
	_save(&"corrosive_spray", [
		_charge(ACID, 0.9),
		_s(HIT, &"arcane_burst", 0.0, {"color": ACID, "scale": 0.7, "offset": Vector2(-20, 0), "pulse": 0.5}),
		_s(HIT, &"arcane_burst", 0.1, {"color": ACID, "scale": 0.45, "offset": Vector2(30, 20)}),
		_s(HIT, &"shockwave", 0.12, {"color": ACID, "scale": 0.5}),
	])
	_save(&"neurotoxin_gas", [
		_charge(TOXIN, 0.9),
		_s(HIT, &"arcane_burst", 0.0, {"color": TOXIN, "scale": 0.85, "pulse": 0.5}),
		_s(HIT, &"arcane_burst", 0.16, {"color": VIOLET, "scale": 0.5, "offset": Vector2(25, -20)}),
	])
	_save(&"stimulant_mist", [
		_charge(GREEN, 0.9),
		_s(CAST, &"arcane_burst", 0.3, {"anchor": CASTER, "color": GREEN, "scale": 0.95}),
		_s(CAST, &"shockwave", 0.34, {"anchor": CASTER, "color": SHIELD, "scale": 0.8}),
	])
	_save(&"smoke_screen", [
		# A wall of smoke rolling over the party.
		_s(CAST, &"shockwave", 0.0, {"anchor": CASTER, "color": SMOKE, "scale": 1.4}),
		_s(CAST, &"arcane_burst", 0.12, {"anchor": CASTER, "color": SMOKE, "scale": 1.2, "offset": Vector2(-90, 0)}),
		_s(CAST, &"arcane_burst", 0.2, {"anchor": CASTER, "color": SMOKE, "scale": 1.2, "offset": Vector2(90, 0)}),
		_s(CAST, &"arcane_burst", 0.3, {"anchor": CASTER, "color": SMOKE, "scale": 1.4}),
	])
	_save(&"molecular_dissolve", [
		_charge(VIOLET, 0.9),
		_s(HIT, &"arcane_burst", 0.0, {"color": VIOLET, "scale": 0.9, "pulse": 0.7, "hit_stop": 0.05}),
		_s(HIT, &"arcane_burst", 0.12, {"color": ACID, "scale": 0.5, "offset": Vector2(0, 25)}),
		_s(HIT, &"shockwave", 0.18, {"color": VIOLET, "scale": 0.55}),
	])

	# --- Psynic ------------------------------------------------------------
	_save(&"mind_spike", [
		# A vertical psychic blade driven into the target.
		_charge(PSY, 0.8),
		_s(HIT, &"slash_arc", 0.0, {"color": PSY, "scale": 0.85, "rotation": 90.0, "hit_stop": 0.05}),
		_s(HIT, &"arcane_burst", 0.07, {"color": PSY, "scale": 0.65, "pulse": 0.6}),
	])
	_save(&"feedback_glitch", [
		# Debuff: no enemy hit, so it lands on the enemy row from CAST. The pulse is the glitch.
		_charge(VOLT, 0.8),
		_s(CAST, &"lightning_burst", 0.32, {"color": VOLT, "scale": 0.8, "pulse": 1.0}),
		_s(CAST, &"lightning_burst", 0.44, {"color": PSY, "scale": 0.45, "offset": Vector2(40, -25)}),
		_s(CAST, &"lightning_burst", 0.52, {"color": VOLT, "scale": 0.4, "offset": Vector2(-40, 20)}),
	])
	_save(&"psychic_wave", [
		_charge(PSY, 1.1),
		_s(HIT, &"shockwave", 0.0, {"color": PSY, "scale": 1.0, "pulse": 0.9}),
		_s(HIT, &"lightning_burst", 0.06, {"color": PSY, "scale": 0.6}),
	])
	_save(&"synapse_overload", [
		# Three chained arcs, each bigger than the last.
		_charge(VOLT, 0.9),
		_s(HIT, &"lightning_burst", 0.0, {"color": VOLT, "scale": 0.5, "offset": Vector2(-40, -20)}),
		_s(HIT, &"lightning_burst", 0.1, {"color": VOLT, "scale": 0.6, "offset": Vector2(40, 10)}),
		_s(HIT, &"lightning_burst", 0.2, {"color": GOLD, "scale": 1.0, "pulse": 1.0, "hit_stop": 0.06}),
		_s(HIT, &"shockwave", 0.24, {"color": VOLT, "scale": 0.6}),
	])
	_save(&"neural_distortion", [
		# Debuff on the whole row: one wide wave from CAST, with bursts over the side enemies.
		_charge(VIOLET, 1.0),
		_s(CAST, &"shockwave", 0.32, {"color": VIOLET, "scale": 1.4, "pulse": 1.0}),
		_s(CAST, &"arcane_burst", 0.38, {"color": PSY, "scale": 0.9}),
		_s(CAST, &"arcane_burst", 0.44, {"color": VIOLET, "scale": 0.55, "offset": Vector2(-180, 0)}),
		_s(CAST, &"arcane_burst", 0.48, {"color": VIOLET, "scale": 0.55, "offset": Vector2(180, 0)}),
	])
	quit(0)


## Casting circle at the caster that fills during the 0.35 s windup.
func _charge(color: Color, scale: float, duration: float = 0.35) -> VFXStep:
	return _s(CAST, &"charge_circle", 0.0, {"anchor": CASTER, "color": color, "scale": scale, "duration": duration})


## One step. opts: anchor, offset, scale, rotation, color, intensity, duration, flip, hit_stop, pulse.
func _s(phase: VFXStep.Phase, effect: StringName, time: float, opts: Dictionary = {}) -> VFXStep:
	var s := VFXStep.new()
	s.phase = phase
	s.effect = effect
	s.time = time
	s.anchor = opts.get("anchor", TARGET)
	s.offset = opts.get("offset", Vector2.ZERO)
	s.scale = opts.get("scale", 1.0)
	s.rotation = opts.get("rotation", 0.0)
	s.color = opts.get("color", Color(0, 0, 0, 0))
	s.intensity = opts.get("intensity", 1.0)
	s.duration = opts.get("duration", 0.0)
	s.flip = opts.get("flip", false)
	s.hit_stop = opts.get("hit_stop", 0.0)
	s.pulse = opts.get("pulse", 0.0)
	return s


func _save(id: StringName, steps: Array) -> void:
	var seq := VFXSequence.new()
	seq.id = id
	seq.replace_default = true
	var typed: Array[VFXStep] = []
	for st: VFXStep in steps:
		typed.append(st)
	seq.steps = typed
	var path: String = VFXSequence.path_for(str(id))
	var err: Error = ResourceSaver.save(seq, path)
	print("build_spell_sequences: ", path, " -> ", error_string(err))
