# res://vfx/VFXManager.gd
extends Node
## Shader VFX dispatcher. Designed as an autoload named `VFXManager` (no class_name on purpose:
## a class_name equal to the autoload name is a parse error).
##
##   VFXManager.play(&"fire_burst", Vector2(640, 300))                 # screen px on the VFX layer
##   VFXManager.play(&"ice_burst", enemy_node_3d, {"color": Color.CYAN}) # world, at a Node3D
##   VFXManager.play(&"shockwave", Vector3(0, 1, -3), {"scale": 1.5})   # world position
##   VFXManager.play(&"charge_circle", null, {"duration": 1.2})          # screen anchor (centre)
##   VFXManager.pulse(0.8)                                               # chromatic aberration pulse
##   VFXManager.hit_stop(0.06)                                           # brief real-time freeze
##   SignalBus.vfx_requested.emit(&"lightning_burst", "enemy_2", {})     # decoupled, from any system
##
## Effect ids: fire_burst, ice_burst, arcane_burst, lightning_burst, slash_arc, charge_circle,
## shockwave, screen_pulse (VFXRegistry.EFFECTS).
## It listens (never emits) to the existing SignalBus combat signals and adds shader bursts on top
## of the SpriteFrames VFX, which keep playing untouched:
##   spell_vfx_requested -> player charge circle or enemy projectile, then elemental impact
##   ability_vfx_started(ability, ...)  -> the ability's VFXSequence template (CAST now, HIT per hit)
##   weapon_swing_requested(anim)       -> remembers the swing kind
##   enemy_damaged_visual (hit lands)   -> slash_arc + hit-stop (blades) / shockwave (blunt, ranged)
##   vfx_requested(id, target, params)  -> play(id, target, params)
## Turn the whole thing off with the `enabled` export, set_enabled(false), or the project setting
## "shards/vfx/shader_vfx_enabled" = false.

signal effect_started(effect_id: StringName, node: Node)
signal effect_finished(effect_id: StringName)

const SETTING_ENABLED: String = "shards/vfx/shader_vfx_enabled"
const SETTING_DISTORTION: String = "shards/vfx/screen_distortion"

## Master switch (AND-ed with the project setting at startup).
@export var enabled: bool = true
## Connect to SignalBus combat signals on _ready.
@export var listen_to_signal_bus: bool = true
## Only react to SignalBus signals between combat_started and combat_ended.
@export var combat_only: bool = true
## Hard cap on simultaneously playing effects; the oldest is stopped to make room.
@export_range(1, 64) var max_concurrent: int = 12
## Finished screen-space instances kept per effect id for reuse.
@export_range(0, 16) var pool_per_effect: int = 3
## CanvasLayer for screen effects: above the HUD (1), below BattleAbilityPopup (10).
@export var canvas_layer: int = 5
## Shockwave refracts the screen (hint_screen_texture). Off = additive ring fallback.
@export var use_screen_distortion: bool = true
## Seconds of charge-up before a spell burst (CombatManager.spell_windup default is 0.35).
@export_range(0.05, 3.0, 0.01) var spell_charge_time: float = 0.35
## Normalised viewport point where enemy-side bursts / impacts appear (enemy row in the FP view).
@export var enemy_anchor: Vector2 = Vector2(0.5, 0.42)
## Normalised viewport point for the caster's charge circle.
@export var caster_anchor: Vector2 = Vector2(0.5, 0.62)
## World offset applied when playing at a Node3D (roughly chest height of a battle model).
@export var node_world_offset: Vector3 = Vector3(0.0, 0.8, 0.0)
## Hit-stop: real-time seconds the game is slowed when a blade connects (0 = off).
@export_range(0.0, 0.3, 0.005) var hit_stop_sec: float = 0.06
## Engine.time_scale during a hit-stop.
@export_range(0.0, 1.0, 0.01) var hit_stop_time_scale: float = 0.05
## A weapon swing only counts for enemy hits landing within this many seconds of it.
@export_range(0.2, 5.0, 0.05) var swing_window_sec: float = 2.0
## Further enemy hits of the same swing (ALL_ENEMY skills) within this window also get an effect.
@export_range(0.0, 2.0, 0.05) var multi_hit_window_sec: float = 0.4
## Compile every effect's shader at combat start so the first cast never hitches.
@export var prewarm_on_combat: bool = true
## Full-screen chromatic aberration pulse when a spell burst lands / a blunt hit connects.
@export var chromatic_pulse: bool = true

