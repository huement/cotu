# res://Scripts/UI/Menus/nine_codex.gd
class_name NineCodex
extends RefCounted
## Ask Nine's reference pages. Spells, skills, and status effects are the resources compiled from
## Data/Spells.csv, Data/Skills.csv, and Data/status_effects.csv (AbilityLibrary / StatusEffectDatabase).
## The seven stats are the character sheet; their blurbs match CombatMath and ClassProgression.
## A bestiary tab can be added later as another entries() branch — the menu does not care which tab it is.

enum Tab { SPELLS, SKILLS, STATS, STATUS }

const TAB_LABELS: PackedStringArray = ["SPELLS", "SKILLS", "STATS", "STATUS"]

const Signatures := preload("res://Scripts/Progression/Signatures.gd")

const _STAT_NAMES: Dictionary = {
	"STR": "Strength",
	"INT": "Intelligence",
	"PIE": "Piety",
	"VIT": "Vitality",
	"DEX": "Dexterity",
	"SPD": "Speed",
	"PER": "Personality",
}

static var _icons: Dictionary = {}


static func entries(tab: Tab) -> Array[NineCodexEntry]:
	match tab:
		Tab.SPELLS:
			return _spells()
		Tab.SKILLS:
			return _skills()
		Tab.STATS:
			return _stats()
		Tab.STATUS:
			return _statuses()
		_:
			return []


static func find_entry(tab: Tab, entry_id: String) -> NineCodexEntry:
	for entry: NineCodexEntry in entries(tab):
		if entry.id == entry_id:
			return entry
	return null


## The codex page for one spell or skill (class signatures included), for menus outside Ask Nine.
static func entry_for(ability: Resource) -> NineCodexEntry:
	if ability is SpellData:
		return _spell_entry(ability as SpellData, CharacterCreation.all_classes())
	if ability is SkillData:
		return _skill_entry(ability as SkillData)
	return null


static func fact_value(entry: NineCodexEntry, label: String) -> String:
	if entry == null:
		return ""
	for fact: Dictionary in entry.facts:
		if str(fact.get("label", "")) == label:
			return str(fact.get("value", ""))
	return ""


# ------------------------------------------------------------------------------
# Spells — Data/Spells.csv via AbilityLibrary
# ------------------------------------------------------------------------------
static func _spells() -> Array[NineCodexEntry]:
	var classes: Array[ProfessionData] = CharacterCreation.all_classes()
	var result: Array[NineCodexEntry] = []
	for spell: SpellData in AbilityLibrary.all_spells():
		result.append(_spell_entry(spell, classes))
	return result


static func _spell_entry(spell: SpellData, classes: Array[ProfessionData]) -> NineCodexEntry:
	var book: int = int(spell.spellbook)
	var book_name: String = _words(SpellData.SpellbookType.keys()[book])
	var entry := NineCodexEntry.make(spell.spell_id, spell.spell_name, spell.description)
	entry.icon = spell.icon if spell.icon != null else _texture(spell.icon_path)
	entry.body = spell.description.strip_edges()
	_add(entry, "Learned by", _spell_learners(spell, classes, book, book_name))
	_add(entry, "Minimum level", str(maxi(1, spell.requirement)))
	_add(entry, "Tier", "%d. Tier 1 when that class's spellbook opens, then one tier every %d levels." % [spell.tier, AbilityRules.LEVELS_PER_TIER])
	_add(entry, "Spellbook", book_name)
	_add(entry, "Energy", str(spell.energy_cost))
	_add(entry, "Target", _target_label(SpellData.TargetType.keys()[spell.target_type]))
	_add(entry, "Effect", _words(SpellData.EffectType.keys()[spell.effect_type]))
	var element: String = _words(ItemData.ElementalBase.keys()[spell.element])
	if element != "None":
		_add(entry, "Element", element)
	_add(entry, "Scales with", _stat_name(spell.stat_scaling))
	if spell.base_amount > 0:
		_add(entry, "Power", str(spell.base_amount))
	var status: String = AbilityInfo.status_id(spell)
	if not status.is_empty():
		_add(entry, "Status", _status_label(status))
	if spell.duration > 0 and (not status.is_empty() or spell.effect_type != SpellData.EffectType.DAMAGE):
		_add(entry, "Lasts", _turns(spell.duration))
	return entry


static func _spell_learners(spell: SpellData, classes: Array[ProfessionData], book: int, book_name: String) -> String:
	var parts: PackedStringArray = []
	for prof: ProfessionData in classes:
		if not AbilityRules.parse_spellbooks(prof.spellbook_type).has(book):
			continue
		if spell.class_locked and prof.profession_name.strip_edges().to_upper() != book_name.to_upper():
			continue
		var unlock: int = int(ClassProgression.for_class(prof.profession_name).get("spells_unlock_at_level", 0))
		if unlock <= 0:
			continue
		var need: int = maxi(spell.requirement, AbilityRules.level_for_tier(spell.tier, unlock))
		parts.append("%s at level %d" % [prof.profession_name, need])
	var line: String = ", ".join(parts) if not parts.is_empty() else "No class"
	if spell.class_locked:
		line += ". Signature spell: only %s can learn it." % book_name
	return line


