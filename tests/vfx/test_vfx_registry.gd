# res://tests/vfx/test_vfx_registry.gd
extends GutTest
## Pure mapping tests for VFXRegistry / VFXParams / VFXParticles (no scene tree).


func test_every_effect_scene_exists() -> void:
	for id: StringName in VFXRegistry.effect_ids():
		var screen: String = VFXRegistry.scene_path(id, VFXRegistry.SPACE_SCREEN)
		assert_true(ResourceLoader.exists(screen), "%s screen scene %s" % [id, screen])
		var world: String = VFXRegistry.scene_path(id, VFXRegistry.SPACE_WORLD)
		assert_true(ResourceLoader.exists(world), "%s world scene %s" % [id, world])


func test_screen_pulse_falls_back_to_screen_scene_for_world() -> void:
	assert_eq(VFXRegistry.scene_path(VFXRegistry.SCREEN_PULSE, VFXRegistry.SPACE_WORLD),
		"res://vfx/effects/screen_pulse.tscn")


func test_unknown_effect() -> void:
	assert_false(VFXRegistry.has_effect(&"nope"))
	assert_eq(VFXRegistry.scene_path(&"nope", VFXRegistry.SPACE_SCREEN), "")
	assert_almost_eq(VFXRegistry.default_duration(&"nope"), 0.6, 0.0001)


func test_resolve_space() -> void:
	assert_eq(VFXRegistry.resolve_space(Vector2.ZERO), VFXRegistry.SPACE_SCREEN)
	assert_eq(VFXRegistry.resolve_space(null), VFXRegistry.SPACE_SCREEN)
	assert_eq(VFXRegistry.resolve_space(Vector3.ZERO), VFXRegistry.SPACE_WORLD)
	assert_eq(VFXRegistry.resolve_space("enemy_1"), VFXRegistry.SPACE_WORLD)
	assert_eq(VFXRegistry.resolve_space(Vector3.ZERO, {"space": &"screen"}), VFXRegistry.SPACE_SCREEN)


func test_spell_effect_by_element() -> void:
	assert_eq(VFXRegistry.spell_effect("", ItemData.ElementalBase.FIRE), VFXRegistry.FIRE_BURST)
	assert_eq(VFXRegistry.spell_effect("", ItemData.ElementalBase.WATER), VFXRegistry.ICE_BURST)
	assert_eq(VFXRegistry.spell_effect("", ItemData.ElementalBase.EARTH), VFXRegistry.SHOCKWAVE)
	assert_eq(VFXRegistry.spell_effect("", ItemData.ElementalBase.BOLT), VFXRegistry.LIGHTNING_BURST)
	assert_eq(VFXRegistry.spell_effect("", ItemData.ElementalBase.DARK), VFXRegistry.ARCANE_BURST)


func test_spell_anim_wins_over_element() -> void:
	assert_eq(VFXRegistry.spell_effect("bolt", ItemData.ElementalBase.FIRE), VFXRegistry.LIGHTNING_BURST)
	assert_eq(VFXRegistry.spell_effect(" Ice ", ItemData.ElementalBase.NONE), VFXRegistry.ICE_BURST)


func test_every_spell_animation_in_csv_maps_to_an_effect() -> void:
	var f: FileAccess = FileAccess.open("res://Data/Spells.csv", FileAccess.READ)
	assert_not_null(f)
	var header: PackedStringArray = f.get_csv_line()
	var col: int = header.find("animation")
	assert_true(col >= 0, "Spells.csv has an animation column")
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() <= col:
			continue
		var anim: String = row[col]
		if anim.is_empty() or anim == "NONE":
			continue
		assert_ne(VFXRegistry.effect_for_spell_anim(anim), &"", "spell anim %s has a shader burst" % anim)


func test_heals_land_on_party_without_pulse() -> void:
	assert_true(VFXRegistry.spell_lands_on_party("LIFE", ItemData.ElementalBase.LIFE))
	assert_false(VFXRegistry.spell_lands_on_party("FIRE", ItemData.ElementalBase.FIRE))
	assert_eq(VFXRegistry.spell_pulse_strength("LIFE", ItemData.ElementalBase.LIFE), 0.0)
	assert_gt(VFXRegistry.spell_pulse_strength("BOLT", ItemData.ElementalBase.BOLT), 0.0)


func test_element_colors() -> void:
	assert_eq(VFXRegistry.color_for_element(ItemData.ElementalBase.NONE), VFXParams.KEEP_COLOR)
	assert_true(VFXRegistry.spell_params("", ItemData.ElementalBase.FIRE).has("color"))
	assert_false(VFXRegistry.spell_params("", ItemData.ElementalBase.NONE).has("color"))
	assert_true(VFXRegistry.spell_params("SMOKE", ItemData.ElementalBase.NONE).has("color"))


func test_swing_kinds() -> void:
	assert_eq(VFXRegistry.swing_kind("sword_swing"), "blade")
	assert_eq(VFXRegistry.swing_kind("unarmed_swing"), "blunt")
	assert_eq(VFXRegistry.swing_kind("staff_bash"), "blunt")
	assert_eq(VFXRegistry.swing_kind("bow_shot"), "ranged")
	assert_eq(VFXRegistry.swing_kind("potion_throw"), "throw")
	assert_eq(VFXRegistry.swing_kind("NONE"), "")
	assert_eq(VFXRegistry.swing_kind("weird_custom_clip"), "blade")


func test_impact_effects() -> void:
	assert_eq(VFXRegistry.impact_effect_for_swing("sword_swing"), VFXRegistry.SLASH_ARC)
	assert_eq(VFXRegistry.impact_effect_for_swing("staff_bash"), VFXRegistry.SHOCKWAVE)
	assert_eq(VFXRegistry.impact_effect_for_swing("bow_shot"), VFXRegistry.SHOCKWAVE)
	assert_eq(VFXRegistry.impact_effect_for_swing("potion_throw"), &"")


func test_params_readers() -> void:
	var p: Dictionary = {"duration": 2, "color": Color.RED, "flag": true, "shader": {"a": 1}}
	assert_almost_eq(VFXParams.get_float(p, "duration", 0.0), 2.0, 0.0001)
	assert_almost_eq(VFXParams.get_float(p, "color", 5.0), 5.0, 0.0001)
	assert_eq(VFXParams.get_color(p, "color", Color.BLUE), Color.RED)
	assert_true(VFXParams.get_bool(p, "flag", false))
	assert_eq(VFXParams.get_dict(p, "shader"), {"a": 1})
	assert_eq(VFXParams.get_dict(p, "missing"), {})


func test_particle_mode_decision() -> void:
	assert_true(VFXParticles.should_use_cpu(VFXParticles.Mode.CPU, false, false))
	assert_false(VFXParticles.should_use_cpu(VFXParticles.Mode.GPU, true, true))
	assert_false(VFXParticles.should_use_cpu(VFXParticles.Mode.AUTO, false, false))
	assert_true(VFXParticles.should_use_cpu(VFXParticles.Mode.AUTO, true, false))
	assert_true(VFXParticles.should_use_cpu(VFXParticles.Mode.AUTO, false, true))
