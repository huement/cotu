# res://puzzles/DiceLockPuzzle.gd
class_name DiceLockPuzzle
extends DoorLockPuzzle
## Shared roll settings + panel wiring for the dice riddles. The riddle rules themselves live in
## DicePuzzleMath; the UI is DicePuzzlePanel. A subclass only says which numbers the player
## enters (_field_labels / _answers_for), how the dice look, and its clue kind / hints.
##
## The lock's roll is deterministic so plaques / notes (get_clue_data) always match it:
##   fixed_roll set  -> exactly those faces (dice_count is ignored)
##   fixed_roll empty -> DicePuzzleMath.roll(dice_count, roll_seed)

## Puzzle dice meshes (the old d6.glb rune die stays for level-up / DiceRollPopup only).
enum DiceModel { D666, ACO }

@export_group("Dice")
@export_range(1, 8) var dice_count: int = 5
## Author an exact roll, e.g. [3, 5, 2, 1, 6]. Empty = rolled from roll_seed.
@export var fixed_roll: Array[int] = []
@export var roll_seed: int = 1
## Practice rolls the player may take (random dice, answer revealed after guessing). 0 = off.
@export_range(0, 20) var practice_rolls: int = 3
## Show the game's 3D d6 (Scripts/UI/Dice/DiceRoll3D, rolled to the forced faces).
## Off = flat procedural dice (DiceFaceView). Two-face cube views always use DiceFaceView.
@export var use_3d_dice: bool = true
## D666 (default): classic pip die, opposite faces sum to 7. ACO: tally-bar glyph die -
## same values / 7-rule but much harder to read at a glance (use it for hard-mode doors).
@export var dice_model: DiceModel = DiceModel.D666


## DiceRoll3D model id for a puzzle DiceModel.
static func roll_model(m: DiceModel) -> DiceRoll3D.DieModel:
	return DiceRoll3D.DieModel.ACO if m == DiceModel.ACO else DiceRoll3D.DieModel.D666


## The lock's dice (top faces).
func get_dice() -> Array[int]:
	if not fixed_roll.is_empty():
		return DicePuzzleMath.sanitize(fixed_roll)
	return DicePuzzleMath.roll(dice_count, roll_seed)


## Front faces for cube-view puzzles. Empty = flat dice.
func get_fronts() -> Array[int]:
	return []


## The values the player must enter, in counter order.
func get_answers() -> Array[int]:
	return _answers_for(get_dice(), get_fronts())


func get_solution() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for value: int in get_answers():
		parts.append(str(value))
	return ",".join(parts)


func check_answer(answer: String) -> bool:
	return answer.replace(" ", "") == get_solution()


# ------------------------------------------------------------------------------
# Subclass hooks
# ------------------------------------------------------------------------------
func _answers_for(_dice: Array[int], _fronts: Array[int]) -> Array[int]:
	return [0]


func _field_labels() -> Array[String]:
	return ["ANSWER"]


func _dice_look() -> DiceFaceView.Look:
	return DiceFaceView.Look.CLASSIC


func _idle_text() -> String:
	return "Type or roll the answer, then press UNLOCK"


## Fronts for a random practice roll (cube-view puzzles override).
func _practice_fronts(_rng: RandomNumberGenerator, _tops: Array[int]) -> Array[int]:
	return []


# ------------------------------------------------------------------------------
# Panel
# ------------------------------------------------------------------------------
func _open_panel() -> Node:
	var spec := DicePuzzlePanel.Spec.new()
	spec.title = title
	spec.hint = hint
	spec.dice = get_dice()
	spec.fronts = get_fronts()
	spec.look = _dice_look()
	spec.field_labels = _field_labels()
	spec.answers = get_answers()
	spec.idle_text = _idle_text()
	spec.practice_count = practice_rolls
	spec.practice_roller = _practice_roll
	spec.use_3d_dice = use_3d_dice
	spec.dice_model = roll_model(dice_model)
	return DicePuzzlePanel.open(get_tree(), spec)


func _practice_roll(rng: RandomNumberGenerator) -> Dictionary:
	var dice: Array[int] = DicePuzzleMath.roll_with(rng, get_dice().size())
	var fronts: Array[int] = _practice_fronts(rng, dice)
	return {"dice": dice, "fronts": fronts, "answers": _answers_for(dice, fronts)}


## Shared dice facts; subclasses add their own keys.
func _dice_facts() -> Dictionary:
	var answers: Array[int] = get_answers()
	return {
		"dice": get_dice(),
		"answer": answers[answers.size() - 1] if not answers.is_empty() else 0,
		"answers": answers,
		"dice_count": get_dice().size(),
	}


func _clue_facts() -> Dictionary:
	return _dice_facts()
