# res://puzzles/PetalsRosePuzzle.gd
class_name PetalsRosePuzzle
extends DiceLockPuzzle
## "Petals Around the Rose". The name is the only hint: the centre pip is the rose, the pips
## around it are petals. Answer = sum of (face - 1) over odd faces (1 -> 0, 3 -> 2, 5 -> 4,
## 2/4/6 -> 0). The player enters one number. Practice rolls reveal the answer after a guess,
## like the classic table game.


func _answers_for(dice: Array[int], _fronts: Array[int]) -> Array[int]:
	return [DicePuzzleMath.petals_around_rose(dice)]


func _field_labels() -> Array[String]:
	return ["PETALS"]


func _idle_text() -> String:
	return "How many petals around the rose?"


func _clue_kind() -> StringName:
	return &"petals_rose"


func _clue_facts() -> Dictionary:
	var facts: Dictionary = _dice_facts()
	var per_die: Array[int] = []
	for face: int in get_dice():
		per_die.append(DicePuzzleMath.petals_for_face(face))
	facts["petals_per_die"] = per_die
	return facts


func _default_clue_hints() -> Array[String]:
	return [
		"The name of the game is the name of the game.",
		"Only a die with a pip in its heart grows a rose.",
		"Count only the petals that circle a rose: a three has two, a five has four.",
		"These dice hold %d petals." % get_answers()[0],
	]