# ------------------------------------------------------------------------------
# Skills — Data/Skills.csv via AbilityLibrary
# ------------------------------------------------------------------------------
static func _skills() -> Array[NineCodexEntry]:
	var result: Array[NineCodexEntry] = []
	for skill: SkillData in AbilityLibrary.all_skills():
		result.append(_skill_entry(skill))
	return result


static func _skill_entry(skill: SkillData) -> NineCodexEntry:
	var entry := NineCodexEntry.make(skill.skill_id, skill.skill_name, skill.description)
	entry.icon = skill.icon if skill.icon != null else _texture(skill.icon_path)
	entry.body = skill.description.strip_edges()
	if Signatures.is_signature(skill):
		var job: String = skill.assigned_classes[0]
		_add(entry, "Learned by", "%s at level %d, automatically" % [job, Signatures.unlock_level(job, skill.skill_name)])
		_add(entry, "Type", "Class signature, always on" if skill.skill_type == SkillData.SkillType.PASSIVE else "Class signature")
		_add(entry, "Energy", str(skill.energy_cost))
		_add(entry, "Target", _target_label(SkillData.TargetType.keys()[skill.target_type]))
		return entry
	_add(entry, "Learned by", _skill_learners(skill))
	_add(entry, "Type", _words(SkillData.SkillType.keys()[skill.skill_type]))
	_add(entry, "Energy", str(skill.energy_cost))
	_add(entry, "Target", _target_label(SkillData.TargetType.keys()[skill.target_type]))
	_add(entry, "Effect", _words(SkillData.EffectType.keys()[skill.effect_type]))
	var element: String = _words(ItemData.EffectElement.keys()[skill.element])
	if element != "None":
		_add(entry, "Element", element)
	if skill.effect_amount > 0:
		_add(entry, "Amount", str(skill.effect_amount))
	if skill.skill_type == SkillData.SkillType.COMBAT:
		_add(entry, "Accuracy", "%d%%" % skill.accuracy)
	var status: String = AbilityInfo.status_id(skill)
	if not status.is_empty():
		_add(entry, "Status", _status_label(status))
	if skill.duration > 1 or not status.is_empty():
		_add(entry, "Lasts", _turns(skill.duration))
	return entry


static func _skill_learners(skill: SkillData) -> String:
	var has_class: bool = not skill.assigned_classes.is_empty()
	var has_race: bool = not skill.assigned_races.is_empty()
	if not has_class and not has_race:
		return "Any class and any breed"
	var class_text: String = _join_or(_names(skill.assigned_classes)) if has_class else ""
	var race_text: String = _join_or(_names(skill.assigned_races)) if has_race else ""
	if has_class and has_race:
		var race_bit: String = "a %s" % race_text if skill.assigned_races.size() == 1 else race_text
		return "%s, or %s" % [class_text, race_bit]
	if has_class:
		return class_text
	return race_text


# ------------------------------------------------------------------------------
# Stats — the seven numbers on the character sheet
# ------------------------------------------------------------------------------
static func _stats() -> Array[NineCodexEntry]:
	var result: Array[NineCodexEntry] = []
	result.append(_stat(
		"STR",
		"Melee damage, and how hard thrown items hit.",
		"Weapon swings hit harder as Strength goes up: the damage die is half of Strength, plus the weapon. Thrown items add Strength on top of the item's own power. Strength does not change your chance to hit."
	))
	result.append(_stat(
		"INT",
		"Powers Intelligence spells and raises max energy.",
		"Spells that scale with Intelligence (the Archanist and Maester books) add half of this stat to their power. Max energy is Intelligence plus Piety, and casting classes add more energy each level."
	))
	result.append(_stat(
		"PIE",
		"Powers Soulwright spells and raises max energy.",
		"Soulwright spells add half of Piety to their power. Max energy is Intelligence plus Piety, and casting classes add more energy each level."
	))
	result.append(_stat(
		"VIT",
		"Raises maximum hit points.",
		"Max HP is Vitality times the class's HP per Vitality, plus a flat bonus each level. Warriors gain more HP from each point than casters do."
	))
	result.append(_stat(
		"DEX",
		"Accuracy, evasion, throws, and the off hand.",
		"Accuracy starts at 85 and adds half of Dexterity and Personality together. Evasion is a quarter of Dexterity and Speed added together, before shields. Thrown items use Dexterity to hit and to crit. With 2nd Strike, an off-hand weapon swings with Dexterity. Lockpicking leans on Dexterity too."
	))
	result.append(_stat(
		"SPD",
		"Fills the action meter and helps you flee.",
		"A higher Speed fills the turn meter faster, and a fast cat starts a fight further along the meter. Evasion uses Speed together with Dexterity. Flee chance rises when you are faster than the enemy and falls when you are slower."
	))
	result.append(_stat(
		"PER",
		"Powers Psynic spells and raises accuracy.",
		"Psynic spells add half of Personality to their power. Accuracy starts at 85 and adds half of Dexterity and Personality together."
	))
	return result


