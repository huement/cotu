# res://Scripts/Progression/AbilityCatalog.gd
class_name AbilityCatalog
extends RefCounted
## Every spell / skill ONE character has or can ever learn, with what it takes to learn it. Feeds the
## ALL SKILLS / ALL SPELLS menu (SkillsSpellsPopup). Abilities the class and breed can never use are
## left out. Rules come from AbilityRules / Signatures. Tests: tests/progression/test_ability_catalog.gd

enum State {
	KNOWN, ## Already learned.
	READY, ## Can be learned right now from a Spell Book / Skill Crystal.
	LATER, ## Needs a higher level first.
}

const Signatures := preload("res://Scripts/Progression/Signatures.gd")


class Entry extends RefCounted:
	var ability: Resource = null
	var state: State = State.KNOWN
	## Level needed to learn it (1 = no level requirement).
	var level: int = 1
	## Player-facing requirement: "Learned", "Level 7 + Spell Book"...
	var requirement: String = ""


	static func make(ability_res: Resource, entry_state: State, entry_level: int, text: String) -> Entry:
		var entry := Entry.new()
		entry.ability = ability_res
		entry.state = entry_state
		entry.level = entry_level
		entry.requirement = text
		return entry


## KNOWN first, then READY, then LATER by level.
static func spells_for(cat: CatCharacter) -> Array[Entry]:
	var result: Array[Entry] = []
	for known: Resource in cat.known_spells:
		if known is SpellData and (known as SpellData).is_class_allowed(AbilityRules.class_name_of(cat)):
			result.append(Entry.make(known, State.KNOWN, 1, "Learned"))
	# A spellbook that opens at a later level hands out its first spells for free
	# (AbilityRules.grant_spellbook_opening).
	var unlock: int = AbilityRules.spell_unlock_level(cat)
	var free: Array[SpellData] = []
	if cat.level < unlock and cat.known_spells.is_empty():
		free = AbilityRules.starter_spells_at(cat, AbilityLibrary.all_spells(), unlock)
	for spell: SpellData in AbilityLibrary.all_spells():
		if AbilityRules.knows(cat, spell) or not AbilityRules.spell_fits_class(cat, spell):
			continue
		if unlock <= 0:
			continue
		var need: int = AbilityRules.spell_learn_level(cat, spell)
		if free.has(spell):
			result.append(Entry.make(spell, State.LATER, unlock, "Level %d, learned automatically" % unlock))
		elif cat.level >= need:
			result.append(Entry.make(spell, State.READY, need, "Use a Spell Book to learn"))
		else:
			result.append(Entry.make(spell, State.LATER, need, "Level %d + Spell Book" % need))
	return _sorted(result)


static func skills_for(cat: CatCharacter) -> Array[Entry]:
	var result: Array[Entry] = []
	for known: Resource in cat.known_skills:
		if known is SkillData and AbilityRules.skill_fits_character(cat, known as SkillData):
			result.append(Entry.make(known, State.KNOWN, 1, "Learned"))
	for signature: Resource in Signatures.actions(cat, true):
		result.append(Entry.make(signature, State.KNOWN, 1, "Learned"))
	for skill: SkillData in AbilityLibrary.all_skills():
		if AbilityRules.can_learn_skill(cat, skill):
			result.append(Entry.make(skill, State.READY, 1, "Use a Skill Crystal to learn"))
	for signature: SkillData in Signatures.upcoming(cat):
		var need: int = Signatures.unlock_level(AbilityRules.class_name_of(cat), signature.skill_name)
		result.append(Entry.make(signature, State.LATER, need, "Level %d, learned automatically" % need))
	return _sorted(result)


## Sorts by state, then level. The index keeps the original order on ties (sort_custom is not stable).
static func _sorted(entries: Array[Entry]) -> Array[Entry]:
	var order: Dictionary = {}
	for i: int in entries.size():
		order[entries[i]] = i
	entries.sort_custom(func(a: Entry, b: Entry) -> bool:
		if a.state != b.state:
			return a.state < b.state
		if a.level != b.level:
			return a.level < b.level
		return int(order[a]) < int(order[b]))
	return entries
