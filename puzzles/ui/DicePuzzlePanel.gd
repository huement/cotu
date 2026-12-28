# res://puzzles/ui/DicePuzzlePanel.gd
class_name DicePuzzlePanel
extends CanvasLayer
## Full-screen dice riddle lock, styled like CodeLockPanel (ShardsMenuStyle). Pauses the tree.
## Shows a row of procedurally drawn dice and one or more number counters the player fills in.
## Used by every dice puzzle (PetalsRosePuzzle, PolarBearsPuzzle, OppositeSumPuzzle); each one
## fills a Spec with its dice, look, counter labels, answers and practice roller.
##
## Optional practice rolls (classic "Petals around the rose" style): roll fresh dice, guess,
## and the panel tells you the real answer. Practice never opens the lock.
##
## Keys: 0-9 type into the selected counter, Backspace = delete a digit, <- -> select counter,
## Up/Down = +/-1, Enter = try, R = practice roll, Esc = back to the lock / leave.
## Mouse: click a counter to select, wheel or arrow buttons to change it, buttons below.

signal solved
signal closed
## Wrong answer on the real lock (not practice) -> DoorLockPuzzle failure penalty.
signal failed


## Everything the panel needs, filled by the puzzle node.
class Spec:
	extends RefCounted
	var title: String = "DICE LOCK"
	var hint: String = ""
	var dice: Array[int] = []
	## Front faces for cube view (empty = flat dice).
	var fronts: Array[int] = []
	var look: DiceFaceView.Look = DiceFaceView.Look.CLASSIC
	## Flat dice use the game's 3D d6 (DiceRoll3D, forced results). False = drawn DiceFaceView.
	var use_3d_dice: bool = true
	## Mesh for the 3D dice (d666 by default; ACO = hard-to-read glyph dice).
	var dice_model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666
	var field_labels: Array[String] = ["ANSWER"]
	var answers: Array[int] = [0]
	var max_value: int = 99
	var idle_text: String = "Type or roll the answer, then press UNLOCK"
	## Number of practice rolls allowed (0 = no practice button).
	var practice_count: int = 0
	## func(rng: RandomNumberGenerator) -> Dictionary {"dice": Array[int], "fronts": Array[int], "answers": Array[int]}
	var practice_roller: Callable = Callable()


const DIGIT_FONT: FontFile = preload("res://resources/Fonts/PixeloidSans-Bold.ttf")
const ARROW_UP: Texture2D = preload("res://ui/icons/menu/arrow_up.svg")
const ARROW_DOWN: Texture2D = preload("res://ui/icons/menu/arrow_down.svg")
const COLOR_WRONG: Color = Color(1.0, 0.25, 0.3)
const COLOR_RIGHT: Color = Color(0.35, 1.0, 0.55)
const COLOR_PRACTICE: Color = Color(1.0, 0.82, 0.38)
const COUNTER_SIZE: Vector2 = Vector2(150.0, 120.0)
const COUNTER_FONT_SIZE: int = 84

var spec: Spec = null
var _values: Array[int] = []
var _selected: int = 0
var _fresh: bool = true
var _busy: bool = false
var _was_paused: bool = false
var _practicing: bool = false
var _practice_left: int = 0
var _practice_answers: Array[int] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _panel: PanelContainer
var _dice_row: HBoxContainer
var _dice_views: Array[Control] = []
var _mode_label: Label
var _counter_tiles: Array[PanelContainer] = []
var _counter_labels: Array[Label] = []
var _status: Label
var _unlock_button: Button
var _practice_button: Button


static func open(tree: SceneTree, p_spec: Spec) -> DicePuzzlePanel:
	var panel := DicePuzzlePanel.new()
	panel.spec = p_spec
	tree.root.add_child(panel)
	panel._build()
	return panel


func _init() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()


func _ready() -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true


