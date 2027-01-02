# res://Scripts/UI/Menus/AutoBattler/auto_battle_menu.gd
class_name AutoBattleMenu
extends CanvasLayer
## Auto Battler menu: switch Auto on / off for the party and set up each character's own actions.
## Tabs: AUTO, PRIMARY, SECONDARY, DEFENSE. Pauses the game while open, in the world and in battle.
## Owned by DungeonHUD; open it with SignalBus.auto_battle_menu_requested(slot_index).
## Rules live in Scripts/Combat/AutoBattle.gd, settings in GameState. Docs: _documentation/AUTO_BATTLER.md

signal menu_opened
signal menu_closed

enum Tab { AUTO, PRIMARY, SECONDARY, DEFENSE }

const TAB_TITLES: Array[String] = ["AUTO", "PRIMARY", "SECONDARY", "DEFENSE"]
const PANEL_SIZE: Vector2 = Vector2(860.0, 560.0)
const COLOR_ON: Color = Color(0.36, 0.95, 0.52)
const INTRO_TEXT: String = "Auto plays the turns of every character you have set up.\nAnyone you haven't set up still waits for you."
const STOPPED_TEXT: String = "Auto was switched off because two party members fell in battle."
const PRIMARY_FIRST_TEXT: String = "Set up a Primary action first."
const HELP_TEXT: String = """[b]AUTO[/b]
Switches Auto on or off for the whole party. It stays that way from battle to battle. If two party members fall in the same battle, the game switches it off and the button shows a warning until you turn it back on.

[b]PRIMARY[/b]
What the character normally does: Attack, a Skill or Magic. Without a Primary action, the character waits for you.

[b]SECONDARY[/b]
A second skill or spell, used at the moment you choose:
• Initial action: on the character's first turn of the battle.
• Hard battle: every turn, when the enemies average at least 50% more HP than the party, or are 3 or more levels higher. This is decided when the battle starts.
• Primary can't be used: when there isn't enough MP, the character is silenced, or nobody needs it.
If neither action can be used, the character attacks.

[b]MP RESERVE[/b]
MP the character never spends on its own. At 30%, it always keeps 30% of its maximum MP.

[b]HEALS AND BUFFS[/b]
Heals are only used on someone below the HP you set. Buffs aren't repeated while they are still active.

[b]DEFENSE[/b]
Two rules for when the character's own HP gets low. They come before everything else, and the lower HP % wins.
• Defend: guards until its HP is back above the limit.
• Use item: drinks the smallest health potion that heals it fully, or the strongest one you have.
• Group heal: also allows group potions, when two or more characters are hurt or no single potions are left.
• Run: tries to escape. If it works, the whole party leaves the battle.

[b]OPENING THIS MENU[/b]
Use the AUTO button in battle, the Auto Battler button next to the map, the character sheet, or the B key. While Auto is playing a battle, tap the panel at the bottom left. The game is paused while it is open."""

var is_open: bool = false

var _was_paused: bool = false
var _slot: int = 0
var _tab: Tab = Tab.AUTO

var _root: Control
var _tab_buttons: Array[Button] = []
var _member_row: HBoxContainer
var _member_buttons: Array[Button] = []
var _auto_page: VBoxContainer
var _toggle_button: Button
var _status_label: Label
var _stopped_label: Label
var _setup_scroll: ScrollContainer
var _primary_page: AutoBattleActionPage
var _secondary_page: AutoBattleActionPage
var _defense_page: AutoBattleDefensePage
var _blank_page: CenterContainer
var _help_page: VBoxContainer
var _help_text: RichTextLabel


func _ready() -> void:
	layer = 95 # above the character sheet and the other HUD menus
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()
	KeyboardModal.attach(_root, _on_cancel)
	SignalBus.auto_battle_changed.connect(func(_enabled: bool) -> void: _refresh_auto_page())
	# Safety net: never leave a paused menu over a battle that started anyway.
	SignalBus.combat_started.connect(func(_a: Variant, _b: Array, _c: String) -> void: close_menu())


func open_menu(slot_index: int = -1) -> void:
	if is_open or GameState.current_party == null:
		return
	is_open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	_slot = slot_index if _member(slot_index) != null else _first_member()
	_build_member_buttons()
	_help_page.hide()
	_show_tab(Tab.AUTO)
	_root.show()
	_play_sound()
	menu_opened.emit()


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	_root.hide()
	get_tree().paused = _was_paused
	get_viewport().gui_release_focus()
	_play_sound()
	menu_closed.emit()


