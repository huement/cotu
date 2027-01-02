extends GutTest
## ALL SKILLS / ALL SPELLS popup: Ask Nine details for the selected row and a button into the cast menu.

const POPUP_SCENE: PackedScene = preload("res://Scenes/UI/SkillsSpellsPopup.tscn")

var _popup: SkillsSpellsPopup = null
var _cat: CatCharacter = null


func before_each() -> void:
	_cat = CatCharacter.new()
	_cat.profession = load("res://Data/Classes/Soulwright.tres")
	_cat.level = 1
	_cat.known_spells = []
	_cat.known_skills = []
	_cat.current_hp = 10
	_cat.max_energy = 50
	_cat.current_energy = 50
	_popup = POPUP_SCENE.instantiate() as SkillsSpellsPopup
	add_child_autofree(_popup)


func _spell_of_type(type: SpellData.EffectType) -> SpellData:
	for spell: SpellData in AbilityLibrary.all_spells():
		if spell.effect_type == type and AbilityRules.spell_fits_class(_cat, spell) and spell.requirement <= 1:
			return spell
	return null


func _press(ability: Resource) -> void:
	for child: Node in _popup.list_container.get_children():
		var row := child as AbilityRow
		if row != null and AbilityInfo.id(row.ability) == AbilityInfo.id(ability):
			row.pressed.emit()
			return
	fail_test("no row for %s" % AbilityInfo.id(ability))


func test_cast_button_opens_the_cast_menu() -> void:
	var heal: SpellData = _spell_of_type(SpellData.EffectType.HEAL)
	_cat.known_spells.append(heal)
	_popup.display_character_abilities(_cat)
	_press(heal)
	assert_false(_popup.cast_button.disabled)
	watch_signals(SignalBus)
	_popup.cast_button.pressed.emit()
	assert_signal_emitted_with_parameters(SignalBus, "popup_requested",
		[&"ABILITY_INFO", { "resource": heal, "character": _cat }])


func test_cast_button_says_why_it_is_off() -> void:
	var heal: SpellData = _spell_of_type(SpellData.EffectType.HEAL)
	_popup.display_character_abilities(_cat)
	_press(heal)
	assert_eq(_popup.cast_blocker(), "NOT LEARNED YET")
	assert_true(_popup.cast_button.disabled)
	_cat.known_spells.append(heal)
	_cat.current_energy = 0
	_popup.display_character_abilities(_cat)
	_press(heal)
	assert_string_contains(_popup.cast_blocker(), "NOT ENOUGH MANA")


func test_details_match_ask_nine() -> void:
	_popup.display_character_abilities(_cat)
	var spell: SpellData = _spell_of_type(SpellData.EffectType.HEAL)
	_press(spell)
	var page: NineCodexEntry = NineCodex.find_entry(NineCodex.Tab.SPELLS, spell.spell_id)
	assert_eq(_popup.detail_title.text, page.title)
	assert_eq(_popup.detail_body.text, page.body)
	assert_eq(_popup.detail_facts.get_child_count(), page.facts.size())


func test_class_without_spells_explains_itself() -> void:
	_cat.profession = load("res://Data/Classes/Spartan.tres")
	_popup.display_character_abilities(_cat, SkillsSpellsPopup.Mode.SPELLS)
	assert_null(_popup.selected)
	assert_false(_popup.cast_button.visible)