var _registry: Dictionary = VFXRegistry.EFFECTS.duplicate(true)
var _layer: CanvasLayer = null
var _active: Array[Node] = []
var _pool: Dictionary = {} # StringName effect id -> Array[Node] (screen space only)
var _scene_cache: Dictionary = {} # path -> PackedScene
var _in_combat: bool = false
var _pending_swing: String = ""
var _pending_swing_msec: int = 0
var _first_hit_msec: int = 0
var _swing_hits: int = 0
var _active_sequence: VFXSequence = null
var _skip_spell_default: bool = false
var _sequence_frame: int = -1
var _slash_flip: bool = false
var _hit_stop_active: bool = false
var _hit_stop_restore: float = 1.0
var _hit_stop_until_msec: int = 0


func _ready() -> void:
	enabled = enabled and bool(ProjectSettings.get_setting(SETTING_ENABLED, true))
	use_screen_distortion = use_screen_distortion and bool(ProjectSettings.get_setting(SETTING_DISTORTION, true))
	_layer = CanvasLayer.new()
	_layer.name = "VFXLayer"
	_layer.layer = canvas_layer
	add_child(_layer)
	if listen_to_signal_bus:
		_connect_signal_bus()


func _exit_tree() -> void:
	end_hit_stop()


# ==============================================================================
# Public API
# ==============================================================================

## Plays `effect` at `at`:
##   Vector2 -> screen pixels on the VFX layer (params "normalized": true = 0..1 viewport coords)
##   CanvasItem -> its on-screen centre
##   Vector3 / Node3D -> world space billboard (params "attach": true parents it to the node)
##   String -> enemy id (resolved via a node in group &"enemy_visual_manager" exposing
##             get_enemy_node(id) -> Node3D); falls back to the screen enemy anchor
##   null -> screen enemy anchor
## params: see VFXParams (duration, delay, color, secondary_color, intensity, scale, size, seed,
## shader{}) plus "space" (&"screen"/&"world" override), "offset" (Vector2 px or Vector3 m),
## "parent" (Node for world effects), "attach", "normalized".
## Returns the effect node, or null when disabled / unknown / unplaceable.
func play(effect: StringName, at: Variant = null, params: Dictionary = {}) -> Node:
	if not enabled or not VFXRegistry.has_effect(effect, _registry):
		return null
	var target: Variant = at
	if at is String or at is StringName:
		var enemy: Node3D = _resolve_enemy_node(str(at))
		target = enemy if enemy != null else null
	var space: StringName = VFXRegistry.resolve_space(target, params)
	if space == VFXRegistry.SPACE_WORLD and target == null:
		space = VFXRegistry.SPACE_SCREEN
	_enforce_cap()
	var node: Node = _acquire(effect, space)
	if node == null:
		return null

	var merged: Dictionary = {"duration": VFXRegistry.default_duration(effect, _registry)}
	merged.merge(params, true)
	if effect == VFXRegistry.SHOCKWAVE and space == VFXRegistry.SPACE_SCREEN and not use_screen_distortion:
		var sh: Dictionary = VFXParams.get_dict(merged, "shader").duplicate()
		sh["use_distortion"] = false
		merged["shader"] = sh

	if space == VFXRegistry.SPACE_SCREEN:
		if not _place_screen(node, target, merged):
			node.queue_free()
			return null
	else:
		_place_world(node, target, merged)

	node.call(&"configure", merged)
	var cb: Callable = _on_effect_finished.bind(node, effect, space)
	if not node.is_connected(&"finished", cb):
		node.connect(&"finished", cb, CONNECT_ONE_SHOT)
	_active.append(node)
	node.call(&"play")
	effect_started.emit(effect, node)
	return node


## Convenience for screen effects in normalised viewport coordinates (0..1).
func play_screen(effect: StringName, normalized_pos: Vector2, params: Dictionary = {}) -> Node:
	var p: Dictionary = params.duplicate()
	p["normalized"] = true
	p["space"] = VFXRegistry.SPACE_SCREEN
	return play(effect, normalized_pos, p)