## Esc / B: help goes back to the AUTO tab, anything else closes the menu.
func _on_cancel() -> void:
	if _help_page.visible:
		_show_tab(Tab.AUTO)
	else:
		close_menu()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed(&"auto_battle_menu") and not event.is_echo():
		get_viewport().set_input_as_handled()
		close_menu()


# ==============================================================================
# Party
# ==============================================================================
func _member(slot_index: int) -> CatCharacter:
	var slots: Array = GameState.current_party.slots
	return slots[slot_index] as CatCharacter if slot_index >= 0 and slot_index < slots.size() else null


func _first_member() -> int:
	for i: int in GameState.current_party.slots.size():
		if _member(i) != null:
			return i
	return 0


func _build_member_buttons() -> void:
	for child: Node in _member_row.get_children():
		_member_row.remove_child(child)
		child.queue_free()
	_member_buttons.clear()
	for i: int in GameState.current_party.slots.size():
		var button: Button = Button.new()
		button.toggle_mode = true
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.custom_minimum_size = Vector2(0.0, 48.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ShardsMenuStyle.style_button(button, ShardsMenuStyle.COLOR_ACCENT, 13)
		AutoBattleRow.tighten(button)
		button.pressed.connect(_on_member_pressed.bind(i))
		button.visible = _member(i) != null
		_member_row.add_child(button)
		_member_buttons.append(button)


func _on_member_pressed(slot_index: int) -> void:
	_slot = slot_index
	_play_sound()
	_show_tab(_tab)


# ==============================================================================
# Tabs
# ==============================================================================
func _show_tab(tab: Tab) -> void:
	_tab = tab
	var cat: CatCharacter = _member(_slot)
	if cat == null:
		return
	var config: Dictionary = GameState.auto_battle_config(cat)
	var needs_primary: bool = tab == Tab.SECONDARY and not AutoBattle.is_configured(config)
	_help_page.hide()
	_auto_page.visible = tab == Tab.AUTO
	_member_row.visible = tab != Tab.AUTO
	_blank_page.visible = needs_primary
	_setup_scroll.visible = tab != Tab.AUTO and not needs_primary
	_primary_page.visible = tab == Tab.PRIMARY
	_secondary_page.visible = tab == Tab.SECONDARY
	_defense_page.visible = tab == Tab.DEFENSE
	match tab:
		Tab.PRIMARY:
			_primary_page.show_character(cat, config)
		Tab.SECONDARY:
			if not needs_primary:
				_secondary_page.show_character(cat, config)
		Tab.DEFENSE:
			_defense_page.show_character(config)
	_setup_scroll.scroll_vertical = 0
	_refresh_chrome()
	_refresh_auto_page()


## Tab buttons (SECONDARY is greyed out until this character has a Primary) and the character row
## (a dot marks everyone who is set up).
func _refresh_chrome() -> void:
	var cat: CatCharacter = _member(_slot)
	var has_primary: bool = cat != null and AutoBattle.is_configured(GameState.auto_battle_config(cat))
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == int(_tab))
		_tab_buttons[i].modulate.a = 0.4 if i == int(Tab.SECONDARY) and not has_primary else 1.0
	for i: int in _member_buttons.size():
		var member: CatCharacter = _member(i)
		if member == null:
			continue
		var is_ready: bool = AutoBattle.is_configured(GameState.auto_battle_config(member))
		_member_buttons[i].text = ("● " if is_ready else "") + member.name
		_member_buttons[i].set_pressed_no_signal(i == _slot)


func _refresh_auto_page() -> void:
	if not is_open:
		return
	var on: bool = GameState.auto_battle_enabled
	_toggle_button.text = "AUTO IS ON" if on else "AUTO IS OFF"
	ShardsMenuStyle.style_button(_toggle_button, COLOR_ON if on else ShardsMenuStyle.COLOR_ACCENT, 26)
	if on:
		_toggle_button.add_theme_color_override("font_color", COLOR_ON)
		_toggle_button.add_theme_stylebox_override("normal", ShardsMenuStyle.box(ShardsMenuStyle.COLOR_TILE, COLOR_ON))
	_stopped_label.visible = GameState.auto_battle_stopped
	var total: int = 0
	var ready_count: int = 0
	for i: int in GameState.current_party.slots.size():
		var member: CatCharacter = _member(i)
		if member == null:
			continue
		total += 1
		if AutoBattle.is_configured(GameState.auto_battle_config(member)):
			ready_count += 1
	_status_label.text = "Set up: %d of %d characters" % [ready_count, total]


