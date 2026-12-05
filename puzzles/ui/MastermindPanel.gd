# res://puzzles/ui/MastermindPanel.gd
class_name MastermindPanel
extends LockPanelBase
## Dice Mastermind lock: N dice dials (faces 1-6). After each attempt the rune under each
## dial glows GREEN (right face, right slot), AMBER (right face, wrong slot) or stays DIM
## (DicePuzzleMath.mastermind_feedback, duplicates counted correctly). Earlier attempts are
## listed below. Optional attempt limit: running out resets the lock and closes the panel.
##
## Keys: 1-6 set the selected dial (and move right), <- -> select, Up/Down roll,
## Enter = try, Esc = leave. Mouse: arrows, wheel on a dial, click to select.

const DIAL_SIDE: float = 118.0
const HISTORY_ROWS: int = 6

var code: Array[int] = []
var max_attempts: int = 0
var use_3d_dice: bool = true
var dice_model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666

var _values: Array[int] = []
var _selected: int = 0
var _attempts: int = 0
var _dial_tiles: Array[PanelContainer] = []
var _dial_dice: Array[Control] = []
var _runes: Array[Panel] = []
var _attempts_label: Label
var _history: VBoxContainer


static func open(tree: SceneTree, p_code: Array[int], title: String, hint: String, p_max_attempts: int = 0, p_use_3d: bool = true, p_model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666) -> MastermindPanel:
	var panel := MastermindPanel.new()
	panel.code = p_code
	panel.max_attempts = p_max_attempts
	panel.use_3d_dice = p_use_3d
	panel.dice_model = p_model
	tree.root.add_child(panel)
	panel._build(title, hint)
	return panel


func _build(title: String, hint: String) -> void:
	var vbox: VBoxContainer = _build_frame(title, hint)

	var dials := HBoxContainer.new()
	dials.alignment = BoxContainer.ALIGNMENT_CENTER
	dials.add_theme_constant_override("separation", 18)
	vbox.add_child(dials)
	for i: int in code.size():
		_values.append(1)
		dials.add_child(_build_dial(i))

	_attempts_label = Label.new()
	_attempts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ShardsMenuStyle.style_title(_attempts_label, 14)
	vbox.add_child(_attempts_label)

	vbox.add_child(_make_status())

	_history = VBoxContainer.new()
	_history.alignment = BoxContainer.ALIGNMENT_CENTER
	_history.add_theme_constant_override("separation", 4)
	vbox.add_child(_history)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vbox.add_child(buttons)
	buttons.add_child(_make_button("LEAVE", ShardsMenuStyle.COLOR_ACCENT, close, 150.0))
	buttons.add_child(_make_button("TRY", COLOR_RIGHT, _submit, 200.0))

	_set_status("Set the dice, then TRY. Watch the runes.")
	_refresh()
	_play_open()


func _build_dial(index: int) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)

	var up := ShardsMenuStyle.make_row_button("", ARROW_UP)
	up.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	up.custom_minimum_size = Vector2(DIAL_SIDE, 36.0)
	up.focus_mode = Control.FOCUS_NONE
	up.pressed.connect(_roll.bind(index, 1))
	column.add_child(up)

	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(DIAL_SIDE, DIAL_SIDE)
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.gui_input.connect(_on_dial_input.bind(index))
	column.add_child(tile)
	_dial_tiles.append(tile)
	var die: Control = LockPanelBase.make_die(_values[index], use_3d_dice, DIAL_SIDE - 16.0, DiceFaceView.Look.RUNE, dice_model)
	die.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(die)
	_dial_dice.append(die)

	var down := ShardsMenuStyle.make_row_button("", ARROW_DOWN)
	down.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down.custom_minimum_size = Vector2(DIAL_SIDE, 36.0)
	down.focus_mode = Control.FOCUS_NONE
	down.pressed.connect(_roll.bind(index, -1))
	column.add_child(down)

	var rune_row := CenterContainer.new()
	column.add_child(rune_row)
	var rune := Panel.new()
	rune.custom_minimum_size = Vector2(26.0, 26.0)
	rune_row.add_child(rune)
	_runes.append(rune)
	_set_rune(index, DicePuzzleMath.MM_DIM)
	return column


static func feedback_color(state: int) -> Color:
	match state:
		DicePuzzleMath.MM_GREEN:
			return COLOR_RIGHT
		DicePuzzleMath.MM_AMBER:
			return COLOR_AMBER
	return COLOR_DIM


func _set_rune(index: int, state: int) -> void:
	var color: Color = feedback_color(state)
	var box: StyleBoxFlat = ShardsMenuStyle.box(Color(color, 0.85 if state != DicePuzzleMath.MM_DIM else 0.35), color.lightened(0.2), 2, 13)
	box.shadow_color = Color(color, 0.7 if state != DicePuzzleMath.MM_DIM else 0.0)
	box.shadow_size = 12
	_runes[index].add_theme_stylebox_override("panel", box)


