# res://puzzles/ui/FarklePanel.gd
class_name FarklePanel
extends LockPanelBase
## Farkle Threshold Offering: roll 5-6 dice, set aside scoring combinations to charge the runic
## tumblers (each tumbler wants a kind of combo, e.g. SINGLE 1 OR 5 / THREE OF A KIND) before
## the throws run out. Scoring: DicePuzzleMath.farkle_score (every locked die must score).
##
## Flow: the first throw is free. Select dice (click, or keys 1-6), OFFER locks them into the
## first uncharged tumbler they satisfy; REROLL throws the remaining dice (uses a re-roll).
## All dice set aside = "hot dice": all of them come back (free throw).
## No throws left and nothing on the table can charge a tumbler -> the offering fails:
## `failed` (penalty), tumblers drain, throws refill and the dice are thrown again.
##
## Keys: 1-6 toggle die, Enter = offer, R / Space = reroll, Esc = leave.

const DIE_SIDE: float = 112.0

var dice_count: int = 6
var rerolls: int = 6
var requirements: Array[StringName] = []
var allow_three_pairs: bool = true
var use_3d_dice: bool = true
var dice_model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _faces: Array[int] = []
var _selected: Array[bool] = []
var _aside: Array[bool] = []
var _charged: Array[bool] = []
var _throws_left: int = 0
var _die_tiles: Array[PanelContainer] = []
var _die_views: Array[Control] = []
var _tumbler_tiles: Array[PanelContainer] = []
var _throws_label: Label
var _score_label: Label
var _reroll_button: Button
var _offer_button: Button


static func open(tree: SceneTree, p_title: String, p_hint: String, p_dice: int, p_rerolls: int, p_requirements: Array[StringName], p_rng: RandomNumberGenerator, p_three_pairs: bool = true, p_use_3d: bool = true, p_model: DiceRoll3D.DieModel = DiceRoll3D.DieModel.D666) -> FarklePanel:
	var panel := FarklePanel.new()
	panel.dice_count = clampi(p_dice, 1, 6)
	panel.rerolls = maxi(p_rerolls, 0)
	panel.requirements = p_requirements
	panel.rng = p_rng
	panel.allow_three_pairs = p_three_pairs
	panel.use_3d_dice = p_use_3d
	panel.dice_model = p_model
	tree.root.add_child(panel)
	panel._build(p_title, p_hint)
	return panel


func _build(title: String, hint: String) -> void:
	var vbox: VBoxContainer = _build_frame(title, hint)

	var tumblers := HBoxContainer.new()
	tumblers.alignment = BoxContainer.ALIGNMENT_CENTER
	tumblers.add_theme_constant_override("separation", 14)
	vbox.add_child(tumblers)
	for req: StringName in requirements:
		_charged.append(false)
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(190.0, 64.0)
		var label := Label.new()
		label.text = DicePuzzleMath.farkle_requirement_label(req)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ShardsMenuStyle.style_title(label, 14)
		tile.add_child(label)
		tumblers.add_child(tile)
		_tumbler_tiles.append(tile)

	var dice_row := HBoxContainer.new()
	dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dice_row.add_theme_constant_override("separation", 10)
	vbox.add_child(dice_row)
	for i: int in dice_count:
		_faces.append(1)
		_selected.append(false)
		_aside.append(false)
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(DIE_SIDE, DIE_SIDE)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.gui_input.connect(_on_die_input.bind(i))
		var die: Control = LockPanelBase.make_die(1, use_3d_dice, DIE_SIDE - 14.0, DiceFaceView.Look.CLASSIC, dice_model)
		die.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(die)
		dice_row.add_child(tile)
		_die_tiles.append(tile)
		_die_views.append(die)

	var info := HBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 30)
	vbox.add_child(info)
	_throws_label = Label.new()
	ShardsMenuStyle.style_title(_throws_label, 14)
	info.add_child(_throws_label)
	_score_label = Label.new()
	ShardsMenuStyle.style_title(_score_label, 14)
	info.add_child(_score_label)

	vbox.add_child(_make_status())

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vbox.add_child(buttons)
	buttons.add_child(_make_button("LEAVE", ShardsMenuStyle.COLOR_ACCENT, close, 150.0))
	_reroll_button = _make_button("REROLL", COLOR_AMBER, reroll, 170.0)
	buttons.add_child(_reroll_button)
	_offer_button = _make_button("OFFER", COLOR_RIGHT, offer, 190.0)
	buttons.add_child(_offer_button)

	_play_open()
	_start_offering()


# ------------------------------------------------------------------------------
# State
# ------------------------------------------------------------------------------
func _start_offering() -> void:
	for i: int in _charged.size():
		_charged[i] = false
	_throws_left = rerolls
	for i: int in dice_count:
		_aside[i] = false
	_throw(false)
	_set_status("Select scoring dice and OFFER them to a tumbler.")