## Registers (or replaces) an effect id at runtime.
func register_effect(effect_id: StringName, screen_scene: String, world_scene: String = "", duration: float = 0.6) -> void:
	_registry[effect_id] = {"screen": screen_scene, "world": world_scene, "duration": duration}
	_pool.erase(effect_id)


func get_effect_ids() -> Array[StringName]:
	return VFXRegistry.effect_ids(_registry)


func active_count() -> int:
	_prune_active()
	return _active.size()


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		end_hit_stop()
		clear_all()


## Stops every playing effect (combat end, map change).
func clear_all() -> void:
	var snapshot: Array[Node] = _active.duplicate()
	for n: Node in snapshot:
		if is_instance_valid(n) and n.has_method(&"stop"):
			n.call(&"stop")
	_prune_active()


## Puts one ready instance of every screen effect in the pool and draws it (invisible, progress 0)
## for a couple of frames so its shader and particles are compiled before the first cast.
func prewarm() -> void:
	if not enabled or _layer == null or pool_per_effect <= 0:
		return
	var warm: Array[Node] = []
	for id: StringName in VFXRegistry.effect_ids(_registry):
		var free_list: Array = _pool.get(id, []) as Array
		if not free_list.is_empty():
			continue
		var node: Node = _acquire(id, VFXRegistry.SPACE_SCREEN)
		if node == null:
			continue
		var n2d: Node2D = node as Node2D
		_layer.add_child(n2d)
		n2d.position = Vector2(-4096, -4096)
		n2d.show()
		free_list.append(node)
		_pool[id] = free_list
		warm.append(node)
	if warm.is_empty():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	for n: Node in warm:
		if is_instance_valid(n) and not _active.has(n):
			(n as CanvasItem).hide()


func get_layer() -> CanvasLayer:
	return _layer


## Full-screen chromatic aberration + barrel punch centred on `normalized_center` (0..1).
## strength scales the aberration (1.0 = default). Needs use_screen_distortion for the RGB split;
## without it only the tinted vignette plays.
func pulse(strength: float = 1.0, normalized_center: Vector2 = Vector2(0.5, 0.5), params: Dictionary = {}) -> Node:
	if strength <= 0.0:
		return null
	var p: Dictionary = {"intensity": clampf(strength, 0.0, 4.0)}
	p.merge(params, true)
	var sh: Dictionary = VFXParams.get_dict(p, "shader").duplicate()
	if not use_screen_distortion:
		sh["use_distortion"] = false
	p["shader"] = sh
	return play_screen(VFXRegistry.SCREEN_PULSE, normalized_center, p)


## Freezes (slows) the game for `seconds` of real time, then restores Engine.time_scale.
## Overlapping calls extend the current stop instead of stacking. 0 or less does nothing.
func hit_stop(seconds: float = -1.0) -> void:
	var dur: float = hit_stop_sec if seconds < 0.0 else seconds
	if not enabled or dur <= 0.0 or not is_inside_tree():
		return
	var until: int = Time.get_ticks_msec() + int(dur * 1000.0)
	_hit_stop_until_msec = maxi(_hit_stop_until_msec, until)
	if _hit_stop_active:
		return
	_hit_stop_active = true
	_hit_stop_restore = Engine.time_scale
	Engine.time_scale = minf(Engine.time_scale, hit_stop_time_scale)
	while Time.get_ticks_msec() < _hit_stop_until_msec:
		var left: float = float(_hit_stop_until_msec - Time.get_ticks_msec()) / 1000.0
		# ignore_time_scale = true: the timer runs in real time while the game is slowed.
		await get_tree().create_timer(maxf(left, 0.001), true, false, true).timeout
	end_hit_stop()


## Ends a running hit-stop now (also called on combat end / disable).
func end_hit_stop() -> void:
	if not _hit_stop_active:
		return
	_hit_stop_active = false
	_hit_stop_until_msec = 0
	Engine.time_scale = _hit_stop_restore


func is_hit_stopped() -> bool:
	return _hit_stop_active


# ==============================================================================
# SignalBus listeners (listen only)
# ==============================================================================