func _refresh() -> void:
	for i: int in _dial_tiles.size():
		var selected: bool = i == _selected
		_dial_tiles[i].add_theme_stylebox_override("panel", LockPanelBase.tile_box(ShardsMenuStyle.COLOR_ACCENT if selected else ShardsMenuStyle.COLOR_BORDER, selected))
	if max_attempts > 0:
		_attempts_label.text = "ATTEMPT %d / %d" % [mini(_attempts + 1, max_attempts), max_attempts]
	else:
		_attempts_label.text = "ATTEMPT %d" % (_attempts + 1)
	_attempts_label.add_theme_color_override("font_color", ShardsMenuStyle.COLOR_ACCENT)


# ------------------------------------------------------------------------------
# Input
# ------------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if _busy:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
	elif event is InputEventKey and event.pressed:
		var key := event as InputEventKey
		var digit: int = _key_digit(key)
		if digit >= 1 and digit <= 6:
			_set_value(_selected, digit)
			_select(mini(_selected + 1, _values.size() - 1))
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_submit()
		elif key.keycode == KEY_LEFT or key.keycode == KEY_BACKSPACE:
			_select(wrapi(_selected - 1, 0, _values.size()))
		elif key.keycode == KEY_RIGHT:
			_select(wrapi(_selected + 1, 0, _values.size()))
		elif key.keycode == KEY_UP:
			_roll(_selected, 1)
		elif key.keycode == KEY_DOWN:
			_roll(_selected, -1)
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _on_dial_input(event: InputEvent, index: int) -> void:
	if _busy or not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_roll(index, 1)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_roll(index, -1)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		_select(index)


func _roll(index: int, step: int) -> void:
	if _busy:
		return
	_select(index)
	_set_value(index, wrapi(_values[index] - 1 + step, 0, 6) + 1)


func _set_value(index: int, face: int) -> void:
	_values[index] = clampi(face, 1, 6)
	LockPanelBase.set_die(_dial_dice[index], _values[index])
	_play_sound("button-click")
	var die: Control = _dial_dice[index]
	die.pivot_offset = die.size * 0.5
	die.scale = Vector2(1.0, 0.8)
	create_tween().tween_property(die, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _select(index: int) -> void:
	_selected = index
	_refresh()


# ------------------------------------------------------------------------------
# Result
# ------------------------------------------------------------------------------
func entered_code() -> Array[int]:
	return _values.duplicate()


func _submit() -> void:
	if _busy:
		return
	var feedback: Array[int] = DicePuzzleMath.mastermind_feedback(code, _values)
	for i: int in feedback.size():
		_set_rune(i, feedback[i])
	_add_history(_values, feedback)
	if DicePuzzleMath.mastermind_solved(feedback):
		_on_right()
	else:
		_on_wrong(feedback)


func _add_history(values: Array[int], feedback: Array[int]) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for i: int in values.size():
		var mini_die := DiceFaceView.new()
		mini_die.custom_minimum_size = Vector2(36.0, 36.0)
		mini_die.look = DiceFaceView.Look.RUNE
		mini_die.face = values[i]
		mini_die.highlight = feedback_color(feedback[i])
		row.add_child(mini_die)
	var counts: Dictionary = DicePuzzleMath.mastermind_counts(feedback)
	var summary := Label.new()
	summary.text = "  %d green  %d amber" % [int(counts["green"]), int(counts["amber"])]
	ShardsMenuStyle.style_body(summary, 13, true)
	row.add_child(summary)
	_history.add_child(row)
	_history.move_child(row, 0)
	while _history.get_child_count() > HISTORY_ROWS:
		var last: Node = _history.get_child(_history.get_child_count() - 1)
		_history.remove_child(last)
		last.queue_free()


func _on_wrong(feedback: Array[int]) -> void:
	_busy = true
	_attempts += 1
	_play_sound("button-close")
	failed.emit()
	var counts: Dictionary = DicePuzzleMath.mastermind_counts(feedback)
	_set_status("%d rune(s) burn green, %d glow amber." % [int(counts["green"]), int(counts["amber"])], COLOR_AMBER)
	await _shake()
	if max_attempts > 0 and _attempts >= max_attempts:
		_set_status("The runes go dark. The lock resets itself.", COLOR_WRONG)
		await _wait(1.4)
		close()
		return
	await _wait(0.3)
	_busy = false
	_refresh()
	_select(0)


func _on_right() -> void:
	_busy = true
	_play_sound("button-confirm")
	_set_status("Every rune burns green. The lock gives way!", COLOR_RIGHT)
	var tween: Tween = create_tween().set_parallel(true)
	for die: Control in _dial_dice:
		die.pivot_offset = die.size * 0.5
		tween.tween_property(die, "scale", Vector2(1.12, 1.12), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(1.0)
	solved.emit()
	close()
