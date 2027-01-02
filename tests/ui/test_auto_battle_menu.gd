# res://tests/ui/test_auto_battle_menu.gd
extends GutTest
## Auto Battler menu, the party-wide switch, and its place in the save.

var _menu: AutoBattleMenu
var _party: DungeonParty
var _enabled: bool
var _stopped: bool
var _configs: Dictionary


func before_each() -> void:
	_party = GameState.current_party
	_enabled = GameState.auto_battle_enabled
	_stopped = GameState.auto_battle_stopped
	_configs = GameState.auto_battle_configs
	GameState.current_party = CharacterRoster.starter_party()
	GameState.auto_battle_configs = {}
	GameState.auto_battle_enabled = false
	GameState.auto_battle_stopped = false
	get_tree().paused = false
	_menu = AutoBattleMenu.new()
	add_child_autofree(_menu)


func after_each() -> void:
	_menu.close_menu()
	get_tree().paused = false
	GameState.current_party = _party
	GameState.auto_battle_configs = _configs
	GameState.auto_battle_enabled = _enabled
	GameState.auto_battle_stopped = _stopped


func _config() -> Dictionary:
	return GameState.auto_battle_config(GameState.current_party.slots[_menu._slot] as CatCharacter)


func test_open_pauses_and_close_restores() -> void:
	_menu.open_menu()
	assert_true(get_tree().paused)
	_menu.close_menu()
	assert_false(get_tree().paused)
	get_tree().paused = true # e.g. opened from the character sheet
	_menu.open_menu()
	_menu.close_menu()
	assert_true(get_tree().paused)


func test_secondary_is_blank_until_primary_is_set() -> void:
	_menu.open_menu()
	_menu._show_tab(AutoBattleMenu.Tab.SECONDARY)
	assert_true(_menu._blank_page.visible)
	assert_false(_menu._setup_scroll.visible)
	assert_lt(_menu._tab_buttons[2].modulate.a, 1.0, "greyed out")
	(_config()["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_menu._show_tab(AutoBattleMenu.Tab.SECONDARY)
	assert_false(_menu._blank_page.visible)
	assert_true(_menu._secondary_page.is_visible_in_tree())
	assert_eq(_menu._tab_buttons[2].modulate.a, 1.0)


func test_fallback_is_not_offered_after_attack() -> void:
	_menu.open_menu()
	(_config()["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	_menu._show_tab(AutoBattleMenu.Tab.SECONDARY)
	assert_eq(_menu._secondary_page._when_options().size(), 2)
	(_config()["primary"] as Dictionary)["kind"] = AutoBattle.KIND_SPELL
	assert_eq(_menu._secondary_page._when_options().size(), 3)


func test_every_member_can_be_shown_on_every_tab() -> void:
	_menu.open_menu()
	for slot: int in GameState.current_party.slots.size():
		_menu._on_member_pressed(slot)
		for kind: String in [AutoBattle.KIND_ATTACK, AutoBattle.KIND_SKILL, AutoBattle.KIND_SPELL]:
			(_config()["primary"] as Dictionary)["kind"] = kind
			for tab: int in AutoBattleMenu.Tab.values():
				_menu._show_tab(tab as AutoBattleMenu.Tab)
	assert_eq(GameState.auto_battle_configs.size(), 6)


func test_percent_field_and_slider_stay_in_step() -> void:
	_menu.open_menu()
	_menu._show_tab(AutoBattleMenu.Tab.DEFENSE)
	var row: AutoBattleRow = _menu._defense_page._hp_rows[0]
	row._slider.value = 35.0
	assert_eq(int(row._field.value), 35)
	row._field.value = 64.0
	assert_eq(int(row._slider.value), 64)
	assert_eq(((_config()["defense"] as Array)[0] as Dictionary)["hp"], 64)


func test_stop_only_when_on_and_clears_when_turned_back_on() -> void:
	GameState.stop_auto_battle()
	assert_false(GameState.auto_battle_stopped, "it wasn't on")
	GameState.set_auto_battle(true)
	GameState.stop_auto_battle()
	assert_false(GameState.auto_battle_enabled)
	assert_true(GameState.auto_battle_stopped)
	GameState.set_auto_battle(true)
	assert_false(GameState.auto_battle_stopped)


func test_save_round_trip() -> void:
	var cat: CatCharacter = GameState.current_party.slots[0] as CatCharacter
	(GameState.auto_battle_config(cat)["primary"] as Dictionary)["kind"] = AutoBattle.KIND_ATTACK
	var save: SaveGame = SaveGame.new()
	save.auto_battle_enabled = true
	save.auto_battle_configs = GameState.auto_battle_configs.duplicate(true)
	var path: String = "user://test_auto_battle_save.tres"
	assert_eq(ResourceSaver.save(save, path), OK)
	var loaded: SaveGame = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as SaveGame
	DirAccess.remove_absolute(path)
	GameState._restore_auto_battle(loaded)
	assert_true(GameState.auto_battle_enabled)
	assert_true(AutoBattle.is_configured(GameState.auto_battle_config(cat)))
	GameState._restore_auto_battle(null)
	assert_false(GameState.auto_battle_enabled, "a new game starts with Auto off")
	assert_true(GameState.auto_battle_configs.is_empty())


func test_skill_is_offered_to_everyone_as_primary() -> void:
	_menu.open_menu()
	for member: Variant in GameState.current_party.slots:
		var cat: CatCharacter = member as CatCharacter
		if cat == null:
			continue
		var config: Dictionary = AutoBattle.default_config()
		var page: AutoBattleActionPage = AutoBattleActionPage.create(false)
		add_child_autofree(page)
		page.show_character(cat, config)
		page._kind_row.set_options(page._kind_options(), AutoBattle.KIND_SKILL)
		page._on_row_changed(page._kind_row)
		var has_skill: bool = not AutoBattle.abilities_for(cat, AutoBattle.KIND_SKILL).is_empty()
		assert_eq((config["primary"] as Dictionary)["kind"], AutoBattle.KIND_SKILL, cat.name)
		assert_eq(AutoBattle.is_configured(config), has_skill, cat.name)
		assert_eq(page._hint.text.contains("knows no skills"), not has_skill, cat.name)
