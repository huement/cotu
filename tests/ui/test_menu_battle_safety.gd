# res://tests/ui/test_menu_battle_safety.gd
extends GutTest
## The character sheet pauses the world while open, and a battle that starts anyway (same-frame
## contact) closes it, so the player is never stuck behind the battle HUD.
##
## Like tests/vfx, handlers are driven directly instead of emitting combat_started on the real
## SignalBus (that would start a real fight in CombatManager).

const SHEET_SCENE: PackedScene = preload("res://Scenes/UI/CharacterSheetMenu.tscn")
const POPUP_SCENE: PackedScene = preload("res://Scenes/Popup.tscn")

var _sheet: CharacterSheetMenu = null
var _saved_mode: CoreGameState.Mode = CoreGameState.Mode.EXPLORING


func before_each() -> void:
	_saved_mode = GameState.current_mode
	get_tree().paused = false
	GameState.current_mode = GameState.Mode.EXPLORING
	_sheet = SHEET_SCENE.instantiate() as CharacterSheetMenu
	add_child_autofree(_sheet)


func after_each() -> void:
	get_tree().paused = false
	GameState.current_mode = _saved_mode


func _open_sheet() -> void:
	GameState.current_mode = GameState.Mode.MANAGEMENT
	_sheet.overlay_panel.visible = true


func test_sheet_runs_while_paused() -> void:
	assert_eq(_sheet.process_mode, Node.PROCESS_MODE_ALWAYS, "sheet input must work while the world is paused")


func test_opening_sheet_pauses_world_and_closing_resumes_it() -> void:
	_open_sheet()
	assert_true(get_tree().paused, "world pauses while the sheet is open")
	_sheet._on_close_button_pressed()
	assert_false(_sheet.is_open())
	assert_false(get_tree().paused, "world resumes when the sheet closes")
	assert_eq(GameState.current_mode, GameState.Mode.EXPLORING)


func test_close_keeps_a_pause_that_was_already_there() -> void:
	get_tree().paused = true
	_open_sheet()
	_sheet._on_close_button_pressed()
	assert_true(get_tree().paused, "sheet restores the pause state it found")


func test_opening_from_portrait_pauses_world() -> void:
	if GameState.current_party == null or GameState.current_party.slots.is_empty():
		pass_test("no party loaded in this test run")
		return
	_sheet._on_portrait_clicked(0)
	assert_true(_sheet.is_open())
	assert_true(get_tree().paused)
	assert_eq(GameState.current_mode, GameState.Mode.MANAGEMENT)
	_sheet._on_close_button_pressed()
	assert_false(get_tree().paused)


func test_battle_start_force_closes_sheet_and_unpauses() -> void:
	_open_sheet()
	GameState.current_mode = GameState.Mode.BATTLE # GameState's own combat_started handler runs first
	_sheet._on_combat_started(null, [], "NORTH")
	assert_false(_sheet.is_open(), "sheet closes itself when a battle starts")
	assert_false(get_tree().paused, "battle is not left paused")
	assert_eq(GameState.current_mode, GameState.Mode.BATTLE, "closing never drops the battle back to EXPLORING")


func test_closing_sheet_mid_battle_keeps_battle_mode() -> void:
	_open_sheet()
	GameState.current_mode = GameState.Mode.BATTLE
	_sheet._on_close_button_pressed()
	assert_false(_sheet.is_open())
	assert_eq(GameState.current_mode, GameState.Mode.BATTLE)


func test_esc_closes_sheet_while_paused() -> void:
	_open_sheet()
	await wait_physics_frames(2) # KeyboardModal registers the open panel in _process
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	get_viewport().push_input(esc)
	await wait_process_frames(1)
	assert_false(_sheet.is_open(), "Esc still closes the sheet with the world paused")
	assert_false(get_tree().paused)


func test_game_state_unpauses_if_a_battle_starts_paused() -> void:
	get_tree().paused = true
	GameState._on_combat_started(null, [], "NORTH")
	await wait_physics_frames(2)
	assert_false(get_tree().paused, "a battle never runs with the world paused")
	GameState.awaiting_victory_screen = false


func test_overworld_popup_closes_on_battle_but_boss_dialog_stays() -> void:
	var root: Node = POPUP_SCENE.instantiate()
	add_child_autofree(root)
	assert_eq(root.process_mode, Node.PROCESS_MODE_ALWAYS, "popups opened from the sheet work while paused")
	var popup: UniversalPopup = root.get_node("UniversalPopup") as UniversalPopup
	popup._on_popup_requested(&"CONFIRMATION", { "title": "Leave?", "message": "Test" })
	assert_true(popup.panel_container.visible)
	popup._on_combat_started(null, [], "NORTH")
	assert_false(popup.panel_container.visible, "overworld popup closes when a battle starts")

	popup.active_action_type = &"BOSS_DIALOG"
	popup.panel_container.visible = true
	popup._on_combat_started(null, [], "NORTH")
	assert_true(popup.panel_container.visible, "boss dialog is left alone")
