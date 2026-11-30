# res://puzzles/PinLockPuzzle.gd
class_name PinLockPuzzle
extends DoorLockPuzzle
## Combination lock (digit dials). Opens the existing CodeLockPanel.
## The code's length is the number of dials ("1234" = 4 dials).

@export var code: String = "1234"


func get_solution() -> String:
	return code


func _open_panel() -> Node:
	if code.is_empty():
		push_warning("PinLockPuzzle '%s': empty code." % puzzle_id)
		return null
	return CodeLockPanel.open(get_tree(), code, title, hint)


func _clue_kind() -> StringName:
	return &"pin"


func _clue_facts() -> Dictionary:
	var digits: Array[int] = []
	for ch: String in code:
		digits.append(ch.to_int())
	return {"digits": digits, "length": code.length()}


func _default_clue_hints() -> Array[String]:
	var hints: Array[String] = []
	if code.is_empty():
		return hints
	hints.append("The lock has %d dials." % code.length())
	hints.append("The first dial is set to %s." % code[0])
	if code.length() > 1:
		hints.append("The last dial is set to %s." % code[code.length() - 1])
	var chars: PackedStringArray = PackedStringArray()
	for ch: String in code:
		chars.append(ch)
	hints.append("The code is %s." % "-".join(chars))
	return hints
