extends GutTest
## ALL SKILLS / ALL SPELLS: lists exactly what a character has or can ever learn, with the requirement.


func _cat(class_file: String, level: int = 1, breed_file: String = "") -> CatCharacter:
	var cat := CatCharacter.new()
	cat.profession = load("res://Data/Classes/%s.tres" % class_file)
	if not breed_file.is_empty():
		cat.breed = load("res://Data/Races/%s.tres" % breed_file)
	cat.level = level
	return cat


func _find(entries: Array[AbilityCatalog.Entry], id: String) -> AbilityCatalog.Entry:
	for entry: AbilityCatalog.Entry in entries:
		if AbilityInfo.id(entry.ability) == id:
			return entry
	return null


func test_every_spell_of_the_class_is_listed_and_no_other() -> void:
	for class_file: String in ["Archanist", "Wizard", "Maester", "Spartan", "Warden"]:
		var cat := _cat(class_file)
		var entries: Array[AbilityCatalog.Entry] = AbilityCatalog.spells_for(cat)
		var unlock: int = AbilityRules.spell_unlock_level(cat)
		for spell: SpellData in AbilityLibrary.all_spells():
			var fits: bool = AbilityRules.spell_fits_class(cat, spell) and unlock > 0
			assert_eq(_find(entries, spell.spell_id) != null, fits, "%s / %s" % [class_file, spell.spell_id])


func test_spell_requirements() -> void:
	var cat := _cat("Archanist", 1)
	AbilityRules.teach(cat, AbilityLibrary.spell_by_id("sp_plasma_dart"))
	var entries: Array[AbilityCatalog.Entry] = AbilityCatalog.spells_for(cat)
	assert_eq(entries[0].state, AbilityCatalog.State.KNOWN)
	var nova: AbilityCatalog.Entry = _find(entries, "sp_static_nova")
	assert_eq(nova.state, AbilityCatalog.State.LATER)
	assert_eq(nova.requirement, "Level 4 + Spell Book")
	cat.level = 4
	assert_eq(_find(AbilityCatalog.spells_for(cat), "sp_static_nova").state, AbilityCatalog.State.READY)


func test_first_spells_of_a_late_spellbook_are_automatic() -> void:
	var cat := _cat("Warden", 1)
	var automatic: Array[String] = []
	for entry: AbilityCatalog.Entry in AbilityCatalog.spells_for(cat):
		if entry.requirement == "Level 3, learned automatically":
			automatic.append(AbilityInfo.id(entry.ability))
	cat.level = 3
	var granted: Array[String] = []
	for spell: SpellData in AbilityRules.grant_spellbook_opening(cat):
		granted.append(spell.spell_id)
	assert_false(granted.is_empty())
	assert_eq(automatic, granted)


func test_skills_include_class_breed_and_signatures() -> void:
	var cat := _cat("Shade", 1, "Bengal")
	var entries: Array[AbilityCatalog.Entry] = AbilityCatalog.skills_for(cat)
	assert_eq(_find(entries, "sk_lockpicking").state, AbilityCatalog.State.READY, "Shade learns it without being a Bobtail")
	assert_not_null(_find(entries, "sk_wild_pounce"), "breed skill")
	assert_null(_find(entries, "sk_iron_fist"), "other class")
	assert_null(_find(entries, "sk_acid_spit"), "other breed")
	assert_eq(_find(entries, "sig_soft_paws").state, AbilityCatalog.State.KNOWN)
	assert_eq(_find(entries, "sig_borrowed_time").requirement, "Level 12, learned automatically")


func test_known_ability_the_character_cannot_use_is_left_out() -> void:
	var cat := _cat("Spartan", 1)
	AbilityRules.teach(cat, AbilityLibrary.skill_by_id("sk_iron_fist"))
	assert_null(_find(AbilityCatalog.skills_for(cat), "sk_iron_fist"))


func test_class_or_breed_skill_is_usable_by_either() -> void:
	var lockpick: SkillData = AbilityLibrary.skill_by_id("sk_lockpicking")
	assert_true(AbilityRules.can_use(_cat("Shade", 1, "Bengal"), lockpick))
	assert_true(AbilityRules.can_use(_cat("Spartan", 1, "Bobtail"), lockpick))
	assert_false(AbilityRules.can_use(_cat("Spartan", 1, "Bengal"), lockpick))
