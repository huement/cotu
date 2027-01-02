# res://Scripts/Combat/AutoBattle.gd
class_name AutoBattle
extends RefCounted
## Auto Battler rules: what one party member does on its own turn while Auto is on.
## Static and scene-free. The settings live in GameState.auto_battle_configs (saved per slot), one
## Dictionary per character, keyed by key_for(). The menu is Scripts/UI/Menus/AutoBattler/.
## BattleHUD calls decide() when a turn is ready and sends the result like a normal button press.
## Tests: res://tests/combat/test_auto_battle.gd. Player-facing rules: _documentation/AUTO_BATTLER.md

const Signatures = preload("res://Scripts/Progression/Signatures.gd")
const SignatureBattle = preload("res://Scripts/Combat/SignatureBattle.gd")

## What an action does. NONE = not set up.
const KIND_NONE: String = "NONE"
const KIND_ATTACK: String = "ATTACK"
const KIND_SKILL: String = "SKILL"
const KIND_SPELL: String = "SPELL"

## When the Secondary action is used.
const WHEN_INITIAL: String = "INITIAL"
const WHEN_HARD: String = "HARD"
const WHEN_FALLBACK: String = "FALLBACK"

## What a low-HP rule does.
const DEFEND: String = "DEFEND"
const USE_ITEM: String = "ITEM"
const RUN: String = "RUN"

## Ally target meaning "whoever has the lowest HP %". Any other value is a character key.
const TARGET_LOWEST: String = "LOWEST"

## A hard battle: enemy average max HP at least this many times the party's...
const HARD_HP_RATIO: float = 1.5
## ...or enemy average level at least this many levels above the party's.
const HARD_LEVEL_GAP: float = 3.0
## Auto switches itself off once this many different party members fall in one battle.
const FALLEN_TO_STOP: int = 2

## Values used as decide()'s "nothing to do": the turn waits for the player.
const WAIT: Dictionary = {}


# ==============================================================================
# Settings
# ==============================================================================
## The settings key of a character: its roster id, or its name when it never had one.
static func key_for(cat: Resource) -> String:
	if not is_instance_valid(cat):
		return ""
	var roster_id: String = str(cat.get("roster_id")) if "roster_id" in cat else ""
	return roster_id if not roster_id.is_empty() else "name:%s" % str(cat.get("name"))


static func default_action() -> Dictionary:
	return {
		"kind": KIND_NONE,
		"ability_id": "",
		"target": TARGET_LOWEST,
		"heal_below": 70,
		"mp_reserve": 0,
	}


static func default_config() -> Dictionary:
	var secondary: Dictionary = default_action()
	secondary["when"] = WHEN_INITIAL
	return {
		"primary": default_action(),
		"secondary": secondary,
		"defense": [
			{ "hp": 50, "action": KIND_NONE, "group_heal": false },
			{ "hp": 20, "action": KIND_NONE, "group_heal": false },
		],
	}


## A complete, valid copy of saved settings: missing or broken values become the defaults.
static func sanitized(raw: Variant) -> Dictionary:
	var config: Dictionary = default_config()
	if not (raw is Dictionary):
		return config
	var source: Dictionary = raw as Dictionary
	for part: String in ["primary", "secondary"]:
		var saved: Dictionary = source.get(part) as Dictionary if source.get(part) is Dictionary else {}
		var action: Dictionary = config[part] as Dictionary
		if saved.get("kind") in [KIND_ATTACK, KIND_SKILL, KIND_SPELL]:
			action["kind"] = saved["kind"]
		action["ability_id"] = str(saved.get("ability_id", ""))
		action["target"] = str(saved.get("target", TARGET_LOWEST))
		action["heal_below"] = _percent(saved.get("heal_below"), 70)
		action["mp_reserve"] = _percent(saved.get("mp_reserve"), 0)
		if part == "secondary" and saved.get("when") in [WHEN_INITIAL, WHEN_HARD, WHEN_FALLBACK]:
			action["when"] = saved["when"]
	var rules: Array = source.get("defense") as Array if source.get("defense") is Array else []
	var defense: Array = config["defense"] as Array
	for i: int in mini(rules.size(), defense.size()):
		if not (rules[i] is Dictionary):
			continue
		var saved_rule: Dictionary = rules[i] as Dictionary
		var rule: Dictionary = defense[i] as Dictionary
		rule["hp"] = _percent(saved_rule.get("hp"), int(rule["hp"]))
		if saved_rule.get("action") in [DEFEND, USE_ITEM, RUN]:
			rule["action"] = saved_rule["action"]
		rule["group_heal"] = saved_rule.get("group_heal") == true
	return config


