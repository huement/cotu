extends GutTest

const TOOLBAR: PackedScene = preload("res://Scenes/UI/ActionToolbar.tscn")
const NINE: PackedScene = preload("res://Scenes/GameMenus/HudNineMenu.tscn")


func test_optional_commands_resize_the_frame_and_preserve_order() -> void:
	var bar: Node = TOOLBAR.instantiate()
	add_child_autofree(bar)
	var buttons: Node = bar.get_node("ActionButtons")
	assert_eq(buttons.get_child_count(), 5)
	var names: Array[String] = []
	for button: TextureButton in buttons.get_children():
		names.append(button.name)
		assert_not_null(button.texture_normal)
		assert_not_null(button.texture_hover)
		assert_not_null(button.texture_pressed)
	assert_eq(names, ["SearchButton", "TorchButton", "ItemButton", "CraftButton", "RestButton"])
	for mask: int in [3, 2, 1, 0]:
		bar.show_torch = bool(mask & 1)
		bar.show_craft = bool(mask & 2)
		var expected: Vector2 = Vector2([154, 200, 200, 240][mask], 86)
		assert_eq(bar.size, expected)
		assert_eq(bar.get_node("%ToolbarBackground").texture.get_size(), expected)
		assert_eq(bar.get_node("%TorchButton").visible, bar.show_torch)
		assert_eq(bar.get_node("%CraftButton").visible, bar.show_craft)


func test_crafting_back_returns_to_its_entry_point() -> void:
	var menu: HudNineMenu = NINE.instantiate() as HudNineMenu
	add_child_autofree(menu)
	var bar: Node = TOOLBAR.instantiate()
	add_child_autofree(bar)
	bar.craft_requested.connect(menu.open_crafting)
	var crafting: Control = menu.get_node("%Crafting") as Control
	var back: Button = crafting.get_node("%Back") as Button
	var paused: bool = get_tree().paused
	bar.get_node("%CraftButton").pressed.emit()
	assert_true(crafting.is_visible_in_tree())
	assert_true(get_tree().paused)
	back.pressed.emit()
	assert_false(menu.is_open)
	assert_eq(get_tree().paused, paused)
	menu.open_menu()
	menu.get_node("%CraftButton").pressed.emit()
	back.pressed.emit()
	assert_true(menu.is_open)
	assert_true(menu.get_node("%Frame").is_visible_in_tree())
	menu.close_menu()
	assert_eq(get_tree().paused, paused)
	# Crafting replaces recipe rows with queue_free() on the second visit.
	await get_tree().process_frame
