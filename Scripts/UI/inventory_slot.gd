# res://Scripts/UI/inventory_slot.gd
class_name InventorySlot
extends Button
## One square of the inventory grid: a border, the item icon ICON_GAP px inside it, and a small
## amount badge in the bottom-right corner. The badge shares the slot's right and bottom border and
## draws its own thinner line on the top and left. CharacterInventoryGrid decides how big slots are.

const BORDER_WIDTH: int = 2
const BADGE_BORDER_WIDTH: int = 1
## Empty space between the border and the icon, on every side.
const ICON_GAP: int = 2
const MIN_BADGE_SIZE: float = 16.0
## Badge size as a share of the slot (2 digits have to fit).
const BADGE_RATIO: float = 0.3
## The pixel font is drawn on a 9 px grid, so multiples of 9 stay sharp.
const BADGE_FONT_SIZE: int = 9
const TOUCH_BADGE_FONT_SIZE: int = 18

const COLOR_BORDER: Color = Color("52ffff")
const COLOR_BORDER_EMPTY: Color = Color(0.32, 1.0, 1.0, 0.22)
const COLOR_BG: Color = Color("141414")
const COLOR_BG_EMPTY: Color = Color(0.08, 0.08, 0.08, 0.6)
const COLOR_BG_HOVER: Color = Color("3da3a3")
const COLOR_BADGE_BG: Color = Color.BLACK
const COLOR_BADGE_TEXT: Color = Color("ffff00")

const BADGE_FONT: FontFile = preload("res://resources/Fonts/PixeloidSans.ttf")

var _badge: Panel = null


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	clip_text = true
	add_theme_stylebox_override("normal", _box(COLOR_BG, COLOR_BORDER))
	add_theme_stylebox_override("hover", _box(COLOR_BG_HOVER, COLOR_BORDER))
	add_theme_stylebox_override("pressed", _box(COLOR_BG_HOVER.darkened(0.2), COLOR_BORDER))
	add_theme_stylebox_override("disabled", _box(COLOR_BG_EMPTY, COLOR_BORDER_EMPTY))
	add_theme_color_override("font_color", COLOR_BORDER)
	add_theme_font_size_override("font_size", BADGE_FONT_SIZE)


## Fills the slot. Never called = an empty, disabled-looking slot (set `disabled` yourself).
func show_item(item: ItemData, count: int, touch: bool) -> void:
	if is_instance_valid(item.icon):
		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.name = "Icon"
		icon_rect.texture = item.icon
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(icon_rect)
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, BORDER_WIDTH + ICON_GAP)
	else:
		text = item.item_name.left(4).to_upper()
	if count > 1:
		_add_badge(count, touch)


## Makes the slot a square with this side length.
func set_side(side: float) -> void:
	custom_minimum_size = Vector2(side, side)
	if _badge == null:
		return
	var badge_side: float = maxf(MIN_BADGE_SIZE, roundf(side * BADGE_RATIO))
	_badge.offset_left = -badge_side - BORDER_WIDTH
	_badge.offset_top = -badge_side - BORDER_WIDTH
	_badge.offset_right = -BORDER_WIDTH
	_badge.offset_bottom = -BORDER_WIDTH


func _add_badge(count: int, touch: bool) -> void:
	_badge = Panel.new()
	_badge.name = "AmountBadge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = COLOR_BADGE_BG
	style.border_color = COLOR_BORDER
	style.border_width_left = BADGE_BORDER_WIDTH
	style.border_width_top = BADGE_BORDER_WIDTH
	style.anti_aliasing = false
	_badge.add_theme_stylebox_override("panel", style)
	add_child(_badge)

	var label: Label = Label.new()
	label.name = "Amount"
	label.text = str(count)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", BADGE_FONT)
	label.add_theme_font_size_override("font_size", TOUCH_BADGE_FONT_SIZE if touch else BADGE_FONT_SIZE)
	label.add_theme_color_override("font_color", COLOR_BADGE_TEXT)
	_badge.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = BADGE_BORDER_WIDTH
	label.offset_top = BADGE_BORDER_WIDTH


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(BORDER_WIDTH)
	style.anti_aliasing = false
	return style
