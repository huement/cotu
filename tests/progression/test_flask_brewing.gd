# res://tests/progression/test_flask_brewing.gd
extends GutTest
## Maester attack potions: always known, made from Energy, stronger with level, usable in battle.

var _bag: Inventory
var _old_bag: Inventory
var _skill: SkillData


func before_each() -> void:
	CombatManager._reset_battle_state()
	_old_bag = GameState.inventory
	_bag = Inventory.new()
	GameState.inventory = _bag
	_skill = AbilityLibrary.skill_by_id(FlaskBrewing.SKILL_ID) as SkillData


func after_each() -> void:
	CombatManager._reset_battle_state()
	GameState.inventory = _old_bag


func _maester(level: int = 1) -> CatCharacter:
	var cat := CatCharacter.new()
	cat.profession = load("res://Data/Classes/Maester.tres") as ProfessionData
	cat.breed = load("res://Data/Races/Abyssinian.tres") as CatBreed
	cat.level = level
	return cat


func _held(cat: CatCharacter) -> ItemData:
	return cat.get_equipped_item("RIGHT_HAND") as ItemData


func test_every_maester_knows_it_and_still_gets_a_pick() -> void:
	var breed := load("res://Data/Races/Abyssinian.tres") as CatBreed
	var prof := load("res://Data/Classes/Maester.tres") as ProfessionData
	assert_eq(CharacterCreation.skill_pick_count(breed, prof), 1)
	var picks: Array[SkillData] = CharacterCreation.default_skill_picks(breed, prof)
	assert_does_not_have(picks, _skill)
	var made: CatCharacter = CharacterCreation.build_character({ "name": "Flask", "breed": breed, "profession": prof, "skills": picks })
	assert_true(made.has_skill(FlaskBrewing.SKILL_ID))
	assert_does_not_have(CharacterCreation.draft_from_character(made)["skills"] as Array, _skill, "innate skill isn't a pick")
	for member: Variant in CharacterRoster.starter_party().slots:
		var cat := member as CatCharacter
		assert_eq(cat.has_skill(FlaskBrewing.SKILL_ID), AbilityRules.class_name_of(cat) == "Maester", cat.name)


func test_old_save_gets_it_once() -> void:
	var cat := _maester()
	cat.abilities_initialized = true
	cat.populate_starting_skills()
	cat.populate_starting_skills()
	assert_eq(cat.known_skills, [_skill] as Array[Resource])
	assert_false(cat.has_skill("sk_alchemy"), "healing potions still have to be learned")


func test_strength_grows_with_level() -> void:
	var last: int = 0
	for level: int in FlaskBrewing.TIERS:
		var flask: ItemData = FlaskBrewing.flask_for_level(level)
		assert_gt(flask.attack_bonus, last, flask.item_name)
		assert_true(CombatMath.is_ammo_item(flask) and FlaskBrewing.is_flask(flask), flask.item_name)
		assert_true(_maester().can_equip_item(flask))
		if level > 1:
			assert_lt(FlaskBrewing.flask_for_level(level - 1).attack_bonus, flask.attack_bonus)
		last = flask.attack_bonus


func test_brew_fills_hand_tops_up_and_upgrades() -> void:
	var cat := _maester()
	FlaskBrewing.brew(cat, _skill, _bag)
	assert_eq(_held(cat).quantity, 6)
	cat.ability_ranks[FlaskBrewing.SKILL_ID] = 2
	FlaskBrewing.brew(cat, _skill, _bag)
	assert_eq(_held(cat).quantity, 14)
	assert_eq(_bag.size(), 0)
	cat.level = 4
	FlaskBrewing.brew(cat, _skill, _bag)
	assert_eq(_held(cat).item_id, "weap_flask_potent")
	assert_eq(_held(cat).quantity, 8)
	assert_eq(_bag.get_item_count("weap_maester_regular_primary"), 14, "old flasks are kept")
	assert_eq(FlaskBrewing.flask_for_level(1).quantity, 1, "shared item untouched")


