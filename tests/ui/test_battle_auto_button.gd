extends GutTest
## The battle AUTO button hides with the action bar during "WAITING", unless Auto is on.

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


func test_auto_button_stays_while_auto_is_on() -> void:
	var hud: BattleHUD = _waiting_hud(true)
	assert_false(hud.action_bar.visible)
	assert_true(hud.auto_button.visible, "needed to switch Auto off")
	GameState.auto_battle_enabled = false
	hud._refresh_auto_button()
	assert_false(hud.auto_button.visible, "Auto switched off while waiting")
