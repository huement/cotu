extends GutTest
## The battle AUTO button hides with the action bar during "WAITING". With Auto on, the turn panel opens the menu.

const HUD_SCENE: PackedScene = preload("res://Scenes/UI/BattleHUD.tscn")

var _was_enabled: bool = false


func before_each() -> void:
	_was_enabled = GameState.auto_battle_enabled


func after_each() -> void:
	GameState.auto_battle_enabled = _was_enabled


func _waiting_hud(auto_on: bool) -> BattleHUD:
	GameState.auto_battle_enabled = auto_on
	var hud: BattleHUD = add_child_autofree(HUD_SCENE.instantiate()) as BattleHUD
	hud.show()
	hud._reset_state()
	return hud


func test_auto_button_hides_while_waiting_and_returns_on_the_next_turn() -> void:
	var hud: BattleHUD = _waiting_hud(false)
	assert_false(hud.action_bar.visible)
	assert_false(hud.auto_button.visible, "hidden with the other buttons")
	hud._on_combatant_turn_ready("party_slot_0", 0)
	assert_true(hud.action_bar.visible)
	assert_true(hud.auto_button.visible, "back with the other buttons")
	hud._reset_state()
	assert_false(hud.auto_button.visible, "hidden again after acting")


func test_auto_button_hides_when_waiting_starts_with_the_hud_hidden() -> void:
	var hud: BattleHUD = _waiting_hud(false)
	hud._on_combatant_turn_ready("party_slot_0", 0)
	hud.hide()
	hud._reset_state()
	hud.show()
	assert_false(hud.auto_button.visible)


func test_auto_button_hides_while_waiting_even_with_auto_on() -> void:
	var hud: BattleHUD = _waiting_hud(true)
	assert_false(hud.action_bar.visible)
	assert_false(hud.auto_button.visible)
	SignalBus.auto_battle_changed.emit(true)
	assert_false(hud.auto_button.visible, "changing Auto doesn't bring it back alone")


func test_turn_panel_opens_the_auto_menu_only_while_auto_is_on() -> void:
	var hud: BattleHUD = _waiting_hud(true)
	assert_eq(hud._turn_info_scroll_label.text, "AUTO: TAP HERE")
	watch_signals(SignalBus)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	hud.turn_counter.gui_input.emit(click)
	assert_signal_emit_count(SignalBus, "auto_battle_menu_requested", 1)
	GameState.auto_battle_enabled = false
	SignalBus.auto_battle_changed.emit(false)
	assert_eq(hud._turn_info_scroll_label.text, "WAITING")
	hud.turn_counter.gui_input.emit(click)
	assert_signal_emit_count(SignalBus, "auto_battle_menu_requested", 1)