func test_brew_goes_to_pack_behind_a_staff_and_respects_a_full_pack() -> void:
	var cat := _maester()
	cat.equip_item("RIGHT_HAND", load("res://Data/Items/Equipment/WeapMaesterRegularBackup.tres"))
	FlaskBrewing.brew(cat, _skill, _bag)
	assert_eq(_bag.get_item_count("weap_maester_regular_primary"), 6)
	_bag = Inventory.new()
	_bag.max_slots = 0
	assert_null(FlaskBrewing.brew(cat, _skill, _bag))
	assert_engine_error("Inventory full")


func test_battle_brew_after_running_out() -> void:
	var cat := _maester(4)
	cat.current_energy = 20
	cat.equip_item("RIGHT_HAND", FlaskBrewing.flask_for_level(1).duplicate())
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	actor.current_mp = 4
	var bare: int = actor.get_effective_attack(true)
	assert_true(CombatManager._consume_ranged_ammo(actor))
	assert_null(_held(cat))
	actor.attack_type = "UNARMED"
	assert_true(CombatManager._brew_flasks(actor, _skill))
	assert_eq(actor.current_mp, 1)
	assert_eq(actor.attack_type, "RANGED")
	assert_eq(actor.get_effective_attack(), bare + 12)
	assert_eq(actor.get_effective_attack(true), bare)
	assert_false(CombatManager._brew_flasks(actor, _skill), "no energy, no flasks")
	assert_eq(_held(cat).quantity, 6)


func test_last_flask_reloads_best_from_pack() -> void:
	var cat := _maester()
	cat.equip_item("RIGHT_HAND", FlaskBrewing.flask_for_level(1).duplicate())
	_bag.add_item(FlaskBrewing.flask_for_level(1), 5)
	_bag.add_item(FlaskBrewing.flask_for_level(8), 3)
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	var bare: int = actor.get_effective_attack(true)
	CombatManager._consume_ranged_ammo(actor)
	CombatManager._reload_flasks(actor)
	assert_eq(_held(cat).item_id, "weap_flask_volatile")
	assert_eq(_held(cat).quantity, 3)
	assert_eq(actor.get_effective_attack(), bare + 17)
	assert_eq(_bag.size(), 1)


func test_character_sheet_use_spends_energy() -> void:
	var popup: Node = (load("res://Scenes/UI/SkillSpellDetailPopup.tscn") as PackedScene).instantiate()
	add_child_autofree(popup)
	var cat := _maester()
	cat.current_energy = 4
	popup.call("cast_now", _skill, cat, null)
	assert_eq(cat.current_energy, 1)
	assert_eq(_held(cat).quantity, 6)
	popup.call("cast_now", _skill, cat, null)
	assert_eq(_held(cat).quantity, 6, "not enough energy")


func test_battle_menu_offers_only_the_brewer() -> void:
	var popup: Node = (load("res://Scripts/UI/battle_ability_popup.gd") as GDScript).new() as Node
	popup.set("_combatants_list", [CombatFixtures.party(0), CombatFixtures.party(1), CombatFixtures.enemy(0, 10, 2, 50)])
	popup.set("_active_slot_index", 1)
	var targets: Array = popup.call("_get_valid_targets", _skill)
	assert_eq(targets.size(), 1)
	assert_eq((targets[0] as Combatant).slot_index, 1)
	popup.free()


func test_level_up_shows_current_and_next_flask() -> void:
	watch_signals(SignalBus)
	var cat := _maester(3)
	cat.known_skills.append(_skill)
	assert_string_contains(FlaskBrewing.progress_text(cat), "Level 4: Potent Flasks")
	cat.level = 4
	cat._on_level_up()
	assert_signal_emitted_with_parameters(SignalBus, "show_toast", ["%s can now brew Potent Flasks" % cat.name, false])
	assert_string_contains(FlaskBrewing.progress_text(cat), "Brews Potent Flasks")
	cat.level = 18
	assert_does_not_have(FlaskBrewing.progress_text(cat).split(" "), "Level")