static func _percent(value: Variant, fallback: int) -> int:
	return clampi(int(value), 0, 100) if value is int or value is float else fallback


## Only a character with a Primary action acts on its own.
static func is_configured(config: Dictionary) -> bool:
	return is_action_set(config.get("primary", {}) as Dictionary)


## Attack needs nothing else; a skill or spell must also be picked.
static func is_action_set(action: Dictionary) -> bool:
	var kind: String = str(action.get("kind", KIND_NONE))
	if kind == KIND_ATTACK:
		return true
	return kind in [KIND_SKILL, KIND_SPELL] and not str(action.get("ability_id", "")).is_empty()


## Battle abilities of one kind this character can pick: known, allowed, and usable in combat.
## Skills start with the class signatures, like the battle menu. Signatures that only prepare the next
## attack or spell (SignatureBattle.ATTACH) are left out: they need a second choice in the same turn.
static func abilities_for(cat: Resource, kind: String) -> Array[Resource]:
	var result: Array[Resource] = []
	if not is_instance_valid(cat):
		return result
	var list_name: String = "known_spells" if kind == KIND_SPELL else "known_skills"
	var known: Array = cat.get(list_name) as Array if list_name in cat else []
	if kind == KIND_SKILL:
		for signature: Resource in Signatures.actions(cat):
			if not AbilityInfo.display_name(signature).get_slice(" · ", 0) in SignatureBattle.ATTACH:
				result.append(signature)
	for entry: Variant in known:
		var ability: Resource = entry as Resource
		if not is_instance_valid(ability) or not AbilityInfo.is_allowed_for(ability, cat):
			continue
		if ability is SkillData and not _works_in_battle(ability as SkillData):
			continue
		result.append(ability)
	return result


## Brew Flasks is an inventory skill that also works in battle. Signatures never come from known_skills.
static func _works_in_battle(skill: SkillData) -> bool:
	if Signatures.is_signature(skill):
		return false
	return skill.skill_type == SkillData.SkillType.COMBAT or skill.skill_id == FlaskBrewing.SKILL_ID


static func find_ability(cat: Resource, action: Dictionary) -> Resource:
	for ability: Resource in abilities_for(cat, str(action.get("kind", KIND_NONE))):
		if AbilityInfo.id(ability) == str(action.get("ability_id", "")):
			return ability
	return null


## True when the player has to say which party member it goes on.
static func needs_ally_target(ability: Resource) -> bool:
	return _target_type(ability) == CombatTargeting.TargetType.SINGLE_ALLY


static func is_heal(ability: Resource) -> bool:
	return is_instance_valid(ability) and AbilityInfo.category(ability) == "HEAL"


# ==============================================================================
# Hard battle
# ==============================================================================
## Judged once, when the battle starts. Uses max HP, so a hurt party doesn't make a fight "hard".
static func is_hard_battle(combatants: Array[Combatant]) -> bool:
	var party: Array[Combatant] = CombatTargeting.living(combatants, true)
	var foes: Array[Combatant] = CombatTargeting.living(combatants, false)
	if party.is_empty() or foes.is_empty():
		return false
	if _average_max_hp(foes) >= _average_max_hp(party) * HARD_HP_RATIO:
		return true
	return _average_level(foes) - _average_level(party) >= HARD_LEVEL_GAP


static func _average_max_hp(side: Array[Combatant]) -> float:
	var total: float = 0.0
	for c: Combatant in side:
		total += float(c.max_hp)
	return total / float(side.size())


static func _average_level(side: Array[Combatant]) -> float:
	var total: float = 0.0
	for c: Combatant in side:
		var level: int = 1
		if is_instance_valid(c.ref):
			for prop: String in ["base_level", "level"]:
				if prop in c.ref:
					level = int(c.ref.get(prop))
					break
		total += float(maxi(1, level))
	return total / float(side.size())


