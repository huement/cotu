# res://Scripts/UI/Menus/hud_nine_menu.gd
class_name HudNineMenu
extends CanvasLayer
## Ask Nine: one tabbed reference for every spell, skill, stat, and status effect.
## Every tab is the same layout — tabs across the top, list on the left (30%), detail on the right (70%).
## The list row is NineCodexRow (icon, one-line title, one-line description). A bestiary tab can be
## added later by extending NineCodex; this screen does not grow a second layout for it.
## Touch layouts keep that split (phones here are wider than the desktop view) and enlarge the type
## and the rows. See _documentation/MOBILE_UI.md.

signal menu_opened
signal menu_closed

const LIST_SHARE: float = 0.30
const TOUCH_FONT_SCALE: float = 1.25
const TOUCH_ROW_SCALE: float = 1.45
const CLOSE_ICON: Texture2D = preload("res://ui/icons/menu/square_cross.svg")

@onready var _root: Control = %Root as Control
@onready var _dim: ColorRect = %Dim as ColorRect
@onready var _frame: MarginContainer = %Frame as MarginContainer
@onready var _panel: PanelContainer = %Panel as PanelContainer
@onready var _header: HBoxContainer = %Header as HBoxContainer
@onready var _title: Label = %TitleLabel as Label
@onready var _close_button: Button = %CloseButton as Button
@onready var _tab_bar: HBoxContainer = %TabBar as HBoxContainer
@onready var _list_column: VBoxContainer = %ListColumn as VBoxContainer
@onready var _list_scroll: ScrollContainer = %ListScroll as ScrollContainer
@onready var _list: VBoxContainer = %List as VBoxContainer
@onready var _detail_panel: PanelContainer = %DetailPanel as PanelContainer
@onready var _detail_scroll: ScrollContainer = %DetailScroll as ScrollContainer
@onready var _detail_box: VBoxContainer = %DetailBox as VBoxContainer
@onready var _icon_frame: PanelContainer = %IconFrame as PanelContainer
@onready var _detail_icon: TextureRect = %DetailIcon as TextureRect
@onready var _detail_mark: Label = %DetailMark as Label
@onready var _detail_title: Label = %DetailTitle as Label
@onready var _detail_body: Label = %DetailBody as Label
@onready var _detail_facts: VBoxContainer = %DetailFacts as VBoxContainer

var is_open: bool = false

var _was_paused: bool = false
var _tab: int = 0
var _tab_group: ButtonGroup = ButtonGroup.new()
var _tab_buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root.hide()
	_tab_group.allow_unpress = false
	_style_chrome()
	_build_tabs()
	ShardsMenuStyle.style_button(%CraftButton)
	%CraftButton.pressed.connect(%Crafting.show)
	%Crafting.hidden.connect(_on_crafting_hidden)
	_close_button.pressed.connect(close_menu)
	_dim.gui_input.connect(_on_dim_input)
	if not SignalBus.combat_started.is_connected(_on_combat_started):
		SignalBus.combat_started.connect(_on_combat_started)
	if get_tree().current_scene == self:
		open_menu.call_deferred()


func toggle_menu() -> void:
	if is_open:
		close_menu()
	else:
		open_menu()


func open_menu() -> void:
	if is_open or not is_inside_tree():
		return
	is_open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	_root.show()
	show_tab(_tab)
	_play_ui_sound("button-press")
	_animate_in()
	menu_opened.emit()


## The toolbar goes straight to recipes. Back returns to exploration in this mode.
func open_crafting() -> void:
	if is_open:
		return
	open_menu()
	_frame.hide()
	%Crafting.show()


func _on_crafting_hidden() -> void:
	if not _frame.visible:
		close_menu()


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	%Crafting.hide()
	_frame.show()
	_root.hide()
	get_tree().paused = _was_paused
	get_viewport().gui_release_focus()
	_play_ui_sound("button-press")
	menu_closed.emit()


## Fills the shared list + detail from one codex tab. Safe to call while the menu is open.
func show_tab(tab: int) -> void:
	_tab = clampi(tab, 0, NineCodex.TAB_LABELS.size() - 1)
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == _tab)
	_fill_list(NineCodex.entries(_tab))
	_apply_touch_layout()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if %Crafting.visible:
		%Crafting.hide()
	else:
		close_menu()


func _on_combat_started(_enemies: Variant, _party: Array, _facing: String) -> void:
	close_menu()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_menu()


func _on_tab_pressed(tab: int) -> void:
	if tab == _tab and _list.get_child_count() > 0:
		return
	_play_ui_sound("button-press")
	show_tab(tab)


func _on_row_pressed(row: NineCodexRow) -> void:
	_show_entry(row.entry)


