extends GutTest

const Catalog = preload("res://Scripts/Progression/Signatures.gd")
const Battle = preload("res://Scripts/Combat/SignatureBattle.gd")
var battle: Battle
var ally: Combatant
var foe: Combatant


func before_each() -> void:
	CombatManager._reset_battle_state()
	battle = CombatManager.signatures
	ally = CombatFixtures.party(3)
	foe = CombatFixtures.enemy(0, 12, 2, 5000)
	CombatManager.combatants.assign([ally, foe, CombatFixtures.enemy(1, 12, 2, 5000)])


func after_each() -> void:
	CombatManager._reset_battle_state()


func _actor(job: String) -> Combatant:
	var cat: CatCharacter = CatCharacter.new()
	cat.profession = load("res://Data/Classes/%s.tres" % job)
	cat.level = 12
	cat.known_spells.append(CombatFixtures.spell())
	if job != "Voidhand":
		StarterKit.equip(cat)
	var actor: Combatant = CombatManager._build_player_combatant(cat, 0)
	actor.current_mp = 100
	actor.max_mp = 100
	CombatManager.combatants.append(actor)
	return actor


func test_every_signature_is_exclusive_and_automatic() -> void:
	var names: Dictionary = {}
	for prof: ProfessionData in CharacterCreation.all_classes():
		var cat: CatCharacter = CatCharacter.new()
		cat.profession = prof
		for lvl: int in range(1, 14):
			cat.level = lvl
			var expected: int = 1 + int(lvl >= 4) + int(lvl >= 8) + int(lvl >= 12)
			assert_eq(Catalog.actions(cat, true).size(), expected)
			assert_true(cat.known_skills.is_empty())
		for skill: SkillData in Catalog.actions(cat, true):
			names[skill.skill_id] = true
	assert_eq(names.size(), 56)


func test_every_active_signature_dispatches_and_spends_once() -> void:
	var count: int = 0
	for job: String in Catalog.KITS:
		var actor: Combatant = _actor(job)
		for skill: SkillData in Catalog.actions(actor.ref):
			var n: String = skill.skill_name.get_slice(" · ", 0)
			var before: int = actor.current_mp
			actor.sig["momentum"] = 3
			actor.sig["victim"] = foe.id
			ally.current_hp = 0 if n == "Nine Lives" else 20
			battle.remember(ally, 10)
			foe.sig["catalyst"] = true
			var slot: int = 3 if skill.target_type == SkillData.TargetType.SINGLE_ALLY else 0
			var used: bool = battle.activate(actor, skill, slot)
			if n in Battle.ATTACH:
				assert_false(used)
				assert_eq(actor.sig.get("armed", ""), n)
				assert_eq(actor.current_mp, before)
			else:
				assert_true(used, n)
				assert_eq(actor.current_mp, before - skill.energy_cost, n)
			count += 1
		CombatManager.combatants.erase(actor)
	assert_eq(count, 33)


func test_ronin_and_spartan_openers() -> void:
	var ronin: Combatant = _actor("Ronin")
	assert_eq(battle.basic_attempt(ronin, foe, "BLADE"), 1.6)
	assert_eq(battle.basic_attempt(ronin, foe, "BLADE"), 1.0)
	var spartan: Combatant = _actor("Spartan")
	for expected: int in [10, 11, 12, 13, 13]:
		assert_eq(battle.basic_hit(spartan, foe, "BLADE", 10), expected)
	battle.basic_attempt(spartan, CombatManager.combatants[2], "BLADE")
	assert_eq(battle.basic_hit(spartan, foe, "BLADE", 10), 10)


func test_dead_ally_and_party_once() -> void:
	var healer: Combatant = _actor("Soulwright")
	var revive: SkillData = Catalog.actions(healer.ref).back()
	assert_false(battle.activate(healer, revive, 3))
	ally.current_hp = 0
	assert_true(battle.activate(healer, revive, 3))
	assert_eq(ally.current_hp, 18)
	ally.current_hp = 0
	assert_false(battle.activate(healer, revive, 3))
	var echo: Combatant = _actor("Echo")
	var song: SkillData = Catalog.actions(echo.ref).back()
	assert_true(battle.activate(echo, song, 0))
	assert_eq(healer.meter, 20.0)
	assert_false(battle.activate(_actor("Echo"), song, 0))


