extends GutTest


func test_physical_skill_scales_with_str_and_weapon_attack() -> void:
	var weak_cat: Combatant = CombatFixtures.party(0, 10)
	weak_cat.weapon_attack = 0
	var strong_cat: Combatant = CombatFixtures.party(0, 40)
	strong_cat.weapon_attack = 20

	var sk: SkillData = CombatFixtures.skill(25, ItemData.EffectElement.BLADE)
	var p_weak: float = CombatMath.ability_power(weak_cat, sk, &"SKILL")
	var p_strong: float = CombatMath.ability_power(strong_cat, sk, &"SKILL")
	assert_gt(p_strong, p_weak, "Physical skill potency should scale with STR + weapon ATK")
	assert_almost_eq(p_weak, 30.0, 0.01, "25 base + 10 * 0.5 = 30.0")
	assert_almost_eq(p_strong, 45.0, 0.01, "25 base + 40 * 0.5 = 45.0")


func test_weapon_reach_compiled_and_row_math() -> void:
	var lance: ItemData = load("res://Data/Items/Equipment/WeapAmazonRegularPrimary.tres") as ItemData
	var turbo_lance: ItemData = load("res://Data/Items/Equipment/WeapAmazonAdvancedPrimary.tres") as ItemData
	var crossbow: ItemData = load("res://Data/Items/Equipment/WeapWardenRegularPrimary.tres") as ItemData
	var katana: ItemData = load("res://Data/Items/Equipment/WeapMonoKatana.tres") as ItemData
	assert_eq(lance.reach, "M", "Steel Lance should have Medium reach")
	assert_eq(turbo_lance.reach, "M", "Turbo Lance should have Medium reach")
	assert_eq(crossbow.reach, "L", "Crossbow should have Long reach")
	assert_eq(katana.reach, "S", "Mono-Katana should have Short reach")

	var back_attacker: Combatant = CombatFixtures.party(3, 20)
	var front_enemy: Combatant = CombatFixtures.enemy(0, 0, 0)
	var back_enemy: Combatant = CombatFixtures.enemy(1, 0, 0)
	back_enemy.is_front_row = false

	# Short melee halved from back row
	back_attacker.reach = "S"
	assert_eq(CombatMath.physical_damage(back_attacker, front_enemy, "BLADE", false, 1.5), 10)
	# Medium reach (lance) deals full damage from back row -> front row!
	back_attacker.reach = "M"
	assert_eq(CombatMath.physical_damage(back_attacker, front_enemy, "BLADE", false, 1.5), 20)
	# Front-row lance hits back-row enemy at full damage!
	back_attacker.is_front_row = true
	assert_eq(CombatMath.physical_damage(back_attacker, back_enemy, "BLADE", false, 1.5), 20)
	# Back-row lance into back-row enemy is halved
	back_attacker.is_front_row = false
	assert_eq(CombatMath.physical_damage(back_attacker, back_enemy, "BLADE", false, 1.5), 10)
	# Long reach hits full from back -> back
	back_attacker.reach = "L"
	assert_eq(CombatMath.physical_damage(back_attacker, back_enemy, "RANGED", false, 1.5), 20)


func test_taunt_forces_enemy_targeting_and_skills_compiled() -> void:
	var tank: Combatant = CombatFixtures.party(0, 10)
	var mage: Combatant = CombatFixtures.party(3, 10)
	var foe: Combatant = CombatFixtures.enemy(0, 15)
	tank.add_effect(ActiveEffect.new("eff_taunt", "Taunt", 2, &"TAUNT", &"", 1.0, tank.id))

	var all: Array[Combatant] = [tank, mage, foe]
	for _i: int in range(12):
		var chosen: Combatant = CombatTargeting.pick_opponent(all, foe, -1)
		assert_eq(chosen, tank, "Enemy single-target attacks must target taunting ally")

	var sk_taunt: SkillData = load("res://Data/Skills/SkTaunt.tres") as SkillData
	var sk_parry: SkillData = load("res://Data/Skills/SkParry.tres") as SkillData
	assert_not_null(sk_taunt, "SkTaunt.tres should compile")
	assert_not_null(sk_parry, "SkParry.tres should compile")
	assert_eq(sk_taunt.effect_type, SkillData.EffectType.TAUNT)
	assert_eq(sk_parry.effect_type, SkillData.EffectType.PARRY)


func test_boss_immunities_and_multi_element_resists_compiled() -> void:
	var slime_lord: EnemyData = load("res://Data/Enemies/EnSlimeLord.tres") as EnemyData
	var lake_monster: EnemyData = load("res://Data/Enemies/EnLakeMonster.tres") as EnemyData
	var dread_golem: EnemyData = load("res://Data/Enemies/EnDreadGolem.tres") as EnemyData

	assert_true(slime_lord.immune_statuses.has("STUN"), "Slime Lord should be immune to STUN")
	assert_true(slime_lord.immune_statuses.has("FREEZE"), "Slime Lord should be immune to FREEZE")
	assert_true(slime_lord.immune_statuses.has("POISON"), "Slime Lord should be immune to POISON")
	assert_almost_eq(float(slime_lord.resist_elements.get(ItemData.EffectElement.BASH, 0.0)), 0.5, 0.01)

	assert_true(lake_monster.immune_statuses.has("STUN"), "Sea Monster should be immune to STUN")
	assert_almost_eq(float(lake_monster.resist_elements.get(ItemData.EffectElement.BASH, 0.0)), 0.5, 0.01)
	assert_almost_eq(float(lake_monster.resist_elements.get(ItemData.EffectElement.RANGED, 0.0)), 0.35, 0.01)

	assert_true(dread_golem.immune_statuses.has("STUN"), "Dread Golem should be immune to STUN")
	assert_almost_eq(float(dread_golem.resist_elements.get(ItemData.EffectElement.BLADE, 0.0)), 0.5, 0.01)

	var c: Combatant = CombatFixtures.enemy(0, 20)
	c.immune_statuses = ["STUN", "FREEZE"]
	assert_true(c.is_immune_to_status("eff_stun_1", &"SKIP_TURN"), "STUN immunity blocks eff_stun_1")
	assert_true(c.is_immune_to_status("eff_freeze_1", &"SKIP_TURN"), "FREEZE immunity blocks eff_freeze_1")
	assert_false(c.is_immune_to_status("eff_poison_1", &"DOT"), "Non-poison-immune boss can still be poisoned")


func test_enemy_combat_fx_shader_loads() -> void:
	var sh: Shader = load("res://Shaders/enemy_combat_fx.gdshader") as Shader
	assert_not_null(sh, "enemy_combat_fx.gdshader should load cleanly")
