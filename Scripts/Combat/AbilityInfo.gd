# res://Scripts/Combat/AbilityInfo.gd
class_name AbilityInfo
extends RefCounted
## Read-only lookups on an ability Resource (SpellData, SkillData, or anything shaped like them).
## Static, no side effects. Tests: res://tests/combat/test_ability_info.gd


## "DAMAGE" / "HEAL" / "BUFF" / "DEBUFF" / "UTILITY" from the resource's effect_type enum.
## SkillData only has DAMAGE / HEAL / everything else = UTILITY. Unknown shapes read effect_type as text.
static func category(ability: Resource) -> String:
	if ability is SpellData:
		match (ability as SpellData).effect_type:
			SpellData.EffectType.HEAL:
				return "HEAL"
			SpellData.EffectType.BUFF:
				return "BUFF"
			SpellData.EffectType.DEBUFF:
				return "DEBUFF"
			SpellData.EffectType.UTILITY:
				return "UTILITY"
			_:
				return "DAMAGE"
	if ability is SkillData:
		match (ability as SkillData).effect_type:
			SkillData.EffectType.DAMAGE:
				return "DAMAGE"
			SkillData.EffectType.HEAL:
				return "HEAL"
			_:
				return "UTILITY"
	var raw: String = str(ability.get("effect_type")).to_upper() if "effect_type" in ability else "DAMAGE"
	for cat_name: String in ["HEAL", "BUFF", "DEBUFF", "UTILITY"]:
		if cat_name in raw:
			return cat_name
	return "DAMAGE"


## First non-empty of spell_name / skill_name / name, else "Ability".
static func display_name(ability: Resource) -> String:
	for key: String in ["spell_name", "skill_name", "name"]:
		if key in ability and not str(ability.get(key)).is_empty():
			return str(ability.get(key))
	return "Ability"


## First non-empty of spell_id / skill_id / id, else display_name in snake_case.
static func id(ability: Resource) -> String:
	for key: String in ["spell_id", "skill_id", "id"]:
		if key in ability and not str(ability.get(key)).is_empty():
			return str(ability.get(key))
	return display_name(ability).to_snake_case()


## The ability's `status_effect` id, or "" when empty / "NONE".
static func status_id(ability: Resource) -> String:
	var status: String = str(ability.get("status_effect")).strip_edges() if "status_effect" in ability else ""
	if status.is_empty() or status.to_upper() == "NONE":
		return ""
	return status


## True for abilities that bring back a fallen party member (they may target the dead).
static func is_revive(ability: Resource) -> bool:
	return category(ability) == "HEAL" and ("revive" in display_name(ability).to_lower() or "revive" in id(ability).to_lower())


## Whether this character may use the ability at all: class, race and level (never passives).
static func is_allowed_for(ability_res: Resource, cat: Resource) -> bool:
	if not is_instance_valid(ability_res) or not is_instance_valid(cat):
		return false

	var char_class_name: String = ""
	var char_race_name: String = ""
	var char_level: int = 1

	if "level" in cat:
		char_level = int(cat.get("level"))

	if "profession" in cat and cat.get("profession"):
		char_class_name = str((cat.get("profession") as Resource).get("profession_name")) if "profession_name" in (cat.get("profession") as Resource) else ""
	elif "character_class" in cat and cat.get("character_class"):
		char_class_name = str((cat.get("character_class") as Resource).get("class_name")) if "class_name" in (cat.get("character_class") as Resource) else ""

	if "breed" in cat and cat.get("breed"):
		char_race_name = str((cat.get("breed") as Resource).get("breed_name")) if "breed_name" in (cat.get("breed") as Resource) else ""
	elif "character_race" in cat and cat.get("character_race"):
		char_race_name = str((cat.get("character_race") as Resource).get("race_name")) if "race_name" in (cat.get("character_race") as Resource) else ""

	if ability_res is SpellData:
		var spell := ability_res as SpellData
		var is_class_ok: bool = spell.is_class_allowed(char_class_name) if spell.has_method("is_class_allowed") else true
		var req_level: int = int(spell.get("requirement")) if "requirement" in spell else (int(spell.get("tier")) if "tier" in spell else 1)
		var meets_level: bool = char_level >= req_level
		return is_class_ok and meets_level

	if ability_res is SkillData:
		var skill := ability_res as SkillData
		if skill.skill_type == SkillData.SkillType.PASSIVE:
			return false
		var is_class_ok: bool = skill.is_class_allowed(char_class_name) if skill.has_method("is_class_allowed") else true
		var is_race_ok: bool = skill.is_race_allowed(char_race_name) if skill.has_method("is_race_allowed") else true
		var req_level: int = int(skill.get("requirement")) if "requirement" in skill else 1
		var meets_level: bool = char_level >= req_level
		return is_class_ok and is_race_ok and meets_level

	var is_class_ok: bool = bool(ability_res.call("is_class_allowed", char_class_name)) if ability_res.has_method("is_class_allowed") else true
	var is_race_ok: bool = bool(ability_res.call("is_race_allowed", char_race_name)) if ability_res.has_method("is_race_allowed") else true
	var req_level: int = int(ability_res.get("requirement")) if "requirement" in ability_res else 1
	var meets_level: bool = char_level >= req_level
	return is_class_ok and is_race_ok and meets_level


## Log verb for a hit kind: RANGED "SHOT", BLADE "SLASHED", BASH "BASHED", SPELL "BLASTED", else "hit".
static func hit_verb(hit_kind: String) -> String:
	match hit_kind:
		"RANGED":
			return "SHOT"
		"BLADE":
			return "SLASHED"
		"BASH":
			return "BASHED"
		"SPELL":
			return "BLASTED"
		_:
			return "hit"