# ------------------------------------------------------------------------------
# Chrome
# ------------------------------------------------------------------------------
func _style_chrome() -> void:
	_panel.add_theme_stylebox_override("panel", ShardsMenuStyle.panel_box())
	_detail_panel.add_theme_stylebox_override("panel", ShardsMenuStyle.box(
		ShardsMenuStyle.COLOR_TILE, ShardsMenuStyle.COLOR_BORDER, 1, 6))
	var icon_style: StyleBoxFlat = ShardsMenuStyle.box(Color.BLACK, Color(ShardsMenuStyle.COLOR_ACCENT, 0.45), 1, 4)
	icon_style.set_content_margin_all(4.0)
	_icon_frame.add_theme_stylebox_override("panel", icon_style)
	ShardsMenuStyle.style_title(_title, 26)
	ShardsMenuStyle.style_title(_detail_title, 22)
	ShardsMenuStyle.style_body(_detail_body, 15, false)
	ShardsMenuStyle.style_body(_detail_mark, 18, false)
	_detail_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ShardsMenuStyle.style_button(_close_button)
	_close_button.text = "CLOSE"
	_close_button.icon = CLOSE_ICON
	_close_button.tooltip_text = "Close (Esc)"
	_close_button.add_theme_constant_override("icon_max_width", 18)
	_list_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_column.size_flags_stretch_ratio = LIST_SHARE
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_stretch_ratio = 1.0 - LIST_SHARE
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.follow_focus = true
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _build_tabs() -> void:
	for i: int in NineCodex.TAB_LABELS.size():
		var button := Button.new()
		button.text = NineCodex.TAB_LABELS[i]
		button.toggle_mode = true
		button.button_group = _tab_group
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 42.0)
		ShardsMenuStyle.style_button(button, ShardsMenuStyle.COLOR_ACCENT, 15)
		button.pressed.connect(_on_tab_pressed.bind(i))
		_tab_bar.add_child(button)
		_tab_buttons.append(button)
	ShardsMenuStyle.link_focus_row(_tab_buttons)


func _apply_touch_layout() -> void:
	var touch: bool = MobileUI.is_wanted()
	var pad_x: int = 18 if touch else 32
	var pad_y: int = 14 if touch else 24
	var insets: Dictionary = MobileUI.safe_insets(_frame)
	_frame.add_theme_constant_override("margin_left", pad_x + int(insets.get("left", 0.0)))
	_frame.add_theme_constant_override("margin_right", pad_x + int(insets.get("right", 0.0)))
	_frame.add_theme_constant_override("margin_top", pad_y + int(insets.get("top", 0.0)))
	_frame.add_theme_constant_override("margin_bottom", pad_y + int(insets.get("bottom", 0.0)))
	_close_button.custom_minimum_size = Vector2(140.0, 52.0 if touch else 40.0)
	for button: Button in _tab_buttons:
		button.custom_minimum_size.y = 52.0 if touch else 42.0
	MobileUI.restore_fonts(_header)
	MobileUI.restore_fonts(_tab_bar)
	MobileUI.restore_fonts(_detail_box)
	if touch:
		MobileUI.scale_fonts(_header, TOUCH_FONT_SCALE)
		MobileUI.scale_fonts(_tab_bar, TOUCH_FONT_SCALE)
		MobileUI.scale_fonts(_detail_box, TOUCH_FONT_SCALE)
	var row_scale: float = TOUCH_ROW_SCALE if touch else 1.0
	for child: Node in _list.get_children():
		var row := child as NineCodexRow
		if row != null:
			row.set_ui_scale(row_scale)


func _animate_in() -> void:
	_frame.modulate.a = 0.0
	var tween: Tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_frame, "modulate:a", 1.0, 0.16)


# ------------------------------------------------------------------------------
# List + detail (the same for every tab)
# ------------------------------------------------------------------------------
func _fill_list(rows: Array[NineCodexEntry]) -> void:
	var group := ButtonGroup.new()
	group.allow_unpress = false
	_clear(_list)
	var first: NineCodexRow = null
	for entry: NineCodexEntry in rows:
		var row := NineCodexRow.create(entry, group)
		row.pressed.connect(_on_row_pressed.bind(row))
		_list.add_child(row)
		if first == null:
			first = row
	if first != null:
		first.set_pressed_no_signal(true)
		_show_entry(first.entry)
		if is_open:
			first.grab_focus.call_deferred()
	else:
		_show_entry(null)


func _show_entry(entry: NineCodexEntry) -> void:
	_clear(_detail_facts)
	if entry == null:
		_detail_title.text = "ASK NINE"
		_detail_body.text = "Nothing is listed on this tab yet."
		_detail_icon.texture = null
		_detail_icon.hide()
		_detail_mark.text = ""
		_detail_mark.hide()
		return
	_detail_title.text = entry.title
	_detail_body.text = entry.body if not entry.body.is_empty() else entry.summary
	if entry.icon != null:
		_detail_icon.texture = entry.icon
		_detail_icon.show()
		_detail_mark.hide()
	else:
		_detail_icon.texture = null
		_detail_icon.hide()
		_detail_mark.text = entry.mark
		_detail_mark.visible = not entry.mark.is_empty()
	for fact: Dictionary in entry.facts:
		_detail_facts.add_child(_fact_row(str(fact.get("label", "")), str(fact.get("value", ""))))


func _fact_row(label_text: String, value_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	var name := Label.new()
	name.text = label_text.to_upper()
	name.custom_minimum_size = Vector2(148.0, 0.0)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	name.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ShardsMenuStyle.style_body(name, 13, true)
	var value := Label.new()
	value.text = value_text
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	value.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ShardsMenuStyle.style_body(value, 15, false)
	row.add_child(name)
	row.add_child(value)
	return row


func _clear(parent: Node) -> void:
	while parent.get_child_count() > 0:
		var child: Node = parent.get_child(0)
		parent.remove_child(child)
		child.free()


func _play_ui_sound(sound_name: String) -> void:
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_ui_sound"):
		AudioManager.play_ui_sound(sound_name)