## Throws every die that is not set aside. [param costs] uses up a re-roll.
func _throw(costs: bool) -> void:
	if costs:
		_throws_left -= 1
	for i: int in dice_count:
		_selected[i] = false
		if not _aside[i]:
			_faces[i] = rng.randi_range(1, 6)
			LockPanelBase.set_die(_die_views[i], _faces[i], true)
	_play_sound("button-click")
	_refresh()
	_check_out_of_throws()


func _active_faces() -> Array[int]:
	var active: Array[int] = []
	for i: int in dice_count:
		if not _aside[i]:
			active.append(_faces[i])
	return active


func _selected_faces() -> Array[int]:
	var picked: Array[int] = []
	for i: int in dice_count:
		if _selected[i] and not _aside[i]:
			picked.append(_faces[i])
	return picked


func _refresh() -> void:
	for i: int in _die_tiles.size():
		var accent: Color = COLOR_RIGHT if _selected[i] else ShardsMenuStyle.COLOR_BORDER
		_die_tiles[i].add_theme_stylebox_override("panel", LockPanelBase.tile_box(accent, _selected[i]))
		_die_tiles[i].modulate = Color(1, 1, 1, 0.22) if _aside[i] else Color.WHITE
	for i: int in _tumbler_tiles.size():
		var lit: bool = _charged[i]
		var box: StyleBoxFlat = LockPanelBase.tile_box(COLOR_RIGHT if lit else COLOR_DIM, lit)
		if lit:
			box.bg_color = Color(COLOR_RIGHT, 0.22)
		_tumbler_tiles[i].add_theme_stylebox_override("panel", box)
	_throws_label.text = "RE-ROLLS LEFT: %d" % _throws_left
	_throws_label.add_theme_color_override("font_color", COLOR_WRONG if _throws_left == 0 else ShardsMenuStyle.COLOR_ACCENT)
	var scored: Dictionary = DicePuzzleMath.farkle_score(_selected_faces(), allow_three_pairs)
	_score_label.text = "SELECTION: %d" % int(scored["score"]) if bool(scored["valid"]) else "SELECTION: -"
	_score_label.add_theme_color_override("font_color", COLOR_RIGHT if bool(scored["valid"]) else ShardsMenuStyle.COLOR_MUTED)
	_reroll_button.disabled = _throws_left <= 0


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
		if digit >= 1 and digit <= dice_count:
			toggle(digit - 1)
		elif key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			offer()
		elif key.keycode == KEY_R or key.keycode == KEY_SPACE:
			reroll()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _on_die_input(event: InputEvent, index: int) -> void:
	if _busy or not (event is InputEventMouseButton) or not event.pressed:
		return
	if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		toggle(index)


func toggle(index: int) -> void:
	if _busy or _aside[index]:
		return
	_selected[index] = not _selected[index]
	_play_sound("button-click")
	_refresh()


# ------------------------------------------------------------------------------
# Actions
# ------------------------------------------------------------------------------
func reroll() -> void:
	if _busy or _throws_left <= 0:
		return
	_set_status("The dice tumble...")
	_throw(true)


func offer() -> void:
	if _busy:
		return
	var picked: Array[int] = _selected_faces()
	if picked.is_empty():
		_set_status("Select dice to offer first.", COLOR_AMBER)
		return
	var scored: Dictionary = DicePuzzleMath.farkle_score(picked, allow_three_pairs)
	if not bool(scored["valid"]):
		_set_status("Every offered die must score.", COLOR_AMBER)
		_play_sound("button-close")
		return
	var tumbler: int = DicePuzzleMath.farkle_pick_tumbler(scored, requirements, _charged)
	if tumbler < 0:
		_set_status("No tumbler answers to that offering.", COLOR_AMBER)
		_play_sound("button-close")
		return
	_charged[tumbler] = true
	for i: int in dice_count:
		if _selected[i]:
			_aside[i] = true
			_selected[i] = false
	_play_sound("button-confirm")
	if not _charged.has(false):
		_on_right()
		return
	_set_status("A tumbler drinks the offering and glows.", COLOR_RIGHT)
	if not _aside.has(false):
		# Hot dice: everything comes back, free throw.
		for i: int in dice_count:
			_aside[i] = false
		_throw(false)
		_set_status("Hot dice! All dice return to your hand.", COLOR_RIGHT)
		return
	_refresh()
	_check_out_of_throws()


func _check_out_of_throws() -> void:
	if _busy or _throws_left > 0 or not _charged.has(false):
		return
	if DicePuzzleMath.farkle_can_charge(_active_faces(), requirements, _charged, allow_three_pairs):
		return
	_on_failed()


func _on_failed() -> void:
	_busy = true
	_play_sound("button-close")
	failed.emit()
	_set_status("Out of throws. The tumblers drain and fall silent...", COLOR_WRONG)
	await _shake()
	await _wait(1.6)
	_busy = false
	_start_offering()


func _on_right() -> void:
	_busy = true
	_refresh()
	_set_status("All tumblers blaze. The threshold accepts your offering!", COLOR_RIGHT)
	await _wait(1.2)
	solved.emit()
	close()
