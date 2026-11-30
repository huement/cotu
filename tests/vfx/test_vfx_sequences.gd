# res://tests/vfx/test_vfx_sequences.gd
extends GutTest
## VFXSequence templates: the starter .tres files and VFXManager playback (CAST / HIT phases,
## replacing the default effects, multi-target hits, basic attacks after a skill).

const MANAGER: Script = preload("res://vfx/VFXManager.gd")
const STARTERS: Array[String] = ["overdrive_strike", "shadow_flurry", "blade_storm", "fire_bolt", "static_nova", "purr_heal"]

var _mgr: Node = null


func before_each() -> void:
	_mgr = MANAGER.new()
	_mgr.set(&"listen_to_signal_bus", false)
	_mgr.set(&"prewarm_on_combat", false)
	add_child_autofree(_mgr)
	_mgr.call(&"_on_combat_started", null, [], "NORTH")


func after_each() -> void:
	Engine.time_scale = 1.0


func _skill_with(seq_id: String) -> SkillData:
	var s := SkillData.new()
	s.skill_id = "sk_test"
	s.vfx_sequence = VFXSequence.load_by_id(seq_id)
	return s


func _active() -> int:
	return int(_mgr.call(&"active_count"))


func test_starter_templates_load_and_use_known_effects() -> void:
	for id: String in STARTERS:
		var seq: VFXSequence = VFXSequence.load_by_id(id)
		assert_not_null(seq, id)
		if seq == null:
			continue
		assert_eq(str(seq.id), id)
		assert_false(seq.steps.is_empty(), "%s has steps" % id)
		for step: VFXStep in seq.steps:
			assert_true(VFXRegistry.has_effect(step.effect), "%s step effect %s" % [id, step.effect])


func test_load_by_id_none_and_unknown() -> void:
	assert_null(VFXSequence.load_by_id(""))
	assert_null(VFXSequence.load_by_id("NONE"))
	assert_false(VFXSequence.exists("no_such_template"))
	assert_true(VFXSequence.exists("overdrive_strike"))


func test_overdrive_strike_is_three_slashes_then_three_bursts() -> void:
	var seq: VFXSequence = VFXSequence.load_by_id("overdrive_strike")
	var hits: Array[VFXStep] = seq.steps_for(VFXStep.Phase.HIT)
	var effects: Array[StringName] = []
	for s: VFXStep in hits:
		effects.append(s.effect)
	assert_eq(effects, [&"slash_arc", &"slash_arc", &"slash_arc", &"fire_burst", &"fire_burst", &"fire_burst"] as Array[StringName])
	assert_almost_eq(seq.phase_length(VFXStep.Phase.HIT), 0.4, 0.001)


func test_skill_template_replaces_default_slash() -> void:
	_mgr.call(&"_on_ability_vfx_started", _skill_with("overdrive_strike"), true, 1)
	_mgr.call(&"_on_weapon_swing_requested", "sword_swing")
	assert_eq(_active(), 0, "nothing before the hit lands")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 30)
	# 6 steps + 1 pulse; no extra default slash
	assert_eq(_active(), 7)
	assert_true(bool(_mgr.call(&"is_hit_stopped")))


func test_basic_attack_after_skill_uses_default_slash() -> void:
	_mgr.call(&"_on_ability_vfx_started", _skill_with("overdrive_strike"), true, 1)
	_mgr.call(&"_on_weapon_swing_requested", "sword_swing")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 30)
	_mgr.call(&"clear_all")
	_mgr.call(&"end_hit_stop")
	# Next frame: a basic attack (no ability_vfx_started) must not replay the template.
	await get_tree().process_frame
	_mgr.call(&"_on_weapon_swing_requested", "katana_swing")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)
	assert_eq(_active(), 1)


func test_all_enemy_template_plays_per_hit() -> void:
	_mgr.call(&"_on_ability_vfx_started", _skill_with("blade_storm"), true, 3)
	_mgr.call(&"_on_weapon_swing_requested", "katana_swing")
	for i: int in 3:
		_mgr.call(&"_on_enemy_damaged_visual", "enemy_%d" % i, 10)
	assert_eq(_active(), 9, "3 steps x 3 enemies")


func test_spell_template_cast_then_hit_and_skips_default_burst() -> void:
	var spell := SpellData.new()
	spell.vfx_sequence = VFXSequence.load_by_id("fire_bolt")
	_mgr.call(&"_on_ability_vfx_started", spell, true, 1)
	assert_eq(_active(), 1, "charge circle on cast")
	_mgr.call(&"_on_spell_vfx_requested", "FIRE", ItemData.ElementalBase.FIRE)
	assert_eq(_active(), 1, "default charge + burst + pulse skipped")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 12)
	assert_eq(_active(), 3, "fire burst + pulse on hit")


func test_heal_template_is_cast_only() -> void:
	_mgr.call(&"_on_ability_vfx_started", _skill_with("purr_heal"), true, 1)
	assert_eq(_active(), 2)


func test_no_template_keeps_default_effects() -> void:
	_mgr.call(&"_on_ability_vfx_started", SkillData.new(), true, 1)
	_mgr.call(&"_on_spell_vfx_requested", "FIRE", ItemData.ElementalBase.FIRE)
	assert_eq(_active(), 3, "default charge + burst + pulse")


func test_enemy_caster_never_plays_party_template() -> void:
	_mgr.call(&"_on_ability_vfx_started", _skill_with("overdrive_strike"), false, 1)
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 30)
	assert_eq(_active(), 0)


func test_prewarm_fills_the_pool() -> void:
	_mgr.call(&"prewarm")
	var pool: Dictionary = _mgr.get(&"_pool") as Dictionary
	for id: StringName in VFXRegistry.effect_ids():
		assert_true(pool.has(id) and not (pool[id] as Array).is_empty(), "pool has %s" % id)
	await get_tree().process_frame
	await get_tree().process_frame
	var reused: Node = _mgr.call(&"play_screen", &"fire_burst", Vector2(0.5, 0.5)) as Node
	assert_true((pool[&"fire_burst"] as Array).is_empty(), "play takes the warm instance")
	assert_true((reused as CanvasItem).visible)