# ------------------------------------------------------------------------------
# UI
# ------------------------------------------------------------------------------
func _build() -> void:
	if spec == null:
		spec = Spec.new()
	_practice_left = spec.practice_count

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
	title_label.text = spec.title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_title(title_label, 28)
	vbox.add_child(title_label)

	if not spec.hint.is_empty():
		var hint_label := Label.new()
		hint_label.text = spec.hint
		hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_label.custom_minimum_size = Vector2(620.0, 0.0)
		ShardsMenuStyle.style_body(hint_label, 15, true)
		vbox.add_child(hint_label)

	_mode_label = Label.new()
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_title(_mode_label, 14)
	vbox.add_child(_mode_label)

	_dice_row = HBoxContainer.new()
	_dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dice_row.add_theme_constant_override("separation", 12)
	vbox.add_child(_dice_row)
	_show_dice(spec.dice, spec.fronts)

	var counters := HBoxContainer.new()
	counters.alignment = BoxContainer.ALIGNMENT_CENTER
	counters.add_theme_constant_override("separation", 24)
	vbox.add_child(counters)
	for i: int in spec.field_labels.size():
		_values.append(0)
		counters.add_child(_build_counter(i))

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(560.0, 0.0)
	ShardsMenuStyle.style_body(_status, 14, true)
	vbox.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vbox.add_child(buttons)
	var leave := ShardsMenuStyle.make_row_button("LEAVE")
	leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(close)
	buttons.add_child(leave)
	if spec.practice_count > 0 and spec.practice_roller.is_valid():
		_practice_button = ShardsMenuStyle.make_row_button("PRACTICE", null, COLOR_PRACTICE)
		_practice_button.focus_mode = Control.FOCUS_NONE
		_practice_button.custom_minimum_size = Vector2(190.0, 48.0)
		_practice_button.pressed.connect(_on_practice_pressed)
		buttons.add_child(_practice_button)
	_unlock_button = ShardsMenuStyle.make_row_button("UNLOCK", null, COLOR_RIGHT)
	_unlock_button.focus_mode = Control.FOCUS_NONE
	_unlock_button.custom_minimum_size = Vector2(200.0, 52.0)
	_unlock_button.pressed.connect(_submit)
	buttons.add_child(_unlock_button)

	_set_idle_status()
	_refresh()
	_panel.pivot_offset = _panel.size * 0.5
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.94, 0.94)
	var tween: Tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "modulate:a", 1.0, 0.2)
	tween.tween_property(_panel, "scale", Vector2.ONE, 0.3)
	_play_sound("open-menu")


func _show_dice(dice: Array[int], fronts: Array[int]) -> void:
	for child: Node in _dice_row.get_children():
		child.queue_free()
	_dice_views.clear()
	var cube: bool = not fronts.is_empty()
	for i: int in dice.size():
		if cube or not spec.use_3d_dice:
			_dice_views.append(_add_drawn_die(dice[i], fronts[i] if cube and i < fronts.size() else 0, i))
		else:
			_dice_views.append(_add_rolled_die(dice[i], i))


## The game's 3D d6 (DiceRoll3D), rolled with a forced result so it lands on [param face].
func _add_rolled_die(face: int, index: int) -> Control:
	var die := DiceRoll3D.new()
	die.model = spec.dice_model
	die.custom_minimum_size = Vector2(124.0, 124.0)
	die.die_scale = 0.85
	die.roll_duration = 1.0 + 0.12 * index
	die.visible_before_roll = false
	_dice_row.add_child(die)
	die.impact.connect(_on_die_impact)
	die.roll(face)
	return die


## Procedural fallback (cube view for 2-face puzzles, or use_3d_dice = false).
func _add_drawn_die(face: int, front: int, index: int) -> Control:
	var view := DiceFaceView.new()
	view.look = spec.look
	view.face = face
	view.front = front
	view.custom_minimum_size = Vector2(118.0, 118.0) if front > 0 else Vector2(100.0, 100.0)
	_dice_row.add_child(view)
	view.pivot_offset = view.custom_minimum_size * 0.5
	view.scale = Vector2(0.6, 0.6)
	create_tween().tween_property(view, "scale", Vector2.ONE, 0.22 + 0.04 * index).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return view


func _on_die_impact(strength: float) -> void:
	if strength >= 0.9:
		_play_sound("button-click")


func _build_counter(index: int) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)

	var label := Label.new()
	label.text = spec.field_labels[index]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_title(label, 15)
	column.add_child(label)

	var up := ShardsMenuStyle.make_row_button("", ARROW_UP)
	up.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	up.custom_minimum_size = Vector2(COUNTER_SIZE.x, 36.0)
	up.focus_mode = Control.FOCUS_NONE
	up.pressed.connect(_step.bind(index, 1))
	column.add_child(up)

	var tile := PanelContainer.new()
	tile.custom_minimum_size = COUNTER_SIZE
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.gui_input.connect(_on_counter_input.bind(index))
	column.add_child(tile)
	_counter_tiles.append(tile)

	var number := Label.new()
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.add_theme_font_override("font", DIGIT_FONT)
	number.add_theme_font_size_override("font_size", COUNTER_FONT_SIZE)
	number.add_theme_constant_override("outline_size", 10)
	tile.add_child(number)
	_counter_labels.append(number)

	var down := ShardsMenuStyle.make_row_button("", ARROW_DOWN)
	down.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down.custom_minimum_size = Vector2(COUNTER_SIZE.x, 36.0)
	down.focus_mode = Control.FOCUS_NONE
	down.pressed.connect(_step.bind(index, -1))
	column.add_child(down)
	return column