static func _stat(abbr: String, summary: String, body: String) -> NineCodexEntry:
	var entry := NineCodexEntry.make(abbr, _stat_name(abbr), summary)
	entry.mark = abbr
	entry.body = body
	_add(entry, "On the sheet", abbr)
	return entry


# ------------------------------------------------------------------------------
# Status — Data/status_effects.csv via Data/StatusEffects/
# ------------------------------------------------------------------------------
static func _statuses() -> Array[NineCodexEntry]:
	var effects: Array[StatusEffectData] = []
	for res: Resource in AbilityLibrary.load_all(StatusEffectDatabase.EFFECTS_DIR):
		var effect := res as StatusEffectData
		if effect != null and not effect.effect_id.is_empty():
			effects.append(effect)
	effects.sort_custom(func(a: StatusEffectData, b: StatusEffectData) -> bool:
		if a.type != b.type:
			return int(a.type) < int(b.type)
		return a.name < b.name)
	var result: Array[NineCodexEntry] = []
	for effect: StatusEffectData in effects:
		result.append(_status_entry(effect))
	return result


static func _status_entry(effect: StatusEffectData) -> NineCodexEntry:
	var entry := NineCodexEntry.make(effect.effect_id, effect.name, effect.description)
	entry.icon = _texture(effect.icon_path)
	entry.body = effect.description.strip_edges()
	var kind: String = "Buff" if effect.type == StatusEffectData.EffectType.POSITIVE else "Ailment"
	_add(entry, "Kind", kind)
	_add(entry, "Lasts", _turns(effect.duration))
	var element: String = _words(StatusEffectData.EffectElement.keys()[effect.element])
	if element != "None":
		_add(entry, "Element", element)
	if effect.max_stacks > 1:
		_add(entry, "Stacks", "Up to %d" % effect.max_stacks)
	_add(entry, "Cure", _cure_text(effect))
	return entry


static func _status_label(token: String) -> String:
	var data: StatusEffectData = StatusEffectDatabase.get_effect(token)
	if data != null and not data.name.is_empty():
		return data.name
	return _words(token)


static func _cure_text(effect: StatusEffectData) -> String:
	var parts: PackedStringArray = []
	for bit: String in effect.cured_by.split("|", false):
		var label: String = _words(bit)
		if not label.is_empty() and not parts.has(label):
			parts.append(label)
	if effect.is_cleansable and not parts.has("Cleanse"):
		parts.append("Cleanse")
	if effect.is_dispellable and not parts.has("Dispel"):
		parts.append("Dispel")
	if parts.is_empty():
		return "It wears off when the duration ends"
	return _join_or(parts)


# ------------------------------------------------------------------------------
# Words
# ------------------------------------------------------------------------------
static func _add(entry: NineCodexEntry, label: String, value: String) -> void:
	var text: String = value.strip_edges()
	if text.is_empty():
		return
	entry.facts.append({"label": label, "value": text})


static func _stat_name(token: String) -> String:
	var key: String = token.strip_edges().to_upper()
	return str(_STAT_NAMES.get(key, _words(key)))


static func _target_label(key: String) -> String:
	match key:
		"SINGLE_ENEMY":
			return "One enemy"
		"ALL_ENEMY":
			return "All enemies"
		"SINGLE_ALLY":
			return "One ally"
		"ALL_ALLY":
			return "All allies"
		"SELF":
			return "Self"
		_:
			return "None"


static func _turns(count: int) -> String:
	if count == 1:
		return "1 turn"
	return "%d turns" % maxi(0, count)


static func _words(raw: String) -> String:
	var parts: PackedStringArray = []
	for word: String in raw.replace("_", " ").split(" ", false):
		var clean: String = word.strip_edges()
		if not clean.is_empty():
			parts.append(clean.capitalize())
	return " ".join(parts)


static func _names(items: Array[String]) -> PackedStringArray:
	var names := PackedStringArray()
	for item: String in items:
		var text: String = item.strip_edges()
		if not text.is_empty():
			names.append(text)
	return names


static func _join_or(names: PackedStringArray) -> String:
	if names.is_empty():
		return ""
	if names.size() == 1:
		return names[0]
	if names.size() == 2:
		return "%s or %s" % [names[0], names[1]]
	var head := PackedStringArray()
	for i: int in names.size() - 1:
		head.append(names[i])
	return "%s, or %s" % [", ".join(head), names[names.size() - 1]]


static func _texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _icons.has(path):
		return _icons[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_icons[path] = tex
	return tex
