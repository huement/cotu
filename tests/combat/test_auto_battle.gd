# res://tests/combat/test_auto_battle.gd
extends GutTest
## Auto Battler rules: settings clean-up, the hard battle check, and what a character does on its turn.

var _foes: Array[Combatant] = []
var _hero: Combatant
var _friend: Combatant
var _all: Array[Combatant] = []
var _config: Dictionary = {}
var _inventory: Inventory


func before_each() -> void:
	_hero = _member(0, "Hero")
	_friend = _member(1, "Friend")
	_foes = [CombatFixtures.enemy(0), CombatFixtures.enemy(1)]
	_all = [_hero, _friend, _foes[0], _foes[1]]
	_config = AutoBattle.default_config()
	_inventory = Inventory.new()


func _member(slot: int, cat_name: String) -> Combatant:
	var c: Combatant = CombatFixtures.party(slot)
	var cat: CatCharacter = CatCharacter.new()
	cat.name = cat_name
	cat.roster_id = "id_%d" % slot
	c.ref = cat
	c.max_mp = 20
	c.current_mp = 20
	return c


func _learn(id: String, cost: int, target_type: int, effect: SpellData.EffectType) -> SpellData:
	var spell: SpellData = CombatFixtures.spell(20, target_type)
	spell.spell_id = id
	spell.spell_name = id
	spell.energy_cost = cost
	spell.effect_type = effect
	(_hero.ref as CatCharacter).known_spells.append(spell)
	return spell


func _set_spell(part: String, id: String) -> Dictionary:
	var action: Dictionary = _config[part] as Dictionary
	action["kind"] = AutoBattle.KIND_SPELL
	action["ability_id"] = id
	return action


func _set_rule(index: int, hp: int, action: String, group: bool = false) -> void:
	(_config["defense"] as Array)[index] = { "hp": hp, "action": action, "group_heal": group }


func _potion(id: String, heal: int, group: bool = false) -> ItemData:
	var item: ItemData = ItemData.new()
	item.item_id = id
	item.item_name = id
	item.item_type = ItemData.ItemType.POTION
	item.is_consumable = true
	item.heal_amount = heal
	item.target_type = ItemData.TargetType.ALL_PARTY if group else ItemData.TargetType.SINGLE_PARTY_MEMBER
	_inventory.add_item(item, 1)
	return item


func _decide(is_hard: bool = false) -> Dictionary:
	return AutoBattle.decide(_all, _hero, _config, is_hard, _inventory)


func _used(is_hard: bool = false) -> String:
	var choice: Dictionary = _decide(is_hard)
	return AbilityInfo.id(choice["ability"] as Resource) if choice.has("ability") else str(choice.get("action", "WAIT"))


# --- settings ---------------------------------------------------------------

func test_not_set_up_waits_for_the_player() -> void:
	_set_rule(0, 100, AutoBattle.DEFEND)
	_hero.current_hp = 1
	assert_true(_decide().is_empty(), "no Primary = the turn waits, even with a defense rule")


func test_sanitized_repairs_broken_settings() -> void:
	var fixed: Dictionary = AutoBattle.sanitized({
		"primary": { "kind": "DANCE", "mp_reserve": 900 }, "secondary": 4,
		"defense": [{ "hp": -5, "action": "RUN" }, "x", {}, {}] })
	assert_eq((fixed["primary"] as Dictionary)["kind"], AutoBattle.KIND_NONE)
	assert_eq((fixed["primary"] as Dictionary)["mp_reserve"], 100)
	assert_eq((fixed["secondary"] as Dictionary)["when"], AutoBattle.WHEN_INITIAL)
	assert_eq((fixed["defense"] as Array).size(), 2)
	assert_eq(((fixed["defense"] as Array)[0] as Dictionary)["hp"], 0)
	assert_eq(AutoBattle.sanitized(null), AutoBattle.default_config())


func test_sanitized_keeps_good_settings() -> void:
	_set_spell("primary", "sp_a")["mp_reserve"] = 30
	(_config["secondary"] as Dictionary)["when"] = AutoBattle.WHEN_HARD
	_set_rule(1, 15, AutoBattle.USE_ITEM, true)
	assert_eq(AutoBattle.sanitized(_config), _config)


func test_settings_follow_the_roster_id_or_the_name() -> void:
	assert_eq(AutoBattle.key_for(_hero.ref), "id_0")
	(_hero.ref as CatCharacter).roster_id = ""
	assert_eq(AutoBattle.key_for(_hero.ref), "name:Hero")


