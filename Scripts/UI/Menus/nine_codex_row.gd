# res://Scripts/UI/Menus/nine_codex_row.gd
class_name NineCodexRow
extends Button
## The one list row for every Ask Nine tab: icon, one-line title, one-line description.
## Same proportions as AbilityRow, without the mana badge, so a stat and a spell line up.

const ROW_HEIGHT: float = 58.0
const ICON_SIZE: float = 44.0
const TITLE_SIZE: int = 14
const DETAIL_SIZE: int = 12

const COLOR_DETAIL: Color = Color(0.72, 0.78, 0.8)
const DETAIL_FONT: FontFile = preload("res://resources/Fonts/PixeloidMono.ttf")

var entry: NineCodexEntry = null

var _icon_frame: PanelContainer = null
var _title: Label = null
var _details: Label = null


static func create(row_entry: NineCodexEntry, group: ButtonGroup) -> NineCodexRow:
	var row := NineCodexRow.new()
	row.entry = row_entry
	row.toggle_mode = true
	row.button_group = group
	row._build()
	return row


## 1.0 is the desktop row. Touch layouts pass a larger factor so a finger can hit the row.
func set_ui_scale(factor: float) -> void:
	var scale: float = maxf(1.0, factor)
	custom_minimum_size = Vector2(0.0, ROW_HEIGHT * scale)
	var icon_size: float = ICON_SIZE * scale
	_icon_frame.custom_minimum_size = Vector2(icon_size, icon_size)
	_title.add_theme_font_size_override("font_size", roundi(TITLE_SIZE * scale))
	_details.add_theme_font_size_override("font_size", roundi(DETAIL_SIZE * scale))


func _build() -> void:
	var accent: Color = ShardsMenuStyle.COLOR_ACCENT
	text = ""
	custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_styles(accent)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	margin.add_child(hbox)

	_icon_frame = PanelContainer.new()
	_icon_frame.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	_icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_frame.add_theme_stylebox_override("panel", _box(Color.BLACK, Color(accent, 0.35), 1, 3, 1))
	hbox.add_child(_icon_frame)
	if entry.icon != null:
		var icon := TextureRect.new()
		icon.texture = entry.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon_frame.add_child(icon)
	else:
		var mark := Label.new()
		mark.text = entry.mark if not entry.mark.is_empty() else "?"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.add_theme_font_override("font", ShardsMenuStyle.TITLE_FONT)
		mark.add_theme_font_size_override("font_size", 13)
		mark.add_theme_color_override("font_color", accent)
		_icon_frame.add_child(mark)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_theme_constant_override("separation", 1)
	hbox.add_child(text_box)

	_title = _one_line(ShardsMenuStyle.TITLE_FONT, TITLE_SIZE, accent)
	_title.text = entry.title.to_upper()
	text_box.add_child(_title)
	_details = _one_line(DETAIL_FONT, DETAIL_SIZE, COLOR_DETAIL)
	_details.text = entry.summary
	text_box.add_child(_details)

	tooltip_text = entry.title + ("\n" + entry.summary if not entry.summary.is_empty() else "")


func _one_line(font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _apply_styles(accent: Color) -> void:
	var base := Color(ShardsMenuStyle.COLOR_TILE, 0.95)
	var hover := Color(base.lightened(0.08), base.a)
	var selected := Color(accent.darkened(0.78), 0.95)
	add_theme_stylebox_override("normal", _box(base, Color(accent, 0.25)))
	add_theme_stylebox_override("hover", _box(hover, Color(accent, 0.75)))
	add_theme_stylebox_override("pressed", _box(selected, accent, 2))
	add_theme_stylebox_override("hover_pressed", _box(Color(selected.lightened(0.05), selected.a), accent, 2))
	add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color(accent, 0.9), 1))
	add_theme_stylebox_override("disabled", _box(Color(base, base.a * 0.7), Color(accent, 0.1)))


static func _box(bg: Color, border: Color, border_width: int = 1, radius: int = 3, padding: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box
