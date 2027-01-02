# res://tests/combat/test_ember_flasks.gd
extends GutTest
## Ember Flasks: an equippable potion weapon that hits with its element, and can be thrown from the pack.

const EMBER: String = "res://Data/Items/Equipment/WeapFlaskEmber.tres"
const MAGIC: int = ItemData.EffectElement.MAGIC

var _bag: Inventory
var _old_bag: Inventory


func before_each() -> void:
	CombatManager._reset_battle_state()
	_old_bag = GameState.inventory
	_bag = Inventory.new()
	GameState.inventory = _bag


func after_each() -> void:
	CombatManager._reset_battle_state()
	GameState.inventory = _old_bag


func _ember(amount: int = 1) -> ItemData:
	var flask := (load(EMBER) as ItemData).duplicate() as ItemData
	flask.quantity = amount
	return flask


func _cat(profession: String, held: ItemData = null) -> CatCharacter:
	var cat := CatCharacter.new()
	cat.profession = load("res://Data/Classes/%s.tres" % profession) as ProfessionData
	cat.breed = load("res://Data/Races/Abyssinian.tres") as CatBreed
	if held != null:
		cat.equip_item("RIGHT_HAND", held)
	return cat


func test_it_is_a_flask_weapon_and_a_throwable() -> void:
	var flask: ItemData = _ember()
	assert_not_null(flask.icon)
	assert_true(FlaskBrewing.is_flask(flask) and CombatMath.is_ammo_item(flask) and flask.is_throwable)
	assert_false(CombatMath.is_throw_blade_or_star(flask), "not Deadly Throw ammo")
	assert_eq(flask.get_throw_anim(), "potion_throw")
	assert_true(_cat("Maester").can_equip_item(flask))
	assert_false(_cat("Spartan").can_equip_item(flask))


func test_basic_attack_uses_the_element() -> void:
	var ember: Combatant = CombatManager._build_player_combatant(_cat("Maester", _ember(5)), 0)
	assert_eq(ember.attack_type, "RANGED")
	assert_eq(ember.weapon_element, MAGIC)
	assert_eq(ember.on_hit_statuses, [{ "id": "eff_hp_burn_1", "chance": 0.35 }] as Array[Dictionary])
	var normal: int = CombatMath.physical_damage(ember, CombatFixtures.enemy(0), "RANGED", false, 2.0)
	var weak: int = CombatMath.physical_damage(ember, CombatFixtures.enemy(0, 12, 4, 40, MAGIC), "RANGED", false, 2.0)
	assert_eq(weak, normal * 2)
	var warded: Combatant = CombatFixtures.enemy(0)
	warded.element_resists[MAGIC] = 0.5
	assert_almost_eq(CombatMath.physical_damage(ember, warded, "RANGED", false, 2.0), roundi(normal * 0.5), 1)
	assert_eq(CombatMath.weapon_hit_element(ember, "UNARMED"), int(ItemData.EffectElement.BASH), "fists are not on fire")
	assert_eq(CombatMath.skill_element(ember, AbilityLibrary.skill_by_id("sk_dual_flask")), MAGIC)


func test_plain_flasks_and_enchanted_swords_are_unchanged() -> void:
	var plain: Combatant = CombatManager._build_player_combatant(_cat("Maester", FlaskBrewing.flask_for_level(1).duplicate() as ItemData), 0)
	assert_eq(CombatMath.weapon_hit_element(plain, "RANGED"), int(ItemData.EffectElement.RANGED))
	var ignis := load("res://Data/Items/Equipment/WeapIgnisBlade.tres") as ItemData
	var sword: Combatant = CombatManager._build_player_combatant(_cat("Spartan", ignis.duplicate() as ItemData), 0)
	assert_eq(CombatMath.weapon_hit_element(sword, "BLADE"), int(ItemData.EffectElement.BLADE))
	assert_eq(sword.on_hit_statuses, [{ "id": "eff_hp_burn_1", "chance": 0.5 }] as Array[Dictionary])


func test_element_and_burn_follow_the_flask_in_hand() -> void:
	var cat: CatCharacter = _cat("Maester", _ember())
	_bag.add_item(FlaskBrewing.flask_for_level(1), 3)
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	CombatManager._consume_ranged_ammo(actor)
	CombatManager._reload_flasks(actor)
	assert_eq(actor.weapon_element, int(ItemData.EffectElement.NONE))
	assert_eq(actor.on_hit_statuses.size(), 0)
	cat.unequip_item("RIGHT_HAND")
	_bag.add_item(_ember(), 2)
	CombatManager._reload_flasks(actor)
	assert_eq(actor.weapon_element, MAGIC)
	assert_eq(actor.on_hit_statuses.size(), 1)


func test_throw_from_the_pack_by_a_class_that_cannot_equip_it() -> void:
	var thrower: Combatant = CombatManager._build_player_combatant(_cat("Spartan"), 0)
	var flask: ItemData = _ember()
	flask.effect_amount = 1.0 # always burns
	var foe: Combatant = CombatFixtures.enemy(0, 12, 4, 5000, MAGIC, 1.0)
	seed(1)
	for _i: int in range(10):
		CombatManager._throw_item(thrower, flask, [foe] as Array[Combatant])
	assert_lt(foe.current_hp, foe.max_hp)
	assert_true(foe.active_effects.any(func(e: ActiveEffect) -> bool: return "burn" in e.id))


func test_attack_and_item_throw_in_a_battle() -> void:
	var cat: CatCharacter = _cat("Maester", _ember(3))
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	actor.on_hit_statuses[0]["chance"] = 1.0
	actor.accuracy = 1000
	var foe: Combatant = CombatFixtures.enemy(0, 12, 4, 5000, MAGIC, 1.0)
	CombatManager.combatants = [actor, foe] as Array[Combatant]
	CombatManager.is_combat_active = true
	await CombatManager._execute_physical_attack(actor, 0, CombatManager._battle_serial)
	assert_eq((cat.get_equipped_item("RIGHT_HAND") as ItemData).quantity, 2, "one flask used")
	_bag.add_item(_ember(), 4)
	await CombatManager._use_offensive_item(actor, _bag, 0, _bag.get_items()[0], 0)
	assert_eq(_bag.get_item_count("weap_flask_ember"), 3, "one thrown from the pack")
	assert_eq((cat.get_equipped_item("RIGHT_HAND") as ItemData).quantity, 2, "the hand keeps its own")