func _connect_signal_bus() -> void:
	var sb: Node = get_node_or_null(^"/root/SignalBus")
	if sb == null:
		push_warning("VFXManager: SignalBus autoload not found; shader VFX only via play().")
		return
	_safe_connect(sb, &"combat_started", _on_combat_started)
	_safe_connect(sb, &"combat_ended", _on_combat_ended)
	_safe_connect(sb, &"spell_vfx_requested", _on_spell_vfx_requested)
	_safe_connect(sb, &"ability_vfx_started", _on_ability_vfx_started)
	_safe_connect(sb, &"weapon_swing_requested", _on_weapon_swing_requested)
	_safe_connect(sb, &"enemy_damaged_visual", _on_enemy_damaged_visual)
	_safe_connect(sb, &"throw_requested", _on_throw_requested)
	_safe_connect(sb, &"vfx_requested", _on_vfx_requested)


func _safe_connect(sb: Node, sig: StringName, cb: Callable) -> void:
	if sb.has_signal(sig) and not sb.is_connected(sig, cb):
		sb.connect(sig, cb)


func _auto_allowed() -> bool:
	return enabled and (_in_combat or not combat_only)


func _on_combat_started(_enemies: Variant, _party: Array, _facing: String) -> void:
	if prewarm_on_combat:
		prewarm()
	_in_combat = true
	_clear_swing()


func _on_combat_ended(_victory: bool) -> void:
	_in_combat = false
	_clear_swing()
	end_hit_stop()
	clear_all()


func _enemy_cast(key: String, element: int, source_id: String, ally_id: String, windup: float) -> void:
	var visuals: EnemyVisualManager = get_tree().get_first_node_in_group(&"enemy_visual_manager") as EnemyVisualManager
	var source: Vector2 = visuals.spell_anchor(source_id, enemy_anchor) if visuals else enemy_anchor
	var destination: Vector2 = caster_anchor
	if not ally_id.is_empty():
		destination = visuals.spell_anchor(ally_id, source) if visuals else source
	var params: Dictionary = VFXRegistry.spell_params(key, element)
	var view: Vector2 = get_viewport().get_visible_rect().size
	var travel: Vector2 = (destination - source) * view
	var side: float = maxf(absf(travel.x), absf(travel.y)) + view.y * 0.58
	var duration: float = maxf(windup, 0.12)
	play_screen(&"enemy_cast", (source + destination) * 0.5, {
		"duration": duration, "scale": side / 512.0,
		"color": params.get("color", Color("b36aff")),
		"shader": {"travel": travel / side, "extent": side / view.y},
	})
	params["delay"] = maxf(0.0, duration - 0.06)
	play_screen(VFXRegistry.spell_effect(key, element), destination, params)
	var strength: float = VFXRegistry.spell_pulse_strength(key, element)
	if chromatic_pulse and ally_id.is_empty() and strength > 0.0:
		pulse(strength, destination, {"delay": duration})


func _on_spell_vfx_requested(anim_name: String, element: int, enemy_caster: String = "", enemy_target: String = "", windup: float = 0.35) -> void:
	if not _auto_allowed():
		return
	if _skip_spell_default:
		# The ability's VFXSequence replaces the element burst for this cast.
		_skip_spell_default = false
		return
	var key: String = anim_name.strip_edges().to_upper()
	if key == "EVERSHAW_FROST" or key == "EVERSHAW_BLIGHT":
		var poison: bool = key == "EVERSHAW_BLIGHT"
		var hue: Color = Color("42cf26") if poison else Color("428eff")
		var size: float = get_viewport().get_visible_rect().size.y / 512.0
		play_screen(&"witch_hex", enemy_anchor.lerp(caster_anchor, 0.65), {
			"color": hue, "secondary_color": Color("eeff86") if poison else Color("c4ffff"),
			"scale": size, "shader": {"poison": poison},
		})
		if chromatic_pulse:
			pulse(0.45, caster_anchor, {"delay": 0.35, "color": hue})
		return
	if not enemy_caster.is_empty():
		_enemy_cast(key, element, enemy_caster, enemy_target, windup)
		return
	var effect: StringName = VFXRegistry.spell_effect(anim_name, element)
	var base: Dictionary = VFXRegistry.spell_params(anim_name, element)
	var charge: Dictionary = base.duplicate()
	charge["duration"] = spell_charge_time
	play_screen(VFXRegistry.CHARGE_CIRCLE, caster_anchor, charge)
	var burst: Dictionary = base.duplicate()
	burst["delay"] = spell_charge_time * 0.85
	var land_at: Vector2 = caster_anchor if VFXRegistry.spell_lands_on_party(anim_name, element) else enemy_anchor
	if effect == VFXRegistry.SLASH_ARC:
		_slash_flip = not _slash_flip
		burst["shader"] = {"direction": -1.0 if _slash_flip else 1.0}
	play_screen(effect, land_at, burst)

	# Combo follow-up shader burst for multi-hit / heavy signature skills
	if key in ["OVERDRIVE", "SHADOW_STEP", "BLADE_STORM", "FERAL_POUNCE"]:
		var follow := base.duplicate()
		follow["delay"] = spell_charge_time * 0.85 + 0.12
		if key == "OVERDRIVE":
			follow["scale"] = 1.3
			play_screen(VFXRegistry.SHOCKWAVE, land_at, follow)
		else:
			follow["shader"] = {"direction": 1.0 if _slash_flip else -1.0}
			follow["scale"] = 1.55
			play_screen(VFXRegistry.SLASH_ARC, land_at, follow)
	elif key in ["SEISMIC_PALM", "ACID_SPIT"]:
		var wave := base.duplicate()
		wave["delay"] = spell_charge_time * 0.85 + 0.08
		wave["scale"] = 1.25
		play_screen(VFXRegistry.SHOCKWAVE, land_at, wave)

	var strength: float = VFXRegistry.spell_pulse_strength(anim_name, element)
	if chromatic_pulse and strength > 0.0:
		var pulse_params: Dictionary = {"delay": spell_charge_time * 0.85}
		if base.has("color"):
			pulse_params["color"] = base["color"]
		pulse(strength, land_at, pulse_params)