# --- primary / secondary ----------------------------------------------------

func test_attack_hits_the_first_living_enemy() -> void:
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_foes[0].current_hp = 0
	assert_eq(_decide(), { "action": &"ATTACK", "target": 1 })


func test_mp_reserve_keeps_that_share_unspent() -> void:
	_learn("sp_a", 5, 0, SpellData.EffectType.DAMAGE)
	var action: Dictionary = _set_spell("primary", "sp_a")
	action["mp_reserve"] = 30 # 6 of 20
	_hero.current_mp = 11
	assert_eq(_used(), "sp_a", "11 - 5 leaves exactly 6")
	_hero.current_mp = 10
	assert_eq(_used(), "ATTACK", "would dip into the reserve")


func test_initial_secondary_is_only_the_first_turn() -> void:
	_learn("sp_big", 5, 0, SpellData.EffectType.DAMAGE)
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_set_spell("secondary", "sp_big")
	assert_eq(_used(), "sp_big")
	_hero.turns_taken = 1
	assert_eq(_used(), "ATTACK")


func test_hard_secondary_only_in_a_hard_battle() -> void:
	_learn("sp_big", 5, 0, SpellData.EffectType.DAMAGE)
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_set_spell("secondary", "sp_big")["when"] = AutoBattle.WHEN_HARD
	assert_eq(_used(false), "ATTACK")
	assert_eq(_used(true), "sp_big")
	_hero.current_mp = 4
	assert_eq(_used(true), "ATTACK", "no MP for it: back to Primary")


func test_fallback_secondary_when_primary_cannot_be_used() -> void:
	_learn("sp_big", 15, 0, SpellData.EffectType.DAMAGE)
	_learn("sp_small", 3, 0, SpellData.EffectType.DAMAGE)
	_set_spell("primary", "sp_big")
	_set_spell("secondary", "sp_small")["when"] = AutoBattle.WHEN_FALLBACK
	assert_eq(_used(), "sp_big")
	_hero.current_mp = 14
	assert_eq(_used(), "sp_small")
	_hero.current_mp = 2
	assert_eq(_used(), "ATTACK")


func test_silence_and_forgotten_spells_fall_back_to_attack() -> void:
	_learn("sp_a", 5, 0, SpellData.EffectType.DAMAGE)
	_set_spell("primary", "sp_a")
	_hero.add_effect(ActiveEffect.new("s", "Silence", 2, &"LOCK_MAGIC"))
	assert_eq(_used(), "ATTACK")
	_hero.active_effects.clear()
	(_hero.ref as CatCharacter).known_spells.clear()
	assert_eq(_used(), "ATTACK")


func test_skills_without_ammo_are_skipped() -> void:
	_learn("sp_a", 5, 0, SpellData.EffectType.DAMAGE)
	_set_spell("primary", "sp_a")
	var no_ammo: Callable = func(_c: Combatant, _a: Resource, _t: Combatant) -> bool: return false
	assert_eq(AutoBattle.decide(_all, _hero, _config, false, _inventory, no_ammo)["action"], &"ATTACK")


# --- heals and buffs --------------------------------------------------------

func test_heal_goes_to_the_lowest_hp_and_only_when_needed() -> void:
	_learn("sp_heal", 4, 2, SpellData.EffectType.HEAL)
	_set_spell("primary", "sp_heal")["heal_below"] = 50
	assert_eq(_used(), "ATTACK", "nobody is hurt")
	_hero.current_hp = 20
	_friend.current_hp = 10
	assert_eq(_decide()["target"], 1)
	_friend.current_hp = 0
	assert_eq(_decide()["target"], 0, "a fallen member can't be healed")


func test_heal_on_a_chosen_member() -> void:
	_learn("sp_heal", 4, 2, SpellData.EffectType.HEAL)
	_set_spell("primary", "sp_heal")["target"] = "id_0"
	_friend.current_hp = 5
	assert_eq(_used(), "ATTACK", "the chosen member is fine")
	_hero.current_hp = 10
	assert_eq(_decide()["target"], 0)


func test_revive_picks_the_fallen() -> void:
	_learn("sp_revive_protocol", 4, 2, SpellData.EffectType.HEAL)
	_set_spell("primary", "sp_revive_protocol")
	_hero.current_hp = 5
	_friend.current_hp = 0
	assert_eq(_decide()["target"], 1)


