# res://puzzles/DiceMastermindPuzzle.gd
class_name DiceMastermindPuzzle
extends DoorLockPuzzle
## Dice Mastermind: a stone lock with N dice dials (faces 1-6). The player guesses the code;
## after each attempt every rune glows GREEN (right face, right slot), AMBER (right face, wrong
## slot - standard Mastermind counting, duplicates handled) or stays DIM (not in the code).
## Rules: DicePuzzleMath.mastermind_feedback. UI: MastermindPanel.
##
## Code: fixed_code if set, else DicePuzzleMath.roll(code_length, roll_seed) - deterministic so
## clue plaques can quote digits. Every wrong attempt applies the Failure Penalty (default 5%).

@export_group("Mastermind")
## Author the code, e.g. [3, 1, 6, 2]. Empty = rolled from roll_seed.
@export var fixed_code: Array[int] = []
@export_range(2, 6) var code_length: int = 4
@export var roll_seed: int = 1
## Attempts before the lock resets and the panel closes. 0 = unlimited.
@export_range(0, 30) var max_attempts: int = 8
## Dials use the game's 3D d6 (DiceRoll3D). Off = drawn dice.
@export var use_3d_dice: bool = true
## Dial dice mesh: D666 (default) or ACO (hard mode glyphs).
@export var dice_model: DiceLockPuzzle.DiceModel = DiceLockPuzzle.DiceModel.D666


func _init() -> void:
	penalty_percent = 5
	title = "RUNE LOCK"


func get_code() -> Array[int]:
	if not fixed_code.is_empty():
		return DicePuzzleMath.sanitize(fixed_code)
	return DicePuzzleMath.roll(code_length, roll_seed)


func get_solution() -> String:
	var text: String = ""
	for face: int in get_code():
		text += str(face)
	return text


func check_answer(answer: String) -> bool:
	return answer.replace(" ", "").replace("-", "").replace(",", "") == get_solution()


func _open_panel() -> Node:
	return MastermindPanel.open(get_tree(), get_code(), title, hint, max_attempts, use_3d_dice, DiceLockPuzzle.roll_model(dice_model))


func _clue_kind() -> StringName:
	return &"dice_mastermind"


func _clue_facts() -> Dictionary:
	var code: Array[int] = get_code()
	return {"code": code, "code_length": code.size(), "max_attempts": max_attempts}


func _default_clue_hints() -> Array[String]:
	var code: Array[int] = get_code()
	var hints: Array[String] = [
		"Green burns true, amber is lost, darkness is absent.",
		"The first die shows %d." % code[0],
	]
	if code.size() > 1:
		hints.append("The last die shows %d." % code[code.size() - 1])
	hints.append("The runes answer to %s." % "-".join(PackedStringArray(code.map(func(f: int) -> String: return str(f)))))
	return hints