func _on_weapon_swing_requested(anim_name: String) -> void:
	_drop_stale_sequence()
	_pending_swing = anim_name
	_pending_swing_msec = Time.get_ticks_msec()
	_swing_hits = 0


func _on_throw_requested(_anim_name: String) -> void:
	_drop_stale_sequence()
	_pending_swing = ""
	_swing_hits = 0


## A swing / throw belongs to the ability announced in the same frame (CombatManager emits
## ability_vfx_started right before it). Any other swing is a basic attack: forget the template.
func _drop_stale_sequence() -> void:
	if _active_sequence != null and Engine.get_process_frames() != _sequence_frame:
		_active_sequence = null
		_skip_spell_default = false


## CombatManager emits enemy_damaged_visual the moment a hit lands (misses never emit it), so the
## slash / shockwave lines up with the damage number and the existing screen slice. Every enemy
## hit inside `multi_hit_window_sec` of the first one (ALL_ENEMY skills) gets its own effect.
func _on_enemy_damaged_visual(_enemy_id: String, _damage: int) -> void:
	if _pending_swing.is_empty() and _active_sequence == null:
		return
	var now: int = Time.get_ticks_msec()
	if now - _pending_swing_msec > int(swing_window_sec * 1000.0):
		_clear_swing()
		return
	if _swing_hits > 0 and now - _first_hit_msec > int(multi_hit_window_sec * 1000.0):
		_clear_swing()
		return
	if _swing_hits == 0:
		_first_hit_msec = now
	var swing: String = _pending_swing
	var seq: VFXSequence = _active_sequence
	var hit_index: int = _swing_hits
	_swing_hits += 1
	if not _auto_allowed():
		return
	if seq != null and seq.has_phase(VFXStep.Phase.HIT):
		play_sequence(seq, VFXStep.Phase.HIT, hit_index)
	if not swing.is_empty() and (seq == null or not seq.replace_default):
		play_swing_impact(swing, hit_index)


# ==============================================================================
# Skill / spell templates (VFXSequence)
# ==============================================================================

## CombatManager: a skill / spell is being used. Plays the ability's VFXSequence CAST steps now and
## arms its HIT steps for the enemy hits that follow. No sequence = the default effects.
func _on_ability_vfx_started(ability: Resource, caster_is_player: bool, _target_count: int) -> void:
	_active_sequence = null
	_skip_spell_default = false
	if not _auto_allowed() or not caster_is_player or ability == null:
		return
	var seq: VFXSequence = ability.get(&"vfx_sequence") as VFXSequence if &"vfx_sequence" in ability else null
	if seq == null:
		return
	_active_sequence = seq
	_sequence_frame = Engine.get_process_frames()
	_pending_swing = ""
	_pending_swing_msec = Time.get_ticks_msec()
	_swing_hits = 0
	_skip_spell_default = seq.replace_default
	play_sequence(seq, VFXStep.Phase.CAST)


