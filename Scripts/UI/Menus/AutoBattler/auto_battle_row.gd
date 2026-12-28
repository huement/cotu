# res://Scripts/UI/Menus/AutoBattler/auto_battle_row.gd
class_name AutoBattleRow
extends MarginContainer
## One setting in the Auto Battler menu: a label on the left and one control on the right
## (a list to pick from, a slider with a % field, or a YES / NO switch). Rows slide in when shown.

## The player changed the value (never emitted by the set_* functions).
signal changed

const LABEL_WIDTH: float = 230.0
const CONTROL_HEIGHT: float = 38.0
const SLIDE_DISTANCE: float = 60.0
const SLIDE_TIME: float = 0.22

var _box: HBoxContainer
var _select: OptionButton = null
var _slider: HSlider = null
var _field: SpinBox = null
var _switch: Button = null
var _tween: Tween = null


static func select_row(text: String) -> AutoBattleRow:
	var row: AutoBattleRow = _new_row(text)
	row._select = OptionButton.new()
	row._select.custom_minimum_size = Vector2(0.0, CONTROL_HEIGHT)
	row._select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row._select.fit_to_longest_item = false
	row._select.clip_text = true
	ShardsMenuStyle.style_button(row._select)
	tighten(row._select)
	row._select.add_theme_font_override("font", ShardsMenuStyle.BODY_FONT)
	var popup: PopupMenu = row._select.get_popup()
	popup.add_theme_font_override("font", ShardsMenuStyle.BODY_FONT)
	popup.add_theme_font_size_override("font_size", 16)
	popup.add_theme_constant_override("v_separation", 10)
	row._select.item_selected.connect(func(_index: int) -> void: row.changed.emit())
	row._box.add_child(row._select)
	return row


static func percent_row(text: String) -> AutoBattleRow:
	var row: AutoBattleRow = _new_row(text)
	row._slider = HSlider.new()
	row._slider.max_value = 100.0
	row._slider.step = 1.0
	row._slider.custom_minimum_size = Vector2(0.0, CONTROL_HEIGHT)
	row._slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row._box.add_child(row._slider)
	row._field = SpinBox.new()
	row._field.max_value = 100.0
	row._field.update_on_text_changed = true
	row._field.custom_minimum_size = Vector2(84.0, CONTROL_HEIGHT)
	row._field.get_line_edit().add_theme_font_override("font", ShardsMenuStyle.BODY_FONT)
	row._box.add_child(row._field)
	var unit: Label = Label.new()
	unit.text = "%"
	ShardsMenuStyle.style_body(unit, 17)
	row._box.add_child(unit)
	row._slider.value_changed.connect(func(value: float) -> void:
		row._field.set_value_no_signal(value)
		row.changed.emit())
	row._field.value_changed.connect(func(value: float) -> void:
		row._slider.set_value_no_signal(value)
		row.changed.emit())
	return row


static func switch_row(text: String) -> AutoBattleRow:
	var row: AutoBattleRow = _new_row(text)
	row._switch = Button.new()
	row._switch.toggle_mode = true
	row._switch.custom_minimum_size = Vector2(110.0, CONTROL_HEIGHT)
	ShardsMenuStyle.style_button(row._switch)
	tighten(row._switch)
	row._switch.toggled.connect(func(_on: bool) -> void:
		row._refresh_switch()
		row.changed.emit())
	row._box.add_child(row._switch)
	row._refresh_switch()
	return row


static func _new_row(text: String) -> AutoBattleRow:
	var row: AutoBattleRow = AutoBattleRow.new()
	row._box = HBoxContainer.new()
	row._box.add_theme_constant_override("separation", 12)
	row.add_child(row._box)
	var label: Label = Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
	ShardsMenuStyle.style_body(label, 16)
	row._box.add_child(label)
	return row


## The shared tile look has wide padding; rows are only CONTROL_HEIGHT tall.
static func tighten(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style: StyleBoxFlat = button.get_theme_stylebox(state) as StyleBoxFlat
		if style != null:
			style.content_margin_top = 4.0
			style.content_margin_bottom = 4.0


## Fills a select row. Each option is [label, value]; picks `current`, or the first one if it's gone.
func set_options(options: Array[Array], current: String) -> void:
	_select.clear()
	for option: Array in options:
		_select.add_item(str(option[0]))
		_select.set_item_metadata(_select.item_count - 1, str(option[1]))
		if str(option[1]) == current:
			_select.select(_select.item_count - 1)


func selected() -> String:
	return str(_select.get_selected_metadata()) if _select.selected >= 0 else ""


func set_percent(value: int) -> void:
	_slider.set_value_no_signal(value)
	_field.set_value_no_signal(value)


func percent() -> int:
	return int(_slider.value)


func set_on(on: bool) -> void:
	_switch.set_pressed_no_signal(on)
	_refresh_switch()


func is_on() -> bool:
	return _switch.button_pressed


func _refresh_switch() -> void:
	_switch.text = "YES" if _switch.button_pressed else "NO"


## Shows or hides the row. `animate` slides a newly shown row in from the right.
func set_shown(shown: bool, animate: bool) -> void:
	var appearing: bool = shown and not visible
	visible = shown
	if _tween != null and _tween.is_valid() and not appearing:
		return
	if not appearing or not animate or not is_inside_tree():
		_set_slide(0.0)
		return
	_tween = create_tween()
	_tween.tween_method(_set_slide, 1.0, 0.0, SLIDE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_slide(amount: float) -> void:
	add_theme_constant_override("margin_left", roundi(SLIDE_DISTANCE * amount))
	modulate.a = 1.0 - amount