func test_spell_attachments_and_costs() -> void:
	var mage: Combatant = _actor("Archanist")
	var spell: SpellData = CombatFixtures.spell()
	var selected: Array[Combatant] = [foe]
	assert_false(battle.activate(mage, Catalog.actions(mage.ref).back(), 0))
	assert_eq(battle.spell_cost(mage, spell, selected), spell.energy_cost + 9)
	var cast: Dictionary = battle.begin_spell(mage, spell, selected)
	assert_almost_eq(float(cast.scale), 1.7, 0.001)
	assert_eq(battle.spell_cost(mage, spell, selected), spell.energy_cost + 1)
	assert_almost_eq(float(battle.begin_spell(mage, spell, selected).scale), 1.25, 0.001)
	assert_false(mage.sig.has("armed"))


func test_control_and_protection() -> void:
	var psi: Combatant = _actor("Psynic")
	assert_true(battle.activate(psi, Catalog.actions(psi.ref).back(), 0))
	assert_true(foe.sig.has("frozen"))
	battle.start_turn(psi)
	assert_false(foe.sig.has("frozen"))
	CombatManager.combatants.erase(psi)
	var guard: Combatant = _actor("Crusader")
	assert_eq(battle.mitigate(ally, foe, 20, true), 15)
	assert_eq(battle.mitigate(ally, foe, 20, true), 20)
	assert_true(battle.activate(guard, Catalog.actions(guard.ref).front(), 3))
	var before: int = guard.current_hp
	assert_eq(battle.mitigate(ally, foe, 20, true), 10)
	assert_eq(guard.current_hp, before - 10)


func test_attachment_keeps_turn_and_charges_on_hit_attempt() -> void:
	var actor: Combatant = _actor("Ronin")
	CombatManager.active_combatant = actor
	CombatManager.is_combat_active = true
	CombatManager.is_paused_for_input = true
	var channel: SkillData = Catalog.actions(actor.ref).back()
	TargetSelectionManager.set_pending_ability(channel)
	watch_signals(SignalBus)
	SignalBus.player_action_selected.emit(0, &"SKILL", 0)
	await get_tree().process_frame
	assert_signal_emitted(SignalBus, "combatant_turn_ready")
	assert_true(CombatManager.is_paused_for_input)
	assert_eq(actor.current_mp, 100)
	battle.basic_attempt(actor, foe, "BLADE")
	assert_eq(actor.current_mp, 95)
	assert_eq(battle.basic_hit(actor, foe, "BLADE", 10), 12)
	assert_eq(battle.basic_hit(actor, foe, "BLADE", 10), 12)
	assert_eq(battle.basic_hit(actor, foe, "BLADE", 10), 10)


func test_passive_opening_and_unarmed_limits() -> void:
	var warden: Combatant = _actor("Warden")
	var echo: Combatant = _actor("Echo")
	battle.open_battle()
	assert_eq(warden.sig["trail"], foe.id)
	assert_eq(ally.meter + warden.meter, 15.0)
	assert_eq(echo.meter, 0.0)
	var monk: Combatant = _actor("Voidhand")
	monk.current_mp = 0
	for hit: int in 12:
		battle.basic_hit(monk, foe, "UNARMED", 10)
	assert_eq(monk.current_mp, 6)


func test_xp_fraction_survives_curve_migration() -> void:
	var cat: CatCharacter = CatCharacter.new()
	cat.profession = load("res://Data/Classes/Ronin.tres")
	cat.max_xp = 650
	cat.current_xp = 325
	cat.refresh_xp_curve()
	cat.refresh_xp_curve()
	assert_eq(cat.current_xp, 189)
	assert_eq(cat.max_xp, 378)