func test_buff_is_not_recast_while_active() -> void:
	_learn("sp_buff", 4, 3, SpellData.EffectType.BUFF)
	_set_spell("primary", "sp_buff")
	assert_eq(_used(), "sp_buff")
	_hero.add_effect(ActiveEffect.new("sp_buff", "Buff", 2, &"STAT_BUFF", &"defense", 5.0))
	assert_eq(_used(), "sp_buff", "the friend still lacks it")
	_friend.add_effect(ActiveEffect.new("sp_buff", "Buff", 2, &"STAT_BUFF", &"defense", 5.0))
	assert_eq(_used(), "ATTACK")


# --- defense ----------------------------------------------------------------

func test_the_lower_hp_rule_wins() -> void:
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_set_rule(0, 50, AutoBattle.DEFEND)
	_set_rule(1, 20, AutoBattle.RUN)
	assert_eq(_used(), "ATTACK")
	_hero.current_hp = 20 # 40%
	assert_eq(_used(), "DEFEND")
	_hero.current_hp = 5 # 10%
	assert_eq(_used(), "RUN")


func test_item_rule_takes_the_smallest_potion_that_fills_up() -> void:
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_set_rule(0, 60, AutoBattle.USE_ITEM)
	_hero.current_hp = 20 # missing 30
	assert_eq(_used(), "ATTACK", "no potions: normal turn")
	_potion("p5", 5)
	_potion("p25", 25)
	assert_eq((_decide()["item"] as ItemData).item_id, "p25", "nothing fills up: the strongest")
	_potion("p100", 100)
	_potion("p50", 50)
	var choice: Dictionary = _decide()
	assert_eq((choice["item"] as ItemData).item_id, "p50")
	assert_eq(_inventory.get_items()[int(choice["item_index"])], choice["item"])
	assert_eq(choice["target"], 0)


func test_group_potions_need_permission_and_a_reason() -> void:
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_potion("g25", 25, true)
	_hero.current_hp = 20
	_set_rule(0, 60, AutoBattle.USE_ITEM, false)
	assert_eq(_used(), "ATTACK", "group items not allowed")
	_set_rule(0, 60, AutoBattle.USE_ITEM, true)
	assert_eq((_decide()["item"] as ItemData).item_id, "g25", "no single potion left")
	_potion("p50", 50)
	assert_eq((_decide()["item"] as ItemData).item_id, "p50", "only one member is hurt")
	_friend.current_hp = 10
	assert_eq((_decide()["item"] as ItemData).item_id, "g25", "two are hurt")
	assert_eq(_decide()["target"], -1)


# --- hard battle ------------------------------------------------------------

func test_hard_battle_by_max_hp() -> void:
	_foes[0].max_hp = 75
	_foes[1].max_hp = 75
	assert_true(AutoBattle.is_hard_battle(_all), "75 is 50% above 50")
	_foes[1].max_hp = 74
	assert_false(AutoBattle.is_hard_battle(_all))
	_hero.current_hp = 1
	assert_false(AutoBattle.is_hard_battle(_all), "being hurt doesn't make it hard")


func test_hard_battle_by_level() -> void:
	(_hero.ref as CatCharacter).level = 2
	(_friend.ref as CatCharacter).level = 2
	for foe: Combatant in _foes:
		var data: EnemyData = EnemyData.new()
		data.base_level = 4
		foe.ref = data
	assert_false(AutoBattle.is_hard_battle(_all))
	for foe: Combatant in _foes:
		(foe.ref as EnemyData).base_level = 5
	assert_true(AutoBattle.is_hard_battle(_all))


# --- skills, signatures and brewing -------------------------------------------

func _skill_ids(cat: CatCharacter) -> Array[String]:
	var ids: Array[String] = []
	for ability: Resource in AutoBattle.abilities_for(cat, AutoBattle.KIND_SKILL):
		ids.append(AbilityInfo.id(ability))
	return ids


## A real battle member of this class at level 12, in slot 0 of CombatManager's own battle.
func _fighter(job: String) -> Combatant:
	CombatManager._reset_battle_state()
	var cat: CatCharacter = CatCharacter.new()
	cat.name = job
	cat.profession = load("res://Data/Classes/%s.tres" % job) as ProfessionData
	cat.level = 12
	if job != "Voidhand":
		StarterKit.equip(cat)
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	actor.current_hp = actor.max_hp
	actor.max_mp = 100
	actor.current_mp = 100
	CombatManager.combatants.assign([actor, _friend, _foes[0], _foes[1]])
	return actor