# ==============================================================================
# Choosing an action
# ==============================================================================
## What `actor` does this turn, or WAIT (empty) when it isn't set up.
## Result: { "action": StringName, "target": int } plus "ability" or "item" + "item_index".
## `can_use` is asked (actor, ability, target) -> bool: ammo, flasks and signature rules (CombatManager.can_auto_use).
static func decide(
	combatants: Array[Combatant],
	actor: Combatant,
	config: Dictionary,
	is_hard: bool,
	inventory: Inventory,
	can_use: Callable = Callable(),
) -> Dictionary:
	if actor == null or not is_configured(config):
		return WAIT

	var defense: Dictionary = _decide_defense(combatants, actor, config.get("defense", []) as Array, inventory)
	if not defense.is_empty():
		return defense

	var primary: Dictionary = config["primary"] as Dictionary
	var secondary: Dictionary = config.get("secondary", {}) as Dictionary
	var when: String = str(secondary.get("when", WHEN_INITIAL))
	if is_action_set(secondary) and ((when == WHEN_INITIAL and actor.turns_taken == 0) or (when == WHEN_HARD and is_hard)):
		var special: Dictionary = _decide_action(combatants, actor, secondary, can_use)
		if not special.is_empty():
			return special

	var main: Dictionary = _decide_action(combatants, actor, primary, can_use)
	if not main.is_empty():
		return main

	if is_action_set(secondary) and when == WHEN_FALLBACK:
		var backup: Dictionary = _decide_action(combatants, actor, secondary, can_use)
		if not backup.is_empty():
			return backup
	return _attack(combatants)


static func _attack(combatants: Array[Combatant]) -> Dictionary:
	var foes: Array[Combatant] = CombatTargeting.living(combatants, false)
	return { "action": &"ATTACK", "target": foes[0].slot_index if not foes.is_empty() else 0 }


## The low-HP rules, lowest threshold first. A rule that can't act (no potions) is skipped.
static func _decide_defense(combatants: Array[Combatant], actor: Combatant, rules: Array, inventory: Inventory) -> Dictionary:
	var active: Array[Dictionary] = []
	for entry: Variant in rules:
		var rule: Dictionary = entry as Dictionary
		if str(rule.get("action", KIND_NONE)) != KIND_NONE and hp_percent(actor) < float(rule.get("hp", 0)):
			active.append(rule)
	active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["hp"]) < int(b["hp"]))
	for rule: Dictionary in active:
		match str(rule["action"]):
			DEFEND:
				return { "action": &"DEFEND", "target": -1 }
			RUN:
				return { "action": &"RUN", "target": -1 }
			USE_ITEM:
				var potion: Dictionary = _pick_potion(combatants, actor, rule, inventory)
				if not potion.is_empty():
					return potion
	return {}


## The smallest healing item that fills the actor up, else the strongest one there is.
## Group items are used only when allowed, and only if two or more are hurt or no single item is left.
static func _pick_potion(combatants: Array[Combatant], actor: Combatant, rule: Dictionary, inventory: Inventory) -> Dictionary:
	if inventory == null:
		return {}
	var missing: int = actor.max_hp - actor.current_hp
	var single: int = _best_heal_index(inventory, missing, false)
	var pick: int = single
	if rule.get("group_heal", false) == true:
		var hurt: int = 0
		for c: Combatant in CombatTargeting.living(combatants, true):
			if hp_percent(c) < float(rule["hp"]):
				hurt += 1
		if hurt >= 2 or single < 0:
			var group: int = _best_heal_index(inventory, missing, true)
			if group >= 0:
				pick = group
	if pick < 0:
		return {}
	var item: ItemData = inventory.get_items()[pick]
	var is_group: bool = item.get_battle_target_type() == ItemData.TargetType.ALL_PARTY
	return { "action": &"ITEM", "target": -1 if is_group else actor.slot_index, "item": item, "item_index": pick }


static func _best_heal_index(inventory: Inventory, missing: int, group: bool) -> int:
	var best: int = -1
	var best_heal: int = 0
	var items: Array[ItemData] = inventory.get_items()
	for i: int in items.size():
		var item: ItemData = items[i]
		if not _is_healing_item(item, group):
			continue
		var heal: int = item.heal_amount
		var better: bool = best < 0 \
				or (best_heal < missing and heal > best_heal) \
				or (best_heal >= missing and heal >= missing and heal < best_heal)
		if better:
			best = i
			best_heal = heal
	return best


static func _is_healing_item(item: ItemData, group: bool) -> bool:
	if not is_instance_valid(item) or item.quantity <= 0 or item.heal_amount <= 0 or not item.can_use_in_battle:
		return false
	if not (item.is_consumable or item.item_type == ItemData.ItemType.POTION or item.item_type == ItemData.ItemType.CONSUMABLE):
		return false
	if item.effects.strip_edges().to_upper() == "CURESTATUS":
		return false
	var wanted: ItemData.TargetType = ItemData.TargetType.ALL_PARTY if group else ItemData.TargetType.SINGLE_PARTY_MEMBER
	return item.get_battle_target_type() == wanted