## Plays one phase of a template. hit_index > 0 (further enemies of an ALL_ENEMY ability) shifts
## TARGET-anchored steps sideways like play_swing_impact. Returns the effect nodes started.
func play_sequence(seq: VFXSequence, phase: VFXStep.Phase = VFXStep.Phase.HIT, hit_index: int = 0) -> Array[Node]:
	var started: Array[Node] = []
	if seq == null or not enabled:
		return started
	var view: Vector2 = get_viewport().get_visible_rect().size
	var px_scale: float = view.y / 720.0 if view.y > 0.0 else 1.0
	for step: VFXStep in seq.steps_for(phase):
		var anchor_n: Vector2 = _anchor_point(step.anchor)
		if step.anchor == VFXStep.Anchor.TARGET:
			anchor_n.x += _hit_spread(hit_index)
		var pos: Vector2 = anchor_n * view + step.offset * px_scale
		var params: Dictionary = step.to_params()
		params["space"] = VFXRegistry.SPACE_SCREEN
		var node: Node = play(step.effect, pos, params)
		if node != null:
			started.append(node)
		if step.pulse > 0.0 and chromatic_pulse and hit_index == 0:
			var pn: Node = pulse(step.pulse, pos / view if view.x > 0.0 else Vector2(0.5, 0.5), {"delay": step.time})
			if pn != null:
				started.append(pn)
		if step.hit_stop > 0.0 and hit_index == 0:
			_hit_stop_after(step.time, step.hit_stop)
	return started


func _anchor_point(anchor: VFXStep.Anchor) -> Vector2:
	match anchor:
		VFXStep.Anchor.CASTER:
			return caster_anchor
		VFXStep.Anchor.SCREEN_CENTER:
			return Vector2(0.5, 0.5)
		_:
			return enemy_anchor


## Normalised x shift for the n-th enemy hit of one action: 0, +0.14, -0.14, +0.28...
func _hit_spread(hit_index: int) -> float:
	if hit_index <= 0:
		return 0.0
	return (0.14 * float((hit_index + 1) / 2)) * (1.0 if hit_index % 2 == 1 else -1.0)


func _hit_stop_after(delay: float, seconds: float) -> void:
	if delay <= 0.0:
		hit_stop(seconds)
		return
	await get_tree().create_timer(delay).timeout
	if enabled:
		hit_stop(seconds)


## Plays the impact for a weapon swing clip name ("sword_swing", "katana_swing", "staff_bash"...).
## hit_index spreads extra hits of one swing sideways across the enemy row.
func play_swing_impact(swing: String, hit_index: int = 0) -> void:
	var effect: StringName = VFXRegistry.impact_effect_for_swing(swing)
	if effect == &"":
		return
	var params: Dictionary = VFXRegistry.impact_params_for_swing(swing)
	var at: Vector2 = enemy_anchor + Vector2(_hit_spread(hit_index), 0.0)
	if effect == VFXRegistry.SLASH_ARC:
		_slash_flip = not _slash_flip
		var sh: Dictionary = {"direction": -1.0 if _slash_flip else 1.0}
		params["shader"] = sh
	play_screen(effect, at, params)
	if hit_index > 0:
		return
	match VFXRegistry.swing_kind(swing):
		"blade":
			hit_stop()
		"blunt":
			hit_stop(hit_stop_sec * 1.5)
			if chromatic_pulse:
				pulse(0.6, at)


func _clear_swing() -> void:
	_pending_swing = ""
	_swing_hits = 0
	_active_sequence = null
	_skip_spell_default = false


## Handler for `SignalBus.vfx_requested(effect_id, target, params)`.
func _on_vfx_requested(effect_id: StringName, target: Variant, params: Dictionary) -> void:
	play(effect_id, target, params)


# ==============================================================================
# Placement / pooling
# ==============================================================================

func _place_screen(node: Node, target: Variant, params: Dictionary) -> bool:
	var n2d: Node2D = node as Node2D
	if n2d == null:
		push_warning("VFXManager: screen effect root must be a Node2D")
		return false
	if n2d.get_parent() != _layer:
		if n2d.get_parent() != null:
			n2d.get_parent().remove_child(n2d)
		_layer.add_child(n2d)
	n2d.position = screen_position_for(target, params)
	return true


