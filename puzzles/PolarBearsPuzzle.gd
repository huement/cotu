# res://puzzles/PolarBearsPuzzle.gd
class_name PolarBearsPuzzle
extends DiceLockPuzzle
## "Polar Bears Around the Ice Hole" - the petals riddle dressed in snow.
## Ice holes = dice with a centre pip (odd faces). Polar bears = pips around a hole
## = sum of (face - 1) over odd faces.
##
## What the player enters (answer_mode):
##   BEARS_ONLY (default): one counter, BEARS. Solution text "8".
##   HOLES_AND_BEARS: two counters, HOLES then BEARS. Solution text "holes,bears", e.g. "4,8".

enum AnswerMode { BEARS_ONLY, HOLES_AND_BEARS }

@export var answer_mode: AnswerMode = AnswerMode.BEARS_ONLY


func _answers_for(dice: Array[int], _fronts: Array[int]) -> Array[int]:
	if answer_mode == AnswerMode.BEARS_ONLY:
		return [DicePuzzleMath.polar_bears(dice)]
	return [DicePuzzleMath.ice_holes(dice), DicePuzzleMath.polar_bears(dice)]


func _field_labels() -> Array[String]:
	if answer_mode == AnswerMode.BEARS_ONLY:
		return ["BEARS"]
	return ["HOLES", "BEARS"]


func _dice_look() -> DiceFaceView.Look:
	return DiceFaceView.Look.ICE


func _idle_text() -> String:
	if answer_mode == AnswerMode.BEARS_ONLY:
		return "How many polar bears sit around the ice holes?"
	return "How many ice holes? How many polar bears around them?"


func _clue_kind() -> StringName:
	return &"polar_bears"


func _clue_facts() -> Dictionary:
	var facts: Dictionary = _dice_facts()
	var dice: Array[int] = get_dice()
	facts["holes"] = DicePuzzleMath.ice_holes(dice)
	facts["bears"] = DicePuzzleMath.polar_bears(dice)
	facts["answer_mode"] = &"bears_only" if answer_mode == AnswerMode.BEARS_ONLY else &"holes_and_bears"
	return facts


func _default_clue_hints() -> Array[String]:
	var dice: Array[int] = get_dice()
	var hints: Array[String] = [
		"Bears only gather where the ice is broken.",
		"An ice hole is the pip in the very middle of a die.",
		"Count the bears around each hole: a three hides two, a five hides four.",
	]
	if answer_mode == AnswerMode.BEARS_ONLY:
		hints.append("%d bears wait by the water." % DicePuzzleMath.polar_bears(dice))
	else:
		hints.append("%d holes, %d bears." % [DicePuzzleMath.ice_holes(dice), DicePuzzleMath.polar_bears(dice)])
	return hints