func test_real_spell_resolves_primed_splash() -> void:
	var actor: Combatant = _actor("Archanist")
	var secondary: Combatant = CombatManager.combatants[2]
	var spell: SpellData = CombatFixtures.spell()
	assert_false(battle.activate(actor, Catalog.actions(actor.ref).front(), 0))
	CombatManager.is_combat_active = true
	CombatManager._is_resolving_action = true
	await CombatManager._execute_ability(actor, spell, &"SPELL", 0, CombatManager._battle_serial)
	assert_lt(foe.current_hp, foe.max_hp)
	assert_eq(secondary.max_hp - secondary.current_hp, roundi((foe.max_hp - foe.current_hp) * 0.35))
	assert_eq(actor.current_mp, 100 - spell.energy_cost - 4)


func test_venom_and_mind_control_immunities() -> void:
	var blade: Combatant = _actor("Ghostblade")
	foe.immune_statuses.assign(["POISON", "FREEZE"])
	battle.basic_hit(blade, foe, "BLADE", 100)
	assert_false(foe.has_effect_type(&"DOT"))
	var psi: Combatant = _actor("Psynic")
	battle.activate(psi, Catalog.actions(psi.ref).back(), 0)
	assert_false(foe.sig.has("frozen"))


func test_class_effects_are_timed() -> void:
	var healer: Combatant = _actor("Soulwright")
	ally.current_hp = 10
	assert_true(battle.activate(healer, Catalog.actions(healer.ref).front(), 3))
	for turn: int in 4:
		battle.start_turn(ally)
		battle.end_turn(ally)
	assert_eq(ally.current_hp, 22)
	var ghost: Combatant = _actor("Ghostblade")
	assert_true(battle.activate(ghost, Catalog.actions(ghost.ref).front(), 0))
	assert_null(CombatTargeting.pick_opponent([ghost, foe], foe, 0))
	battle.mitigate(ghost, foe, 10, false)
	assert_false(ghost.sig.has("vanish"))


func test_old_roster_signatures_never_accept_ranks() -> void:
	var actor: Combatant = _actor("Spartan")
	var cat: CatCharacter = actor.ref as CatCharacter
	cat.unspent_skill_points = 2
	cat.apply_level_up_allocation({}, ["sig_shield_drive"], [])
	assert_eq(cat.unspent_skill_points, 2)
	assert_true(cat.ability_ranks.is_empty())


func test_equipped_voidhand_and_crafted_stacks() -> void:
	var monk: Combatant = _actor("Voidhand")
	var cat: CatCharacter = monk.ref as CatCharacter
	cat.equipment["RIGHT_HAND"] = load("res://Data/Items/Equipment/WeapThrowingKnife.tres")
	assert_false(battle.activate(monk, Catalog.actions(cat).front(), 0))
	var bag: Inventory = Inventory.new()
	var normal: ItemData = cat.equipment["RIGHT_HAND"]
	var crafted: ItemData = normal.duplicate() as ItemData
	crafted.crafted_throwable = true
	bag.add_item(normal)
	bag.add_item(crafted, 3)
	bag.normalize_stacks()
	assert_eq(bag.size(), 2)
	assert_eq(bag.find_stack(crafted).quantity, 3)


func test_first_potion_and_catalyst() -> void:
	var maker: Combatant = _actor("Maester")
	var cat: CatCharacter = maker.ref as CatCharacter
	var bag: Inventory = Inventory.new()
	bag.add_item(load("res://Data/Items/Consumables/CatnipPotion.tres") as ItemData, 2)
	cat.current_hp = 1
	assert_true(bag.use_item(0, cat, 1.25))
	assert_eq(cat.current_hp, 20)
	assert_eq(bag.get_items()[0].quantity, 1)
	assert_true(battle.activate(maker, Catalog.actions(cat).front(), 0))
	assert_true(foe.sig.has("catalyst"))
	battle.start_turn(foe)
	assert_true(foe.sig.has("catalyst"))
	battle.start_turn(foe)
	assert_false(foe.sig.has("catalyst"))