func _place_world(node: Node, target: Variant, params: Dictionary) -> void:
	var n3d: Node3D = node as Node3D
	if n3d == null:
		return
	var anchor: Node3D = target as Node3D if target is Node3D else null
	var parent: Node = params.get("parent") as Node if params.get("parent") is Node else null
	if parent == null and anchor != null and VFXParams.get_bool(params, "attach", false):
		parent = anchor
	if parent == null:
		parent = get_tree().current_scene if get_tree().current_scene != null else self
	parent.add_child(n3d)
	var offset: Vector3 = params["offset"] as Vector3 if params.get("offset") is Vector3 else node_world_offset
	if anchor != null:
		n3d.global_position = anchor.global_position + offset
	elif target is Vector3:
		var off: Vector3 = params["offset"] as Vector3 if params.get("offset") is Vector3 else Vector3.ZERO
		n3d.global_position = (target as Vector3) + off


## Screen (canvas) position for any supported `at`.
func screen_position_for(target: Variant, params: Dictionary = {}) -> Vector2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var pos: Vector2 = view * enemy_anchor
	if target is Vector2:
		var v: Vector2 = target as Vector2
		pos = v * view if VFXParams.get_bool(params, "normalized", false) else v
	elif target is Control:
		pos = (target as Control).get_global_rect().get_center()
	elif target is Node2D:
		pos = (target as Node2D).get_global_transform_with_canvas().origin
	elif target is Vector3 or target is Node3D:
		var world: Vector3 = (target as Node3D).global_position + node_world_offset if target is Node3D else target as Vector3
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null and not cam.is_position_behind(world):
			pos = cam.unproject_position(world)
	if params.get("offset") is Vector2:
		pos += params["offset"] as Vector2
	return pos


func _acquire(effect: StringName, space: StringName) -> Node:
	if space == VFXRegistry.SPACE_SCREEN and _pool.has(effect):
		var free_list: Array = _pool[effect] as Array
		while not free_list.is_empty():
			var reused: Node = free_list.pop_back() as Node
			if is_instance_valid(reused):
				return reused
	var path: String = VFXRegistry.scene_path(effect, space, _registry)
	if path.is_empty():
		return null
	var packed: PackedScene = _scene_cache.get(path) as PackedScene
	if packed == null:
		packed = load(path) as PackedScene
		if packed == null:
			push_warning("VFXManager: cannot load %s" % path)
			return null
		_scene_cache[path] = packed
	var node: Node = packed.instantiate()
	if not (node.has_method(&"configure") and node.has_method(&"play") and node.has_signal(&"finished")):
		push_warning("VFXManager: %s does not implement configure/play/finished" % path)
		node.queue_free()
		return null
	node.set(&"auto_play", false)
	# Screen effects are pooled; world effects free themselves (their parent may be a map).
	node.set(&"free_on_finish", space != VFXRegistry.SPACE_SCREEN or pool_per_effect <= 0)
	return node


func _on_effect_finished(node: Node, effect: StringName, space: StringName) -> void:
	_active.erase(node)
	effect_finished.emit(effect)
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if space != VFXRegistry.SPACE_SCREEN:
		return
	var free_list: Array = _pool.get(effect, []) as Array
	if free_list.size() < pool_per_effect and bool(node.get(&"free_on_finish")) == false:
		free_list.append(node)
		_pool[effect] = free_list
	else:
		node.queue_free()


func _enforce_cap() -> void:
	_prune_active()
	while _active.size() >= max_concurrent and not _active.is_empty():
		var oldest: Node = _active[0]
		if is_instance_valid(oldest) and oldest.has_method(&"stop"):
			oldest.call(&"stop")
		# stop() emits finished -> _on_effect_finished erases it; make sure it is gone either way.
		_active.erase(oldest)


func _prune_active() -> void:
	var keep: Array[Node] = []
	for n: Node in _active:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			keep.append(n)
	_active = keep


func _resolve_enemy_node(enemy_id: String) -> Node3D:
	var mgr: Node = get_tree().get_first_node_in_group(&"enemy_visual_manager")
	if mgr != null and mgr.has_method(&"get_enemy_node"):
		return mgr.call(&"get_enemy_node", enemy_id) as Node3D
	return null
