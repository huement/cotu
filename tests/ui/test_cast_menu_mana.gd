extends GutTest
## The cast menu (SkillSpellDetailPopup) never casts without enough mana.

const POPUP_SCENE: PackedScene = preload("res://Scenes/UI/SkillSpellDetailPopup.tscn")

var _popup: SkillSpellDetailPopup = null
var _cat: CatCharacter = null
var _heal: SpellData = null


func before_each() -> void:
	_cat = CatCharacter.new()
	_cat.profession = load("res://Data/Classes/Soulwright.tres")
	_cat.level = 20
	_cat.vitality = 30
	_cat.current_hp = 1
	_cat.max_energy = 50
	for spell: SpellData in AbilityLibrary.all_spells():
		if spell.effect_type == SpellData.EffectType.HEAL and AbilityRules.can_use(_cat, spell):
			_heal = spell
			break
	_popup = POPUP_SCENE.instantiate() as SkillSpellDetailPopup
	add_child_autofree(_popup)


func test_too_little_mana_hides_cast_and_blocks_it() -> void:
	_cat.current_energy = _heal.energy_cost - 1
	_popup.open_detail(_heal, _cat)
	assert_false(_popup.cast_button.visible)
	assert_eq(_popup.requirement_label.text, "NOT ENOUGH MANA")
	_popup.cast_now(_heal, _cat, _cat)
	assert_eq(_cat.current_hp, 1, "no heal")
	assert_eq(_cat.current_energy, _heal.energy_cost - 1, "no mana spent")


func test_exact_mana_casts() -> void:
	_cat.current_energy = _heal.energy_cost
	_popup.open_detail(_heal, _cat)
	assert_true(_popup.cast_button.visible)
	_popup.cast_now(_heal, _cat, _cat)
	assert_gt(_cat.current_hp, 1)
	assert_eq(_cat.current_energy, 0)