## One configured action as a turn, or empty when it can't be used now: not enough MP above the
## reserve, silenced, refused by `can_use`, nobody to heal, or the buff is still running.
static func _decide_action(combatants: Array[Combatant], actor: Combatant, action: Dictionary, can_use: Callable) -> Dictionary:
	var kind: String = str(action.get("kind", KIND_NONE))
	if kind == KIND_ATTACK:
		return _attack(combatants)
	var ability: Resource = find_ability(actor.ref, action)
	if ability == null:
		return {}
	if kind == KIND_SPELL and actor.has_effect_type(&"LOCK_MAGIC"):
		return {}
	var cost: int = int(ability.get("energy_cost")) if "energy_cost" in ability else 0
	var kept: int = ceili(float(actor.max_mp) * float(action.get("mp_reserve", 0)) / 100.0)
	if cost > 0 and actor.current_mp - cost < kept:
		return {}
	var target: Combatant = _pick_target(combatants, actor, ability, action, can_use)
	if target == null:
		return {}
	return { "action": StringName(kind), "target": target.slot_index, "ability": ability }


## Who the ability goes on (for group abilities: anyone who would gain from it). null = no point.
static func _pick_target(combatants: Array[Combatant], actor: Combatant, ability: Resource, action: Dictionary, can_use: Callable) -> Combatant:
	var candidates: Array[Combatant] = []
	match _target_type(ability):
		CombatTargeting.TargetType.SINGLE_ENEMY, CombatTargeting.TargetType.ALL_ENEMY:
			candidates = CombatTargeting.living(combatants, false)
		CombatTargeting.TargetType.ALL_ALLY:
			candidates = CombatTargeting.living(combatants, true)
		CombatTargeting.TargetType.SINGLE_ALLY:
			candidates = _allies_for(combatants, ability, str(action.get("target", TARGET_LOWEST)))
		_:
			candidates.append(actor)
	for c: Combatant in candidates:
		if not _is_useful_on(c, ability, float(action.get("heal_below", 100))):
			continue
		if not can_use.is_valid() or bool(can_use.call(actor, ability, c)):
			return c
	return null


## The chosen ally, or everyone sorted by lowest HP %. The fallen are left out unless it revives.
static func _allies_for(combatants: Array[Combatant], ability: Resource, target_key: String) -> Array[Combatant]:
	var result: Array[Combatant] = []
	var revives: bool = AbilityInfo.is_revive(ability) or AbilityInfo.id(ability) == "sig_nine_lives"
	for c: Combatant in combatants:
		if not c.is_player or (c.current_hp <= 0 and not revives):
			continue
		if target_key == TARGET_LOWEST or key_for(c.ref) == target_key:
			result.append(c)
	result.sort_custom(func(a: Combatant, b: Combatant) -> bool: return hp_percent(a) < hp_percent(b))
	return result


static func _is_useful_on(target: Combatant, ability: Resource, heal_below: float) -> bool:
	match AbilityInfo.category(ability):
		"DAMAGE":
			return true
		"HEAL":
			return hp_percent(target) < heal_below
	match AbilityInfo.id(ability):
		"sp_cleanse":
			return not target.get_negative_status_names().is_empty()
		"sp_dispel":
			return target.has_dispellable_effect()
	if ability is SkillData:
		if (ability as SkillData).effect_type == SkillData.EffectType.TAUNT:
			return not target.has_effect_type(&"TAUNT")
		if (ability as SkillData).effect_type == SkillData.EffectType.PARRY:
			return not target.has_effect_type(&"PARRY")
	# Buffs and debuffs: don't recast while it is still running, or on someone immune to it.
	var effect_id: String = AbilityInfo.id(ability)
	var status: String = AbilityInfo.status_id(ability)
	if not status.is_empty():
		var data: StatusEffectData = StatusEffectDatabase.get_effect(status)
		if is_instance_valid(data):
			effect_id = data.effect_id
			if data.type == StatusEffectData.EffectType.NEGATIVE and target.is_immune_to_status(effect_id):
				return false
	for eff: ActiveEffect in target.active_effects:
		if eff.id == effect_id and eff.duration != 0:
			return false
	return true


static func hp_percent(c: Combatant) -> float:
	return 100.0 * float(c.current_hp) / float(maxi(1, c.max_hp))


static func _target_type(ability: Resource) -> int:
	if not is_instance_valid(ability) or not ("target_type" in ability):
		return CombatTargeting.TargetType.SINGLE_ENEMY
	return int(ability.get("target_type"))
