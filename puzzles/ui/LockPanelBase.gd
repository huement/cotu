# res://puzzles/ui/LockPanelBase.gd
class_name LockPanelBase
extends CanvasLayer
## Shared frame for the res://puzzles lock panels (same look as CodeLockPanel / ShardsMenuStyle):
## dimmed full-screen layer, centred panel with title + hint, open pop-in, pause while open,
## wrong-answer shake, sounds. Subclasses build their body into the VBox from _build_frame().
##
## Signals are the DoorLockPuzzle panel contract: solved (open the door), closed, failed
## (one wrong answer -> failure penalty).

signal solved
signal closed
signal failed

const DIGIT_FONT: FontFile = preload("res://resources/Fonts/PixeloidSans-Bold.ttf")
const ARROW_UP: Texture2D = preload("res://ui/icons/menu/arrow_up.svg")
const ARROW_DOWN: Texture2D = preload("res://ui/icons/menu/arrow_down.svg")
const COLOR_WRONG: Color = Color(1.0, 0.25, 0.3)
const COLOR_RIGHT: Color = Color(0.35, 1.0, 0.55)
const COLOR_AMBER: Color = Color(1.0, 0.72, 0.2)
const COLOR_DIM: Color = Color(0.22, 0.23, 0.26)

var _busy: bool = false
var _was_paused: bool = false
var _panel: PanelContainer
var _status: Label


func _init() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true


## Builds the frame and returns the content VBox (title + hint already in it).
func _build_frame(title: String, hint: String, hint_width: float = 620.0) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.78)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", ShardsMenuStyle.panel_box())
	center.add_child(_panel)

	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 28)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var title_label := Label.new()
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_title(title_label, 28)
	vbox.add_child(title_label)

	if not hint.is_empty():
		var hint_label := Label.new()
		hint_label.text = hint
		hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_label.custom_minimum_size = Vector2(hint_width, 0.0)
		ShardsMenuStyle.style_body(hint_label, 15, true)
		vbox.add_child(hint_label)
	return vbox


## Status line (add it where you want it in the body).
func _make_status(width: float = 560.0) -> Label:
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(width, 0.0)
	ShardsMenuStyle.style_body(_status, 14, true)
	return _status


func _set_status(text: String, color: Color = ShardsMenuStyle.COLOR_MUTED) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _make_button(text: String, accent: Color, callback: Callable, width: float = 170.0) -> Button:
	var button := ShardsMenuStyle.make_row_button(text, null, accent)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(width, 50.0)
	button.pressed.connect(callback)
	return button


## Pop-in once the body is built.
func _play_open() -> void:
	_panel.pivot_offset = _panel.size * 0.5
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.94, 0.94)
	var tween: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "modulate:a", 1.0, 0.2)
	tween.tween_property(_panel, "scale", Vector2.ONE, 0.3)
	_play_sound("open-menu")


## Red shake. Awaitable.
func _shake() -> void:
	var start: Vector2 = _panel.position
	var tween: Tween = create_tween()
	for offset: float in [-18.0, 16.0, -12.0, 8.0, -4.0, 0.0]:
		tween.tween_property(_panel, "position:x", start.x + offset, 0.045)
	await tween.finished


## Unpaused-safe wait (runs while the tree is paused).
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _key_digit(key: InputEventKey) -> int:
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		return key.keycode - KEY_0
	if key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9:
		return key.keycode - KEY_KP_0
	return -1


## A die widget: the game's 3D d6 (DiceRoll3D) or the drawn fallback (DiceFaceView).
static func make_die(face: int, use_3d: bool, side: float, look: DiceFaceView.Look = DiceFaceView.Look.CLASSIC, model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666) -> Control:
	if use_3d:
		var die := DiceRoll3D.new()
		die.model = model
		die.custom_minimum_size = Vector2(side, side)
		die.die_scale = 0.85
		die.roll_duration = 0.9
		die.visible_before_roll = false
		die.ready.connect(func() -> void: die.show_value(face), CONNECT_ONE_SHOT)
		return die
	var view := DiceFaceView.new()
	view.custom_minimum_size = Vector2(side, side)
	view.look = look
	view.face = face
	return view


## Shows [param face] on a widget from make_die(); [param animate] rolls the 3D die to it.
static func set_die(view: Control, face: int, animate: bool = false) -> void:
	if view is DiceRoll3D:
		var die := view as DiceRoll3D
		if not die.is_inside_tree():
			return
		if animate:
			die.roll(face)
		else:
			die.show_value(face)
	elif view is DiceFaceView:
		(view as DiceFaceView).face = face


## Bordered tile style used for dials / dice slots.
static func tile_box(accent: Color, lit: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = ShardsMenuStyle.box(Color(0.0, 0.0, 0.0, 0.95), accent, 3 if lit else 2, 8)
	box.shadow_color = Color(accent, 0.45 if lit else 0.0)
	box.shadow_size = 14
	return box


func close() -> void:
	if not is_inside_tree():
		return
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


func _play_sound(sound_name: String) -> void:
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_ui_sound"):
		AudioManager.play_ui_sound(sound_name)
