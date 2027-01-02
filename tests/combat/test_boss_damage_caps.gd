# res://tests/combat/test_boss_damage_caps.gd
extends GutTest
## The Fero Shaw boss must hurt without wiping a healthy party in one attack.

const DUNGEON: String = "res://Scenes/Dungeons/FeroShawDungeon.tscn"


func _boss_pack() -> Array[Resource]:
	var map: Node = (load(DUNGEON) as PackedScene).instantiate()
	var boss: BossEnemy = map.get_node("Rooms/BossChamber/Boss") as BossEnemy
	boss.level = 4 # the sheet's level, set here because the node is not in the tree
	boss._setup_enemy_group()
	boss._apply_stat_multiplier()
	var pack: Array[Resource] = boss.enemy_group.duplicate()
	map.free()
	# The dungeon's chest scene has a stale UID that Godot warns about; it has nothing to do with the boss.
	for err: Variant in get_errors():
		if err.contains_text("invalid UID"):
			err.handled = true
	return pack


func _hero(hp: int, front: bool = true) -> Combatant:
	return Combatant.new("party_slot_0", "Cat", 10.0, true, 0, hp, hp, 0, 0, 10, 2, CatCharacter.new(), front)


func test_boss_hits_less_than_half_as_hard_with_the_same_hp() -> void:
	var boss: Combatant = CombatManager._build_enemy_combatant(_boss_pack()[1], 1, 3)
	assert_between(boss.max_hp, 220, 240)
	assert_lte(boss.strength, 42, "was 84 before the rebalance")
	var punk: Combatant = CombatManager._build_enemy_combatant(_boss_pack()[0], 0, 3)
	assert_lt(punk.strength, boss.strength, "the boss is still the hardest hitter")


func test_caps_follow_the_kind_of_attack() -> void:
	var boss: Combatant = CombatManager._build_enemy_combatant(_boss_pack()[1], 1, 3)
	var cat: Combatant = _hero(40)
	assert_eq(CombatMath.cap_enemy_hit(boss, cat, 999, false, false), 20)
	assert_eq(CombatMath.cap_enemy_hit(boss, cat, 999, true, false), 14)
	assert_eq(CombatMath.cap_enemy_hit(boss, cat, 999, true, true), 7, "DEFEND halves it again")
	assert_eq(CombatMath.cap_enemy_hit(boss, cat, 3, true, false), 3, "small hits are untouched")
	assert_eq(CombatMath.cap_enemy_hit(cat, boss, 999, false, false), 999, "the party is never capped")
	var punk: Combatant = CombatManager._build_enemy_combatant(_boss_pack()[0], 0, 3)
	assert_eq(CombatMath.cap_enemy_hit(punk, cat, 999, false, false), 999, "minions have no cap")


func test_weakest_party_survives_two_charged_attacks() -> void:
	var old: Array[Combatant] = CombatManager.combatants
	var boss: Combatant = CombatManager._build_enemy_combatant(_boss_pack()[1], 1, 3)
	var cat: Combatant = _hero(ClassProgression.MIN_MAX_HP)
	CombatManager.combatants = [cat, boss]
	CombatManager.is_combat_active = true
	CombatManager.is_transitioning_out = false
	CombatManager._is_resolving_action = true
	for i: int in 2:
		await CombatManager._execute_charged_assault(boss, CombatManager._battle_serial)
	CombatManager._reset_battle_state()
	CombatManager.combatants = old
	assert_lt(cat.current_hp, cat.max_hp)
	assert_gt(cat.current_hp, 0)
