# res://tests/vfx/test_vfx_manager.gd
extends GutTest
## VFXManager in the tree: play / pool / cap / signals / hit-stop. Uses a fresh manager instance
## (not the autoload) so the game's own VFXManager state is untouched.

const MANAGER: Script = preload("res://vfx/VFXManager.gd")

var _mgr: Node = null


func before_each() -> void:
	_mgr = MANAGER.new()
	_mgr.set(&"listen_to_signal_bus", false)
	add_child_autofree(_mgr)


func after_each() -> void:
	Engine.time_scale = 1.0


func test_every_effect_plays_on_screen() -> void:
	for id: StringName in VFXRegistry.effect_ids():
		var node: Node = _mgr.call(&"play_screen", id, Vector2(0.5, 0.5)) as Node
		assert_not_null(node, "screen %s" % id)
		assert_true(node is VFXEffect2D, "screen %s is VFXEffect2D" % id)
		assert_true((node as VFXEffect2D).is_playing(), "%s playing" % id)
	assert_eq(int(_mgr.call(&"active_count")), VFXRegistry.effect_ids().size())
	_mgr.call(&"clear_all")
	assert_eq(int(_mgr.call(&"active_count")), 0)


func test_world_effects_spawn_at_position() -> void:
	var anchor := Node3D.new()
	add_child_autofree(anchor)
	for id: StringName in [VFXRegistry.FIRE_BURST, VFXRegistry.ICE_BURST, VFXRegistry.LIGHTNING_BURST, VFXRegistry.SLASH_ARC]:
		var node: Node = _mgr.call(&"play", id, Vector3(1, 2, 3), {"parent": anchor}) as Node
		assert_true(node is VFXEffect3D, "world %s" % id)
		assert_almost_eq((node as Node3D).global_position, Vector3(1, 2, 3), Vector3.ONE * 0.001)


func test_unknown_or_disabled_returns_null() -> void:
	assert_null(_mgr.call(&"play", &"does_not_exist", Vector2.ZERO))
	_mgr.call(&"set_enabled", false)
	assert_null(_mgr.call(&"play", VFXRegistry.FIRE_BURST, Vector2.ZERO))


func test_concurrency_cap() -> void:
	_mgr.set(&"max_concurrent", 3)
	for i: int in 6:
		_mgr.call(&"play_screen", VFXRegistry.SHOCKWAVE, Vector2(0.5, 0.5))
	assert_true(int(_mgr.call(&"active_count")) <= 3)


func test_effect_finishes_and_is_pooled() -> void:
	watch_signals(_mgr)
	var node: Node = _mgr.call(&"play_screen", VFXRegistry.SCREEN_PULSE, Vector2(0.5, 0.5), {"duration": 0.05}) as Node
	assert_signal_emitted(_mgr, "effect_started")
	await wait_for_signal(_mgr.effect_finished, 2.0)
	assert_signal_emitted(_mgr, "effect_finished")
	var again: Node = _mgr.call(&"play_screen", VFXRegistry.SCREEN_PULSE, Vector2(0.5, 0.5)) as Node
	assert_same(again, node, "screen instance is reused from the pool")


func test_configure_resets_between_plays() -> void:
	var a: VFXEffect2D = _mgr.call(&"play_screen", VFXRegistry.FIRE_BURST, Vector2(0.5, 0.5), {"scale": 3.0}) as VFXEffect2D
	assert_almost_eq(a.effect_scale, 3.0, 0.0001)
	a.configure({})
	assert_almost_eq(a.effect_scale, 1.0, 0.0001)


func test_hit_stop_slows_then_restores() -> void:
	Engine.time_scale = 1.0
	_mgr.call(&"hit_stop", 0.05)
	assert_true(bool(_mgr.call(&"is_hit_stopped")))
	assert_lt(Engine.time_scale, 0.5)
	# Real-time wait: the stop must end even though game time is slowed.
	var start: int = Time.get_ticks_msec()
	while bool(_mgr.call(&"is_hit_stopped")) and Time.get_ticks_msec() - start < 2000:
		await get_tree().process_frame
	assert_false(bool(_mgr.call(&"is_hit_stopped")))
	assert_almost_eq(Engine.time_scale, 1.0, 0.0001)


func test_hit_stop_zero_is_noop() -> void:
	_mgr.call(&"hit_stop", 0.0)
	assert_false(bool(_mgr.call(&"is_hit_stopped")))


func test_pulse_strength_zero_is_noop() -> void:
	assert_null(_mgr.call(&"pulse", 0.0))
	assert_not_null(_mgr.call(&"pulse", 1.0))


func test_connects_to_signal_bus() -> void:
	_mgr.call(&"_connect_signal_bus")
	for sig: StringName in [&"combat_started", &"combat_ended", &"spell_vfx_requested", &"weapon_swing_requested", &"enemy_damaged_visual", &"vfx_requested"]:
		assert_gt(SignalBus.get_signal_connection_list(sig).filter(
			func(c: Dictionary) -> bool: return (c["callable"] as Callable).get_object() == _mgr).size(), 0, "listens to %s" % sig)