func test_read_intent_feedback_and_cross_study() -> void:
	var psi: Combatant = _actor("Psynic")
	var spell: SpellData = CombatFixtures.spell()
	var targets: Array[Combatant] = [foe]
	battle.open_battle()
	assert_eq(battle.spell_cost(psi, spell, targets), spell.energy_cost - 2)
	battle.begin_spell(psi, spell, targets)
	assert_eq(battle.spell_cost(psi, spell, targets), spell.energy_cost)
	battle.begin_spell(foe, spell, [psi])
	assert_eq(foe.sig["next_fill"], -10.0)
	var wizard: Combatant = _actor("Wizard")
	battle.begin_spell(wizard, spell, targets)
	spell.spellbook = SpellData.SpellbookType.SOULWRIGHT
	assert_eq(battle.spell_cost(wizard, spell, targets), spell.energy_cost - 1)
	battle.spell_heal(wizard, ally, 5, {"armed": ""})
	assert_eq(battle.begin_spell(wizard, spell, targets)["scale"], 1.15)


func test_boss_control_and_reserve() -> void:
	foe.ref = Resource.new()
	CombatFormation.mark_boss(foe.ref)
	foe.meter = 60.0
	var psi: Combatant = _actor("Psynic")
	assert_true(battle.activate(psi, Catalog.actions(psi.ref).back(), 0))
	assert_eq(foe.meter, 45.0)
	assert_false(foe.sig.has("frozen"))
	var spartan: Combatant = _actor("Spartan")
	spartan.current_hp = 10
	spartan.max_hp = 100
	battle.after_hit(spartan, foe, 45, false)
	assert_eq(spartan.absorb_with_shields(30, false), 10)
	battle.after_hit(spartan, foe, 45, false)
	assert_eq(spartan.absorb_with_shields(30, false), 30)


func test_mitigation_and_retaliation_limits() -> void:
	var ronin: Combatant = _actor("Ronin")
	assert_true(battle.activate(ronin, Catalog.actions(ronin.ref).front(), 0))
	assert_eq(battle.mitigate(ronin, foe, 40, true), 20)
	assert_eq(battle.mitigate(ronin, foe, 40, true), 40)
	ronin.current_hp = 1
	assert_eq(battle.crit_bonus(ronin, "BLADE"), 0.2)
	assert_eq(battle.crit_bonus(ronin, "BASH"), 0.0)
	var amazon: Combatant = _actor("Amazon")
	amazon.is_front_row = false
	amazon.reach = "S"
	assert_eq(battle.basic_attempt(amazon, foe, "BLADE"), 2.0)
	battle.after_hit(ally, foe, ally.max_hp, true)
	assert_true(amazon.sig.has("rear"))


func test_battle_popup_filters_dead_and_self_targets() -> void:
	var menu: BattleAbilityPopup = load("res://Scenes/UI/BattleAbilityPopup.tscn").instantiate() as BattleAbilityPopup
	add_child_autofree(menu)
	var healer: Combatant = _actor("Soulwright")
	CombatManager.active_combatant = healer
	ally.current_hp = 0
	menu.open_ability_menu(healer.ref as CatCharacter, 0, CombatManager.combatants)
	var actions: Array[Resource] = Catalog.actions(healer.ref)
	assert_eq(menu._get_valid_targets(actions.back()), [ally])
	assert_eq(menu._get_valid_targets(actions.front()), [healer])
	assert_eq(menu.ability_scroll_list.get_child_count(), 3)
	var echo: Combatant = _actor("Echo")
	actions = Catalog.actions(echo.ref)
	assert_eq(menu._get_valid_targets(actions.front()).size(), 0)


func test_spell_attachment_healing_and_single_cleanse() -> void:
	var wizard: Combatant = _actor("Wizard")
	var spell: SpellData = CombatFixtures.spell()
	var actions: Array[Resource] = Catalog.actions(wizard.ref)
	assert_false(battle.activate(wizard, actions.front(), 0))
	assert_eq(battle.attachment(wizard, spell), "")
	spell.target_type = SpellData.TargetType.SINGLE_ALLY
	spell.effect_type = SpellData.EffectType.HEAL
	var cast: Dictionary = battle.begin_spell(wizard, spell, [ally])
	ally.add_effect(ActiveEffect.new("a", "A", 2, &"DOT"))
	ally.add_effect(ActiveEffect.new("b", "B", 2, &"DOT"))
	battle.spell_heal(wizard, ally, 10, cast)
	assert_eq(ally.active_effects.size(), 1)
	ally.current_hp = 1
	battle.finish_spell(wizard, {"armed": "Twin Folio", "total": 400})
	assert_eq(ally.current_hp, 14)
