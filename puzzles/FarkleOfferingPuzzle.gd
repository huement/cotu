# res://puzzles/FarkleOfferingPuzzle.gd
class_name FarkleOfferingPuzzle
extends DoorLockPuzzle
## Farkle Threshold Offering: roll 5-6 dice with limited re-rolls and offer scoring combinations
## to charge the runic tumblers (one per entry in required_combos) before the throws run out.
## UI: FarklePanel. Scoring: DicePuzzleMath.farkle_score (single 1 = 100, single 5 = 50,
## three of a kind = face x 100 / 1000 for 1s, doubling per extra die, straight / three pairs 1500).
##
## required_combos entries: &"any", &"single" (a 1 or a 5), &"single_one", &"single_five",
## &"three_of_a_kind" (also accepts 4/5/6 of a kind), &"four_of_a_kind", &"five_of_a_kind",
## &"six_of_a_kind", &"straight", &"three_pairs". An offering charges the first uncharged
## tumbler it satisfies (in order). Running out of throws = failure penalty + fresh attempt.
##
## There is no fixed answer; get_solution() lists the tumbler requirements ("single+single+three_of_a_kind").

@export_group("Farkle")
@export_range(5, 6) var dice_count: int = 6
## Re-rolls after the free first throw.
@export_range(0, 20) var rerolls: int = 5
@export var required_combos: Array[StringName] = [&"single", &"single", &"three_of_a_kind"]
@export var allow_three_pairs: bool = true
## 0 = fresh random dice every attempt. Anything else = the same throw sequence each time
## the panel opens (handy for tutorials / testing).
@export var roll_seed: int = 0
@export var use_3d_dice: bool = true
## Dice mesh: D666 (default) or ACO (hard mode glyphs).
@export var dice_model: DiceLockPuzzle.DiceModel = DiceLockPuzzle.DiceModel.D666


func _init() -> void:
	title = "THRESHOLD OFFERING"
	penalty_percent = 10


func get_solution() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for req: StringName in required_combos:
		parts.append(String(req))
	return "+".join(parts)


func check_answer(answer: String) -> bool:
	return answer.strip_edges() == get_solution()


func _make_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if roll_seed != 0:
		rng.seed = roll_seed
	else:
		rng.randomize()
	return rng


func _open_panel() -> Node:
	if required_combos.is_empty():
		push_warning("FarkleOfferingPuzzle '%s': no required_combos." % puzzle_id)
		return null
	return FarklePanel.open(get_tree(), title, hint, dice_count, rerolls, required_combos, _make_rng(), allow_three_pairs, use_3d_dice, DiceLockPuzzle.roll_model(dice_model))


func _clue_kind() -> StringName:
	return &"farkle_offering"


func _clue_facts() -> Dictionary:
	return {
		"rerolls": rerolls,
		"tumblers": required_combos.size(),
		"required_combos": required_combos.duplicate(),
		"dice_count": dice_count,
		"allow_three_pairs": allow_three_pairs,
		"scoring": {"single_one": 100, "single_five": 50, "three_of_a_kind": "face x 100 (1s = 1000)", "straight": DicePuzzleMath.STRAIGHT_POINTS, "three_pairs": DicePuzzleMath.THREE_PAIRS_POINTS},
	}


func _default_clue_hints() -> Array[String]:
	var labels: PackedStringArray = PackedStringArray()
	for req: StringName in required_combos:
		labels.append(DicePuzzleMath.farkle_requirement_label(req).to_lower())
	return [
		"The threshold hungers. Only scoring dice will feed it.",
		"Ones and fives always score; triples score more.",
		"You have %d throws after the first." % rerolls,
		"The %d tumblers want: %s." % [required_combos.size(), ", ".join(labels)],
	]
