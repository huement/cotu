# res://tests/combat/test_combatant.gd
extends GutTest


func test_flat_then_percent() -> void:
	var c := CombatFixtures.party(0, 20)
	c.add_effect(ActiveEffect.new("a", "A", 2, &"STAT_BUFF", &"strength", 10.0))
	c.add_effect(ActiveEffect.new("b", "B", 2, &"STAT_PCT", &"strength", 50.0))
	assert_eq(c.get_effective_strength(), 45) # (20 + 10) * 1.5


func test_same_id_refreshes_instead_of_stacking() -> void:
	var c := CombatFixtures.party(0)
	c.add_effect(ActiveEffect.new("a", "A", 2, &"STAT_BUFF", &"defense", 3.0))
	c.add_effect(ActiveEffect.new("a", "A", 5, &"STAT_BUFF", &"defense", 4.0))
	assert_eq(c.active_effects.size(), 1)
	assert_eq(c.active_effects[0].duration, 5)
	assert_eq(c.get_effective_defense(), 9)


func test_shields_soak_and_expire() -> void:
	var c := CombatFixtures.party(0)
	c.add_effect(ActiveEffect.new("s", "Shield", 3, &"SHIELD", &"", 10.0))
	c.add_effect(ActiveEffect.new("m", "Ward", 3, &"MAGIC_SHIELD", &"", 10.0))
	assert_eq(c.absorb_with_shields(6, false), 0)
	assert_eq(c.absorb_with_shields(8, false), 4) # shield had 4 left, magic shield ignores physical
	assert_eq(c.active_effects.size(), 1)
	assert_eq(c.absorb_with_shields(15, true), 5)
	assert_true(c.active_effects.is_empty())


func test_cleanse_effects_respects_cure_tags_and_permanent_gear() -> void:
	var c := CombatFixtures.party(0)
	c.add_effect(ActiveEffect.new("eff_defense_up_1@BODY", "Defense Up I", -1, &"STAT_PCT", &"defense", 2.0))
	c.add_effect(ActiveEffect.new("eff_poison_1", "Poison I", 2, &"DOT", &"", 5.0))
	c.add_effect(ActiveEffect.new("eff_hp_burn_1", "HP Burn I", 2, &"DOT", &"", 5.0))

	var antidote_removed: Array[String] = c.cleanse_effects("ANTIDOTE")
	assert_eq(antidote_removed, ["Poison I"] as Array[String])
	assert_eq(c.active_effects.size(), 2)

	var cleanse_removed: Array[String] = c.cleanse_effects("CLEANSE")
	assert_eq(cleanse_removed, ["HP Burn I"] as Array[String])
	assert_eq(c.active_effects.size(), 1, "permanent gear buff must survive Cleanse")


func test_dispel_positive_effects_strips_timed_buffs_not_permanent_gear() -> void:
	var c := CombatFixtures.party(0)
	c.add_effect(ActiveEffect.new("eff_attack_up_1@RIGHT_HAND", "Attack Up I", -1, &"STAT_PCT", &"strength", 2.0))
	c.add_effect(ActiveEffect.new("eff_evasion_up_3", "Evasion Up III", 3, &"STAT_BUFF", &"evasion", 20.0))
	c.add_effect(ActiveEffect.new("eff_poison_1", "Poison I", 2, &"DOT", &"", 5.0))

	var dispelled: Array[String] = c.dispel_positive_effects()
	assert_eq(dispelled, ["Evasion Up III"] as Array[String])
	assert_eq(c.active_effects.size(), 2, "permanent gear buff and negative poison survive Dispel")
