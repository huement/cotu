# res://puzzles/OppositeSumPuzzle.gd
class_name OppositeSumPuzzle
extends DiceLockPuzzle
## Opposite-Face Sum (the 7-rule): opposite faces of a die always add up to 7.
##   variant BOTTOM (default): 3-4 dice seen from above (the game's 3D d6, DiceRoll3D);
##     answer = sum of the hidden bottom faces = sum(7 - top).
##   variant AWAY: dice drawn as little cubes (DiceFaceView) showing top + front faces;
##     answer = sum of the faces facing away from you = sum(7 - front).
## The puzzle dice (d666 / dice_aco, see DiceLockPuzzle.dice_model) are measured to follow the
## 7-rule physically (puzzles/preview/axes_*.png), so the hints are literally true. Only the old
## d6.glb rune die (level-up / DiceRollPopup) pairs 1/2, 3/4, 5/6 - puzzles never use it.
## The player enters one number (the sum), or with per_die_entry one hidden face per die
## (solution text then "6,1,4,3"; facts "answer" stays the sum). Default 4 dice (3-4 suits a door).
##
## Front faces: fixed_fronts (one per die, each must touch its top face - not equal, not opposite)
## or rolled from roll_seed. Bad entries are replaced by a valid neighbour (with a warning).

enum Variant { BOTTOM, AWAY }

@export var variant: Variant = Variant.BOTTOM
## Optional authored front faces, one per die. Empty = rolled from roll_seed.
@export var fixed_fronts: Array[int] = []
## True: one counter per die (enter each hidden face). False: one counter for the sum.
@export var per_die_entry: bool = false

## Offset so the front-face roll doesn't mirror the top-face roll for the same seed.
const FRONT_SEED_OFFSET: int = 7919


func _init() -> void:
	dice_count = 4


## Front faces (AWAY variant only; BOTTOM shows tops alone and returns []).
func get_fronts() -> Array[int]:
	if variant == Variant.BOTTOM:
		return []
	var tops: Array[int] = get_dice()
	var rolled: Array[int] = DicePuzzleMath.roll_fronts(tops, roll_seed + FRONT_SEED_OFFSET)
	if fixed_fronts.is_empty():
		return rolled
	var fronts: Array[int] = []
	for i: int in tops.size():
		var f: int = fixed_fronts[i] if i < fixed_fronts.size() else 0
		if not DicePuzzleMath.are_adjacent_faces(tops[i], f):
			if f != 0:
				push_warning("OppositeSumPuzzle '%s': front %d can't touch top %d - using %d." % [puzzle_id, f, tops[i], rolled[i]])
			f = rolled[i]
		fronts.append(f)
	return fronts


func _answers_for(dice: Array[int], fronts: Array[int]) -> Array[int]:
	var shown: Array[int] = fronts if variant == Variant.AWAY else dice
	if not per_die_entry:
		return [DicePuzzleMath.opposite_sum(shown)]
	var hidden: Array[int] = []
	for face: int in shown:
		hidden.append(DicePuzzleMath.opposite_face(face))
	return hidden


func _practice_fronts(rng: RandomNumberGenerator, tops: Array[int]) -> Array[int]:
	if variant == Variant.BOTTOM:
		return []
	return DicePuzzleMath.roll_fronts_with(rng, tops)


func _field_labels() -> Array[String]:
	if not per_die_entry:
		return ["HIDDEN SUM"]
	var labels: Array[String] = []
	for i: int in get_dice().size():
		labels.append("DIE %d" % (i + 1))
	return labels


func _dice_look() -> DiceFaceView.Look:
	return DiceFaceView.Look.RUNE


func _idle_text() -> String:
	if variant == Variant.AWAY:
		return "What do the faces turned away from you add up to?"
	return "What do the faces pressed against the stone add up to?"


func _clue_kind() -> StringName:
	return &"opposite_sum"


func _clue_facts() -> Dictionary:
	var facts: Dictionary = _dice_facts()
	var fronts: Array[int] = get_fronts()
	var shown: Array[int] = fronts if variant == Variant.AWAY else get_dice()
	var hidden: Array[int] = []
	for face: int in shown:
		hidden.append(DicePuzzleMath.opposite_face(face))
	facts["fronts"] = fronts
	facts["hidden"] = hidden
	facts["variant"] = &"away" if variant == Variant.AWAY else &"bottom"
	facts["answer"] = DicePuzzleMath.opposite_sum(shown)
	facts["per_die_entry"] = per_die_entry
	return facts


func _default_clue_hints() -> Array[String]:
	var hidden_side: String = "back" if variant == Variant.AWAY else "bottom"
	return [
		"Every die keeps a secret on its %s." % hidden_side,
		"A die's faces are paired, and every pair is the same.",
		"Opposite faces always make seven.",
		"The hidden faces add up to %d." % DicePuzzleMath.opposite_sum(fronts_or_tops()),
	]


## The faces the riddle is about (tops for BOTTOM, fronts for AWAY).
func fronts_or_tops() -> Array[int]:
	return get_fronts() if variant == Variant.AWAY else get_dice()
