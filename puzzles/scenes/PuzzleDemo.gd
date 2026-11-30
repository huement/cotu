# res://puzzles/scenes/PuzzleDemo.gd
extends Control
## Test bench for the door lock puzzles: one button per puzzle opens its panel, the right-hand
## box prints get_clue_data() and puzzle_solved events. Run res://puzzles/scenes/PuzzleDemo.tscn
## (F6). Not used by the game.

const PUZZLE_SCENES: Array[PackedScene] = [
	preload("res://puzzles/scenes/PinLockPuzzle.tscn"),
	preload("res://puzzles/scenes/PetalsRosePuzzle.tscn"),
	preload("res://puzzles/scenes/PolarBearsPuzzle.tscn"),
	preload("res://puzzles/scenes/OppositeSumPuzzle.tscn"),
	preload("res://puzzles/scenes/DiceMastermindPuzzle.tscn"),
	preload("res://puzzles/scenes/FarkleOfferingPuzzle.tscn"),
]

var _puzzles: Array[DoorLockPuzzle] = []
var _log: RichTextLabel
var _buttons: VBoxContainer


func _ready() -> void:
	var holder := Node3D.new()
	holder.name = "Puzzles"
	add_child(holder)
	for scene: PackedScene in PUZZLE_SCENES:
		var puzzle := scene.instantiate() as DoorLockPuzzle
		holder.add_child(puzzle)
		_puzzles.append(puzzle)
	_add_variant(holder, _make_polar_holes_and_bears())
	_add_variant(holder, _make_opposite_away())
	_add_variant(holder, _make_random_petals())
	_build_ui()
	for puzzle: DoorLockPuzzle in _puzzles:
		puzzle.puzzle_solved.connect(_on_puzzle_solved)
		puzzle.penalty_applied.connect(_on_penalty_applied)


func _add_variant(holder: Node3D, puzzle: DoorLockPuzzle) -> void:
	holder.add_child(puzzle)
	_puzzles.append(puzzle)


func _make_polar_holes_and_bears() -> DoorLockPuzzle:
	var p := PolarBearsPuzzle.new()
	p.object_id = "demo_polar_holes_bears"
	p.title = "FROZEN DOOR (HOLES + BEARS)"
	p.hint = "Polar bears around the ice hole. Count the holes, then the bears."
	p.answer_mode = PolarBearsPuzzle.AnswerMode.HOLES_AND_BEARS
	p.roll_seed = 42
	return p


func _make_opposite_away() -> DoorLockPuzzle:
	var p := OppositeSumPuzzle.new()
	p.object_id = "demo_opposite_away"
	p.title = "SEVENFOLD SEAL (AWAY)"
	p.hint = "Sum the faces turned away from you."
	p.variant = OppositeSumPuzzle.Variant.AWAY
	p.dice_count = 3
	p.roll_seed = 7
	return p


func _make_random_petals() -> DoorLockPuzzle:
	var p := PetalsRosePuzzle.new()
	p.object_id = "demo_petals_seeded"
	p.title = "ROSE DOOR (HARD: ACO DICE)"
	p.dice_model = DiceLockPuzzle.DiceModel.ACO
	p.hint = "Petals around the rose."
	p.dice_count = 6
	p.roll_seed = 99
	p.practice_rolls = 10
	return p


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.025, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	margin.add_child(row)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 8)
	_buttons.custom_minimum_size = Vector2(360.0, 0.0)
	row.add_child(_buttons)

	var heading := Label.new()
	heading.text = "DOOR LOCK PUZZLES"
	ShardsMenuStyle.style_title(heading, 24)
	_buttons.add_child(heading)

	for puzzle: DoorLockPuzzle in _puzzles:
		var open_button := ShardsMenuStyle.make_row_button(puzzle.title)
		open_button.pressed.connect(_open.bind(puzzle))
		_buttons.add_child(open_button)

	var reset := ShardsMenuStyle.make_row_button("RESET ALL", null, ShardsMenuStyle.COLOR_DANGER)
	reset.pressed.connect(_reset_all)
	_buttons.add_child(reset)

	_log = RichTextLabel.new()
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.selection_enabled = true
	ShardsMenuStyle.style_body(_log, 13)
	row.add_child(_log)
	_log.append_text("Click a puzzle to open it. Its clue data is printed here.\n")


func _open(puzzle: DoorLockPuzzle) -> void:
	_log.append_text("\n[b]%s[/b]\n%s\n" % [puzzle.title, JSON.stringify(puzzle.get_clue_data(), "  ")])
	puzzle.interact(null)


func _on_puzzle_solved(puzzle_id: String) -> void:
	_log.append_text("\n[color=#5f8]puzzle_solved(\"%s\")[/color]\n" % puzzle_id)


func _on_penalty_applied(puzzle_id: String, damage_by_slot: Dictionary) -> void:
	_log.append_text("[color=#f66]penalty on %s: %s (slot: damage)[/color]\n" % [puzzle_id, damage_by_slot])


func _reset_all() -> void:
	for puzzle: DoorLockPuzzle in _puzzles:
		puzzle.reset_puzzle()
	_log.append_text("\nAll puzzles reset.\n")
