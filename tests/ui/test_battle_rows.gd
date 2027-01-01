extends GutTest

func test_enemy_info_and_spell_targets_use_live_rows_independent_of_slot() -> void:
	var original: Array[Combatant] = CombatManager.combatants
	var enemy: Combatant = Combatant.new("enemy_0", "Slime", 10, false, 0, 8, 10, 0, 0, 1, 1, null, false)
	CombatManager.combatants = [enemy]
	var hud: BattleHUD = autofree(BattleHUD.new()) as BattleHUD
	hud._info_enemy_vbox = VBoxContainer.new()
	hud.add_child(hud._info_enemy_vbox)
	hud._current_enemy_resources = [Resource.new()]
	hud._is_info_menu_open = true
	hud._rebuild_enemy_info_rows()
	var popup: BattleAbilityPopup = autofree(BattleAbilityPopup.new()) as BattleAbilityPopup
	var rank: Label = hud._info_enemy_rows["enemy_0"]["rank"] as Label
	for tag: String in ["[BACK]", "[FRONT]"]:
		hud._refresh_enemy_rows()
		assert_eq(rank.text, tag)
		var card: Button = autofree(popup._create_target_card_button(enemy)) as Button
		var found: bool = false
		for label: Label in card.find_children("*", "Label", true, false):
			found = found or label.text.contains(tag)
		assert_true(found)
		enemy.is_front_row = true
	CombatManager.combatants = original


func test_attack_target_keeps_letter_and_updates_row_and_hp_on_next_turn() -> void:
	var original: Array[Combatant] = CombatManager.combatants
	var slime: EnemyData = EnemyData.new()
	slime.enemy_name = "Grove Slime"
	var enemy: Combatant = Combatant.new("enemy_3", slime.enemy_name, 10, false, 3, 8, 10, 0, 0, 1, 1, null, false)
	CombatManager.combatants = [enemy]
	var hud: BattleHUD = autofree(BattleHUD.new()) as BattleHUD
	hud._current_enemy_resources = [slime, slime, slime, slime]
	for row: String in ["BACK", "FRONT"]:
		var button: BarButton = autofree(BarButton.new()) as BarButton
		hud._add_target_text(button, 3)
		var heading: HBoxContainer = button.get_child(0) as HBoxContainer
		var prefix: Label = heading.get_child(0) as Label
		assert_eq(prefix.text, "D|")
		assert_eq(prefix.get_theme_font("font"), preload("res://resources/Fonts/PixeloidMono.ttf"))
		assert_eq((heading.get_child(1) as Label).text, "Grove Slime")
		assert_eq(heading.get_theme_constant("separation"), 0)
		assert_eq((button.get_child(1) as Label).text, "%s  %d/10 HP" % [row, enemy.current_hp])
		enemy.is_front_row = true
		enemy.current_hp = 5
	CombatManager.combatants = original