func _on_toggle_pressed() -> void:
	_play_sound()
	GameState.set_auto_battle(not GameState.auto_battle_enabled)


func _on_help_pressed() -> void:
	_play_sound()
	_auto_page.hide()
	_help_page.show()
	_help_text.scroll_to_line(0)


# ==============================================================================
# Build (once)
# ==============================================================================
func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = PANEL_SIZE
	var panel_style: StyleBoxFlat = ShardsMenuStyle.panel_box()
	panel_style.set_content_margin_all(22.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	_build_header(column)
	_build_auto_page(column)
	_build_help_page(column)
	_member_row = HBoxContainer.new()
	_member_row.add_theme_constant_override("separation", 6)
	column.add_child(_member_row)
	_build_setup_pages(column)


func _build_header(column: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	column.add_child(header)
	var title: Label = Label.new()
	title.text = "AUTO BATTLER"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ShardsMenuStyle.style_title(title, 24)
	header.add_child(title)
	var close: Button = ShardsMenuStyle.make_row_button("CLOSE")
	close.custom_minimum_size = Vector2(110.0, 40.0)
	AutoBattleRow.tighten(close)
	close.pressed.connect(close_menu)
	header.add_child(close)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	for i: int in TAB_TITLES.size():
		var button: Button = ShardsMenuStyle.make_row_button(TAB_TITLES[i])
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0.0, 46.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void:
			_play_sound()
			_show_tab(i as Tab))
		tabs.add_child(button)
		_tab_buttons.append(button)


func _build_auto_page(column: VBoxContainer) -> void:
	_auto_page = VBoxContainer.new()
	_auto_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_auto_page.alignment = BoxContainer.ALIGNMENT_CENTER
	_auto_page.add_theme_constant_override("separation", 22)
	column.add_child(_auto_page)
	_stopped_label = _centered_label(STOPPED_TEXT, 15)
	_stopped_label.add_theme_color_override("font_color", CreationUI.YELLOW)
	_auto_page.add_child(_stopped_label)
	_toggle_button = Button.new()
	_toggle_button.custom_minimum_size = Vector2(320.0, 84.0)
	_toggle_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toggle_button.pressed.connect(_on_toggle_pressed)
	KeyboardModal.set_default(_toggle_button)
	_auto_page.add_child(_toggle_button)
	_auto_page.add_child(_centered_label(INTRO_TEXT, 16))
	_status_label = _centered_label("", 15)
	_status_label.add_theme_color_override("font_color", ShardsMenuStyle.COLOR_ACCENT)
	_auto_page.add_child(_status_label)
	var help: Button = ShardsMenuStyle.make_row_button("HELP")
	help.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	help.pressed.connect(_on_help_pressed)
	_auto_page.add_child(help)


func _build_help_page(column: VBoxContainer) -> void:
	_help_page = VBoxContainer.new()
	_help_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_help_page.add_theme_constant_override("separation", 12)
	column.add_child(_help_page)
	_help_text = RichTextLabel.new()
	_help_text.bbcode_enabled = true
	_help_text.text = HELP_TEXT
	_help_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ShardsMenuStyle.style_body(_help_text, 15)
	_help_page.add_child(_help_text)
	var back: Button = ShardsMenuStyle.make_row_button("BACK")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_on_cancel)
	_help_page.add_child(back)


func _build_setup_pages(column: VBoxContainer) -> void:
	_setup_scroll = ScrollContainer.new()
	_setup_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_setup_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_setup_scroll.follow_focus = true
	column.add_child(_setup_scroll)
	var pages: VBoxContainer = VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_scroll.add_child(pages)
	_primary_page = AutoBattleActionPage.create(false)
	_primary_page.changed.connect(_refresh_chrome)
	pages.add_child(_primary_page)
	_secondary_page = AutoBattleActionPage.create(true)
	pages.add_child(_secondary_page)
	_defense_page = AutoBattleDefensePage.new()
	pages.add_child(_defense_page)

	_blank_page = CenterContainer.new()
	_blank_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_blank_page.add_child(_centered_label(PRIMARY_FIRST_TEXT, 18))
	column.add_child(_blank_page)


func _centered_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_body(label, font_size)
	return label


func _play_sound() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-press")