## Drives the handlers directly: emitting combat_started / combat_ended on the real SignalBus
## would also run CombatManager and the autoload VFXManager.
func test_combat_flow() -> void:
	_mgr.call(&"_on_spell_vfx_requested", "FIRE", ItemData.ElementalBase.FIRE)
	assert_eq(int(_mgr.call(&"active_count")), 0, "outside combat nothing plays (combat_only)")
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	_mgr.call(&"_on_spell_vfx_requested", "BOLT", ItemData.ElementalBase.BOLT)
	# charge circle + lightning burst + chromatic pulse
	assert_eq(int(_mgr.call(&"active_count")), 3)
	_mgr.call(&"_on_weapon_swing_requested", "sword_swing")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 12)
	assert_true(bool(_mgr.call(&"is_hit_stopped")), "blade impact hit-stops")
	assert_eq(int(_mgr.call(&"active_count")), 4)
	_mgr.call(&"_on_vfx_requested", VFXRegistry.ICE_BURST, null, {})
	assert_eq(int(_mgr.call(&"active_count")), 5)
	_mgr.call(&"_on_combat_ended", true)
	assert_eq(int(_mgr.call(&"active_count")), 0)
	assert_false(bool(_mgr.call(&"is_hit_stopped")))
	assert_almost_eq(Engine.time_scale, 1.0, 0.0001)


func test_heal_spell_lands_on_party_side() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	_mgr.call(&"_on_spell_vfx_requested", "LIFE", ItemData.ElementalBase.LIFE)
	# charge circle + burst, no chromatic pulse for heals
	assert_eq(int(_mgr.call(&"active_count")), 2)


func test_sword_and_katana_hits_slash_when_damage_lands() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	for clip: String in ["sword_swing", "katana_swing"]:
		_mgr.call(&"clear_all")
		_mgr.call(&"_on_weapon_swing_requested", clip)
		assert_eq(int(_mgr.call(&"active_count")), 0, "%s: nothing before the hit lands" % clip)
		_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)
		assert_eq(int(_mgr.call(&"active_count")), 1, "%s: slash on hit" % clip)
		var node: VFXEffect2D = _mgr.get(&"_active")[0] as VFXEffect2D
		assert_eq(node.effect_id, VFXRegistry.SLASH_ARC)
		_mgr.call(&"end_hit_stop")


func test_miss_or_no_swing_plays_nothing() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	# Spell / DOT damage with no swing pending.
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)
	assert_eq(int(_mgr.call(&"active_count")), 0)
	# A throw clears the pending swing.
	_mgr.call(&"_on_weapon_swing_requested", "sword_swing")
	_mgr.call(&"_on_throw_requested", "knife_throw")
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 10)
	assert_eq(int(_mgr.call(&"active_count")), 0)


func test_all_enemy_swing_slashes_each_target_once() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	_mgr.call(&"_on_weapon_swing_requested", "katana_swing")
	for i: int in 3:
		_mgr.call(&"_on_enemy_damaged_visual", "enemy_%d" % i, 10)
	assert_eq(int(_mgr.call(&"active_count")), 3)
	# Later damage (a DOT tick next turn) does not reuse the old swing.
	_mgr.set(&"_first_hit_msec", Time.get_ticks_msec() - 5000)
	_mgr.call(&"_on_enemy_damaged_visual", "enemy_0", 3)
	assert_eq(int(_mgr.call(&"active_count")), 3)


func test_enemy_cast_uses_element_without_animation_and_lands_on_party() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	_mgr.set(&"chromatic_pulse", false)
	for animation: String in ["", "NONE", "UNKNOWN"]:
		_mgr.call(&"_on_spell_vfx_requested", animation, ItemData.ElementalBase.WATER, "enemy_1", "", 0.52)
		var active: Array = _mgr.get("_active") as Array
		assert_eq(active.size(), 2)
		var cast: VFXEffect2D = active[0] as VFXEffect2D
		var impact: VFXEffect2D = active[1] as VFXEffect2D
		assert_eq(cast.effect_id, &"enemy_cast")
		assert_almost_eq(cast.duration, 0.52, 0.001)
		assert_eq(impact.effect_id, VFXRegistry.ICE_BURST)
		assert_eq(impact.position, get_viewport().get_visible_rect().size * (_mgr.get("caster_anchor") as Vector2))
		_mgr.call(&"clear_all")


func test_enemy_heal_stays_on_enemy_side_and_witch_keeps_custom_magic() -> void:
	_mgr.call(&"_on_combat_started", null, [], "NORTH")
	_mgr.call(&"_on_spell_vfx_requested", "LIFE", ItemData.ElementalBase.LIFE, "enemy_0", "enemy_0", 0.35)
	var active: Array = _mgr.get("_active") as Array
	assert_eq(active.size(), 2)
	var heal: VFXEffect2D = active[1] as VFXEffect2D
	assert_eq(heal.position, get_viewport().get_visible_rect().size * (_mgr.get("enemy_anchor") as Vector2))
	_mgr.call(&"clear_all")
	_mgr.set(&"chromatic_pulse", false)
	for animation: String in ["EVERSHAW_FROST", "EVERSHAW_BLIGHT"]:
		_mgr.call(&"_on_spell_vfx_requested", animation, ItemData.ElementalBase.DARK, "enemy_0", "", 0.35)
		active = _mgr.get("_active") as Array
		assert_eq(active.size(), 1)
		assert_eq((active[0] as VFXEffect2D).effect_id, &"witch_hex")
		_mgr.call(&"clear_all")
