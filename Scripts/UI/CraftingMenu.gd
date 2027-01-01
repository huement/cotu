extends ColorRect
## Lives inside Ask Nine, which owns the pause and closes on battle start.
const Crafting = preload("res://Scripts/Progression/Crafting.gd")
const Style = preload("res://Scripts/UI/Menus/shards_menu_style.gd")
@onready var rows: VBoxContainer = %Rows as VBoxContainer
@onready var status: Label = %Status as Label

func _ready() -> void:
	%Panel.add_theme_stylebox_override("panel", Style.box(Style.COLOR_PANEL, Style.COLOR_ACCENT))
	Style.style_title(%Title, 25)
	Style.style_button(%Back)
	Style.style_body(status, 17)
	%Back.pressed.connect(hide)
	visibility_changed.connect(_refresh)

func _refresh() -> void:
	if not is_visible_in_tree():
		return
	status.text = "Slimes drop Data-Quartz. Hunt savages at night for Neon Rubies."
	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for output: ItemData in Crafting.BOOK.recipes:
		var panel: PanelContainer = PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Style.box(Style.COLOR_TILE, Style.COLOR_BORDER, 1))
		rows.add_child(panel)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		panel.add_child(row)
		var icon: TextureRect = TextureRect.new()
		icon.texture = output.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(52, 56)
		row.add_child(icon)
		var label: Label = Label.new()
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.text = output.item_name.to_upper()
		Style.style_body(label, 17)
		var costs: Dictionary = Crafting.BOOK.recipes[output]
		for item: ItemData in costs:
			label.text += "\n%s   %d / %d" % [item.item_name, GameState.inventory.get_item_count(item), costs[item]]
		row.add_child(label)
		var reason: String = Crafting.check(GameState.inventory, output)
		var button: Button = Button.new()
		button.custom_minimum_size.x = 190
		Style.style_button(button, Style.COLOR_ACCENT, 16)
		button.add_theme_color_override("font_disabled_color", Color("9eabbc"))
		button.text = "CRAFT" if reason.is_empty() else reason
		button.disabled = not reason.is_empty()
		button.pressed.connect(_craft.bind(output))
		var torch: ItemData = GameState.inventory.find_stack(output) if output.is_torch() else null
		if torch != null:
			label.text += "\nOwned %d   %d%% left" % [torch.quantity, torch.current_durability]
			var light: Button = Button.new()
			light.custom_minimum_size.x = 110
			Style.style_button(light, Style.COLOR_ACCENT, 16)
			light.text = "DOUSE" if _is_burning(output) else "LIGHT"
			light.pressed.connect(_use_torch.bind(output))
			row.add_child(light)
		row.add_child(button)

func _is_burning(torch: ItemData) -> bool:
	return GameState.is_torch_lit() and GameState.get_active_torch().item_id == torch.item_id

func _use_torch(torch: ItemData) -> void:
	var light: bool = not _is_burning(torch)
	GameState.select_torch(torch.item_id)
	GameState.set_torch_lit(light)
	_refresh()
	status.text = torch.item_name + (" lit." if light else " doused.")

func _craft(output: ItemData) -> void:
	var success: bool = Crafting.craft(GameState.inventory, output)
	_refresh()
	if success:
		SignalBus.nine_dismiss_requested.emit("grove-ready")
		status.text = "Crafted " + output.item_name + "."
		if output.is_torch():
			if not GameState.is_torch_lit():
				GameState.select_torch(output.item_id)
			status.text += " Press LIGHT, or use Torch while exploring."
		if output == Crafting.CELL:
			SignalBus.nine_dismiss_requested.emit("grove-gate")
			status.text += " Face the south gate and use Search to install it."