func _refresh(flash: Color = Color(0, 0, 0, 0)) -> void:
	var mode_accent: Color = COLOR_PRACTICE if _practicing else ShardsMenuStyle.COLOR_ACCENT
	for i: int in _counter_labels.size():
		var selected: bool = i == _selected
		var accent: Color = flash if flash.a > 0.0 else (mode_accent if selected else ShardsMenuStyle.COLOR_BORDER)
		var lit: bool = selected or flash.a > 0.0
		var box: StyleBoxFlat = ShardsMenuStyle.box(Color(0.0, 0.0, 0.0, 0.95), accent, 3 if lit else 2, 8)
		box.shadow_color = Color(accent, 0.45 if lit else 0.0)
		box.shadow_size = 14
		_counter_tiles[i].add_theme_stylebox_override("panel", box)
		_counter_labels[i].text = str(_values[i])
		var text_color: Color = flash if flash.a > 0.0 else (Color.WHITE if selected else ShardsMenuStyle.COLOR_TEXT)
		_counter_labels[i].add_theme_color_override("font_color", text_color)
		_counter_labels[i].add_theme_color_override("font_outline_color", Color(accent, 0.35))
	for view: Control in _dice_views:
		if view is DiceFaceView:
			(view as DiceFaceView).highlight = flash
		else:
			view.modulate = Color.WHITE.lerp(flash, 0.55) if flash.a > 0.0 else Color.WHITE
	if _practicing:
		_mode_label.text = "PRACTICE ROLL  -  %d LEFT" % _practice_left
		_mode_label.add_theme_color_override("font_color", COLOR_PRACTICE)
		_unlock_button.text = "GUESS"
	else:
		_mode_label.text = "THE LOCK"
		_mode_label.add_theme_color_override("font_color", ShardsMenuStyle.COLOR_ACCENT)
		_unlock_button.text = "UNLOCK"
	if is_instance_valid(_practice_button):
		_practice_button.text = "BACK TO LOCK" if _practicing and _practice_left <= 0 else "PRACTICE (%d)" % _practice_left
		_practice_button.disabled = _practice_left <= 0 and not _practicing


func _set_idle_status() -> void:
	_status.add_theme_color_override("font_color", COLOR_PRACTICE if _practicing else ShardsMenuStyle.COLOR_MUTED)
	_status.text = "Practice: guess, and the dice will tell you the answer." if _practicing else spec.idle_text


# ------------------------------------------------------------------------------
# Input
# ------------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if _busy:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		if _practicing:
			_leave_practice()
		else:
			close()
	elif event is InputEventKey and event.pressed:
		var key := event as InputEventKey
		var digit: int = _key_digit(key)
		if digit >= 0:
			_type_digit(digit)
		elif key.keycode == KEY_BACKSPACE:
			_fresh = false
			_set_value(_selected, floori(_values[_selected] / 10.0))
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_submit()
		elif key.keycode == KEY_LEFT:
			_select(wrapi(_selected - 1, 0, _values.size()))
		elif key.keycode == KEY_RIGHT or key.keycode == KEY_TAB:
			_select(wrapi(_selected + 1, 0, _values.size()))
		elif key.keycode == KEY_UP:
			_step(_selected, 1)
		elif key.keycode == KEY_DOWN:
			_step(_selected, -1)
		elif key.keycode == KEY_R and is_instance_valid(_practice_button):
			_on_practice_pressed()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _on_counter_input(event: InputEvent, index: int) -> void:
	if _busy or not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_step(index, 1)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_step(index, -1)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		_select(index)


func _key_digit(key: InputEventKey) -> int:
	if key.keycode >= KEY_0 and key.keycode <= KEY_9:
		return key.keycode - KEY_0
	if key.keycode >= KEY_KP_0 and key.keycode <= KEY_KP_9:
		return key.keycode - KEY_KP_0
	return -1


## First digit after selecting replaces the value, later digits append (capped at max_value).
func _type_digit(digit: int) -> void:
	var current: int = _values[_selected]
	var next: int = digit if _fresh else current * 10 + digit
	if next > spec.max_value:
		next = digit
	_fresh = false
	_set_value(_selected, next)