func _auto_skill(actor: Combatant, id: String) -> Dictionary:
	_config["primary"] = AutoBattle.default_action()
	(_config["primary"] as Dictionary)["kind"] = AutoBattle.KIND_SKILL
	(_config["primary"] as Dictionary)["ability_id"] = id
	return AutoBattle.decide(CombatManager.combatants, actor, _config, false, _inventory, CombatManager.can_auto_use)


func test_skill_list_has_signatures_but_not_the_ones_that_only_prepare() -> void:
	var spartan: CatCharacter = _fighter("Spartan").ref as CatCharacter
	assert_has(_skill_ids(spartan), "sig_shield_drive")
	assert_does_not_have(_skill_ids(spartan), "sig_hold_the_line", "passive")
	assert_true(_skill_ids(_fighter("Archanist").ref as CatCharacter).is_empty(), "Arc Flash and Starfall only prepare a spell")
	assert_does_not_have(_skill_ids(_fighter("Ronin").ref as CatCharacter), "sig_blade_channeling")
	CombatManager._reset_battle_state()


## The important one: a refused signature reopens the turn, and Auto would try it forever.
func test_auto_never_picks_a_signature_the_battle_refuses() -> void:
	for prof: ProfessionData in CharacterCreation.all_classes():
		var actor: Combatant = _fighter(prof.profession_name)
		for id: String in _skill_ids(actor.ref as CatCharacter):
			for turn: int in 4:
				_foes[0].current_hp = _foes[0].max_hp
				_foes[1].current_hp = _foes[1].max_hp
				_friend.current_hp = 0 if id == "sig_nine_lives" and turn == 0 else 5
				actor.current_mp = 100
				var choice: Dictionary = _auto_skill(actor, id)
				if choice["action"] == &"ATTACK" or not id.begins_with("sig_"):
					continue
				assert_true(CombatManager.signatures.activate(actor, choice["ability"] as SkillData, int(choice["target"])), id)
	CombatManager._reset_battle_state()


func test_signatures_wait_until_they_are_useful() -> void:
	var healer: Combatant = _fighter("Soulwright")
	_friend.current_hp = _friend.max_hp
	assert_eq(_auto_skill(healer, "sig_life_thread")["action"], &"ATTACK", "nobody is hurt")
	assert_eq(_auto_skill(healer, "sig_nine_lives")["action"], &"ATTACK", "nobody fell")
	_friend.current_hp = 0
	assert_eq(_auto_skill(healer, "sig_nine_lives")["target"], 1)
	var maester: Combatant = _fighter("Maester")
	assert_eq(_auto_skill(maester, "sig_catalyst")["target"], _foes[0].slot_index)
	_foes[0].sig["catalyst"] = true
	assert_eq(_auto_skill(maester, "sig_catalyst")["target"], _foes[1].slot_index, "marks the other foe")
	_foes[0].sig.clear()
	_foes[1].sig["catalyst"] = true
	assert_eq(_auto_skill(maester, "sig_chain_reaction")["target"], _foes[1].slot_index, "needs the mark")
	CombatManager._reset_battle_state()


func test_brewing_only_when_the_flasks_are_gone() -> void:
	var bag: Inventory = GameState.inventory
	GameState.inventory = _inventory
	var maester: Combatant = _fighter("Maester")
	var cat: CatCharacter = maester.ref as CatCharacter
	cat.known_skills.append(AbilityLibrary.skill_by_id(FlaskBrewing.SKILL_ID))
	cat.equip_item("RIGHT_HAND", FlaskBrewing.flask_for_level(1).duplicate() as ItemData)
	assert_eq(_auto_skill(maester, FlaskBrewing.SKILL_ID)["action"], &"ATTACK", "flasks in hand")
	cat.unequip_item("RIGHT_HAND")
	assert_eq(_auto_skill(maester, FlaskBrewing.SKILL_ID)["action"], &"SKILL")
	_inventory.add_item(FlaskBrewing.flask_for_level(1), 3)
	assert_eq(_auto_skill(maester, FlaskBrewing.SKILL_ID)["action"], &"ATTACK", "flasks in the pack")
	GameState.inventory = bag
	CombatManager._reset_battle_state()
