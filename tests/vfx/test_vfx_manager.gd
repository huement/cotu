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
	for sig: StringName in [&"combat_started", &"combat_ended", &"spell_vfx_requested", &"weapon_swing_requested", &"weapon_impact_occurred", &"vfx_requested"]:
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
	_mgr.call(&"_on_weapon_impact_occurred")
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