func _step(index: int, delta: int) -> void:
	if _busy:
		return
	if index != _selected:
		_select(index)
	_fresh = true
	_set_value(index, wrapi(_values[index] + delta, 0, spec.max_value + 1))


func _set_value(index: int, value: int) -> void:
	_values[index] = clampi(value, 0, spec.max_value)
	_play_sound("button-click")
	_refresh()
	var label: Label = _counter_labels[index]
	label.pivot_offset = label.size * 0.5
	label.scale = Vector2(1.0, 0.75)
	create_tween().tween_property(label, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _select(index: int) -> void:
	_selected = index
	_fresh = true
	_refresh()


# ------------------------------------------------------------------------------
# Practice
# ------------------------------------------------------------------------------
func _on_practice_pressed() -> void:
	if _busy:
		return
	if _practice_left <= 0:
		if _practicing:
			_leave_practice()
		return
	var result: Dictionary = spec.practice_roller.call(_rng) as Dictionary
	var dice: Array[int] = []
	dice.assign(result.get("dice", []) as Array)
	var fronts: Array[int] = []
	fronts.assign(result.get("fronts", []) as Array)
	_practice_answers.assign(result.get("answers", []) as Array)
	_practice_left -= 1
	_practicing = true
	_show_dice(dice, fronts)
	_clear_values()
	_set_idle_status()
	_play_sound("button-click")
	_refresh()


func _leave_practice() -> void:
	_practicing = false
	_show_dice(spec.dice, spec.fronts)
	_clear_values()
	_set_idle_status()
	_refresh()


func _clear_values() -> void:
	for i: int in _values.size():
		_values[i] = 0
	_select(0)


# ------------------------------------------------------------------------------
# Result
# ------------------------------------------------------------------------------
func entered_values() -> Array[int]:
	return _values.duplicate()


static func answers_match(entered: Array[int], expected: Array[int]) -> bool:
	if entered.size() != expected.size():
		return false
	for i: int in entered.size():
		if entered[i] != expected[i]:
			return false
	return true


func _submit() -> void:
	if _busy:
		return
	if _practicing:
		_reveal_practice()
	elif answers_match(_values, spec.answers):
		_on_right()
	else:
		_on_wrong()


func _format_answers(values: Array[int]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i: int in values.size():
		var label: String = spec.field_labels[i] if i < spec.field_labels.size() else ""
		parts.append("%s %d" % [label, values[i]] if spec.field_labels.size() > 1 else str(values[i]))
	return ", ".join(parts)


func _reveal_practice() -> void:
	var right: bool = answers_match(_values, _practice_answers)
	_play_sound("button-confirm" if right else "button-close")
	_status.add_theme_color_override("font_color", COLOR_RIGHT if right else COLOR_PRACTICE)
	if right:
		_status.text = "Yes! The answer was %s." % _format_answers(_practice_answers)
	else:
		_status.text = "No - the answer was %s." % _format_answers(_practice_answers)
	_status.text += "  Roll again, or press Esc to face the lock." if _practice_left > 0 else "  No practice rolls left - back to the lock."
	_refresh(COLOR_RIGHT if right else Color(0, 0, 0, 0))
	_fresh = true


func _on_wrong() -> void:
	_busy = true
	_play_sound("button-close")
	failed.emit()
	_status.text = "The lock doesn't budge."
	_status.add_theme_color_override("font_color", COLOR_WRONG)
	_refresh(COLOR_WRONG)
	var start: Vector2 = _panel.position
	var tween: Tween = create_tween()
	for offset: float in [-18.0, 16.0, -12.0, 8.0, -4.0, 0.0]:
		tween.tween_property(_panel, "position:x", start.x + offset, 0.045)
	await tween.finished
	await get_tree().create_timer(0.35, true, false, true).timeout
	_busy = false
	_set_idle_status()
	_select(0)


func _on_right() -> void:
	_busy = true
	_play_sound("button-confirm")
	_status.text = "CLICK. The lock gives way!"
	_status.add_theme_color_override("font_color", COLOR_RIGHT)
	_refresh(COLOR_RIGHT)
	var tween: Tween = create_tween().set_parallel(true)
	for view: Control in _dice_views:
		view.pivot_offset = view.size * 0.5
		tween.tween_property(view, "scale", Vector2(1.12, 1.12), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(1.0, true, false, true).timeout
	solved.emit()
	close()


func close() -> void:
	if not is_inside_tree():
		return
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


func _play_sound(sound_name: String) -> void:
	if is_instance_valid(AudioManager) and AudioManager.has_method("play_ui_sound"):
		AudioManager.play_ui_sound(sound_name)
