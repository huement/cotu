# res://puzzles/DicePuzzleMath.gd
class_name DicePuzzleMath
extends RefCounted
## Pure maths for the dice lock puzzles. No scene tree, no autoloads (tested in tests/puzzles/).
##
## Faces are ints 1..6 on a standard die: opposite faces always add up to 7.
## Only the odd faces (1, 3, 5) have a centre pip.
##
## - Petals Around the Rose: the centre pip is the "rose", the pips around it are "petals".
##   Answer = sum over dice of (face - 1) for odd faces  (1 -> 0, 3 -> 2, 5 -> 4, evens -> 0).
## - Polar Bears Around the Ice Hole: same pips, re-dressed. Ice holes = dice with a centre pip
##   (odd faces), polar bears = the pips around a hole = sum of (face - 1) for odd faces.
## - Opposite-Face Sum (7-rule): the hidden face opposite a visible face is 7 - face.

const MIN_FACE: int = 1
const MAX_FACE: int = 6
const OPPOSITE_TOTAL: int = 7


static func is_valid_face(face: int) -> bool:
	return face >= MIN_FACE and face <= MAX_FACE


static func has_center_pip(face: int) -> bool:
	return is_valid_face(face) and face % 2 == 1


## Petals around the rose for one die (0 for even faces and 1).
static func petals_for_face(face: int) -> int:
	return face - 1 if has_center_pip(face) else 0


static func petals_around_rose(dice: Array[int]) -> int:
	var total: int = 0
	for face: int in dice:
		total += petals_for_face(face)
	return total


## Ice holes = number of dice showing a centre pip.
static func ice_holes(dice: Array[int]) -> int:
	var holes: int = 0
	for face: int in dice:
		if has_center_pip(face):
			holes += 1
	return holes


## Polar bears = pips sitting around an ice hole (same total as petals around the rose).
static func polar_bears(dice: Array[int]) -> int:
	return petals_around_rose(dice)


## The face on the opposite side of [param face] (7-rule). 0 for an invalid face.
static func opposite_face(face: int) -> int:
	return OPPOSITE_TOTAL - face if is_valid_face(face) else 0


## Sum of the hidden faces opposite [param visible_faces].
static func opposite_sum(visible_faces: Array[int]) -> int:
	var total: int = 0
	for face: int in visible_faces:
		total += opposite_face(face)
	return total


## True when [param a] and [param b] can be two touching faces of one die
## (different, and not opposite each other).
static func are_adjacent_faces(a: int, b: int) -> bool:
	return is_valid_face(a) and is_valid_face(b) and a != b and a + b != OPPOSITE_TOTAL


## The four faces that can sit next to [param face].
static func adjacent_faces(face: int) -> Array[int]:
	var result: Array[int] = []
	for f: int in range(MIN_FACE, MAX_FACE + 1):
		if are_adjacent_faces(face, f):
			result.append(f)
	return result


## Deterministic roll: the same [param roll_seed] and [param count] always give the same faces.
static func roll(count: int, roll_seed: int) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	return roll_with(rng, count)


static func roll_with(rng: RandomNumberGenerator, count: int) -> Array[int]:
	var faces: Array[int] = []
	for i: int in maxi(count, 0):
		faces.append(rng.randi_range(MIN_FACE, MAX_FACE))
	return faces


## Front faces (towards the viewer) for dice whose tops are [param tops]; each one is a
## valid neighbour of its top. Deterministic for a given [param roll_seed].
static func roll_fronts(tops: Array[int], roll_seed: int) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	return roll_fronts_with(rng, tops)


static func roll_fronts_with(rng: RandomNumberGenerator, tops: Array[int]) -> Array[int]:
	var fronts: Array[int] = []
	for top: int in tops:
		var options: Array[int] = adjacent_faces(top)
		fronts.append(options[rng.randi_range(0, options.size() - 1)] if not options.is_empty() else MIN_FACE)
	return fronts


## Clamps every face into 1..6 (designer typos in a fixed roll).
static func sanitize(dice: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for face: int in dice:
		result.append(clampi(face, MIN_FACE, MAX_FACE))
	return result


## Pip centres for [param face] in a -1..1 square (0,0 = centre). Used by DiceFaceView.
static func pip_positions(face: int) -> Array[Vector2]:
	var tl := Vector2(-1.0, -1.0)
	var tr := Vector2(1.0, -1.0)
	var ml := Vector2(-1.0, 0.0)
	var mr := Vector2(1.0, 0.0)
	var bl := Vector2(-1.0, 1.0)
	var br := Vector2(1.0, 1.0)
	var c := Vector2.ZERO
	match face:
		1:
			return [c]
		2:
			return [tr, bl]
		3:
			return [tr, c, bl]
		4:
			return [tl, tr, bl, br]
		5:
			return [tl, tr, c, bl, br]
		6:
			return [tl, tr, ml, mr, bl, br]
	return []


## Parses a typed answer ("12", " 7 ") to an int, or -1 when it is not a plain number.
static func parse_answer(text: String) -> int:
	var t: String = text.strip_edges()
	return t.to_int() if t.is_valid_int() and t.to_int() >= 0 else -1


# ==============================================================================
# DICE MASTERMIND
# ==============================================================================
const MM_DIM: int = 0   ## face not (or no longer) in the code
const MM_AMBER: int = 1 ## right face, wrong slot
const MM_GREEN: int = 2 ## right face, right slot


## Standard Mastermind scoring with duplicates: greens first, then each remaining guess face
## turns amber only while the code still has an unmatched copy of that face (left to right).
## Returns MM_DIM / MM_AMBER / MM_GREEN per slot (size = guess size).
static func mastermind_feedback(code: Array[int], guess: Array[int]) -> Array[int]:
	var result: Array[int] = []
	var unmatched: Dictionary = {} # face -> code copies not yet matched
	for i: int in guess.size():
		result.append(MM_GREEN if i < code.size() and guess[i] == code[i] else MM_DIM)
	for i: int in code.size():
		if i >= guess.size() or guess[i] != code[i]:
			unmatched[code[i]] = int(unmatched.get(code[i], 0)) + 1
	for i: int in guess.size():
		if result[i] == MM_GREEN:
			continue
		var left: int = int(unmatched.get(guess[i], 0))
		if left > 0:
			result[i] = MM_AMBER
			unmatched[guess[i]] = left - 1
	return result


## {"green": int, "amber": int} totals for a feedback array.
static func mastermind_counts(feedback: Array[int]) -> Dictionary:
	return {"green": feedback.count(MM_GREEN), "amber": feedback.count(MM_AMBER)}


static func mastermind_solved(feedback: Array[int]) -> bool:
	return not feedback.is_empty() and feedback.count(MM_GREEN) == feedback.size()


# ==============================================================================
# FARKLE
# ==============================================================================
## Scoring (standard Farkle, so clue text can match):
##   single 1 = 100, single 5 = 50
##   three of a kind = face x 100 (three 1s = 1000); each extra die doubles it (4 = x2, 5 = x4, 6 = x8)
##   straight 1-6 = 1500, three pairs = 1500 (six-dice combos; three pairs can be switched off)
const COMBO_SINGLE_ONE: StringName = &"single_one"
const COMBO_SINGLE_FIVE: StringName = &"single_five"
const COMBO_THREE: StringName = &"three_of_a_kind"
const COMBO_FOUR: StringName = &"four_of_a_kind"
const COMBO_FIVE: StringName = &"five_of_a_kind"
const COMBO_SIX: StringName = &"six_of_a_kind"
const COMBO_STRAIGHT: StringName = &"straight"
const COMBO_THREE_PAIRS: StringName = &"three_pairs"
## Tumbler requirement keywords (besides the exact combo names above).
const REQ_ANY: StringName = &"any"       ## any valid scoring set
const REQ_SINGLE: StringName = &"single" ## contains a single 1 or 5
const STRAIGHT_POINTS: int = 1500
const THREE_PAIRS_POINTS: int = 1500


static func face_counts(dice: Array[int]) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0, 0]
	for face: int in dice:
		if is_valid_face(face):
			counts[face] += 1
	return counts


## Scores a set of dice the player wants to lock. Valid only when EVERY die in it scores
## (Farkle rule). Returns {"valid": bool, "score": int, "combos": Array[StringName]}.
static func farkle_score(dice: Array[int], allow_three_pairs: bool = true) -> Dictionary:
	var combos: Array[StringName] = []
	if dice.is_empty():
		return {"valid": false, "score": 0, "combos": combos}
	for face: int in dice:
		if not is_valid_face(face):
			return {"valid": false, "score": 0, "combos": combos}
	var counts: Array[int] = face_counts(dice)
	if dice.size() == 6:
		var straight: bool = true
		var pairs: int = 0
		for f: int in range(1, 7):
			straight = straight and counts[f] == 1
			if counts[f] == 2:
				pairs += 1
		if straight:
			combos.append(COMBO_STRAIGHT)
			return {"valid": true, "score": STRAIGHT_POINTS, "combos": combos}
		if allow_three_pairs and pairs == 3:
			combos.append(COMBO_THREE_PAIRS)
			return {"valid": true, "score": THREE_PAIRS_POINTS, "combos": combos}
	var kind_names: Array[StringName] = [COMBO_THREE, COMBO_FOUR, COMBO_FIVE, COMBO_SIX]
	var score: int = 0
	for f: int in range(1, 7):
		var c: int = counts[f]
		if c >= 3:
			var base: int = 1000 if f == 1 else f * 100
			score += base * (1 << (c - 3))
			combos.append(kind_names[c - 3])
		elif c > 0:
			if f == 1:
				score += 100 * c
			elif f == 5:
				score += 50 * c
			else:
				return {"valid": false, "score": 0, "combos": [] as Array[StringName]}
			for i: int in c:
				combos.append(COMBO_SINGLE_ONE if f == 1 else COMBO_SINGLE_FIVE)
	return {"valid": true, "score": score, "combos": combos}


## True when a roll has at least one scoring die (otherwise it is a "farkle").
static func farkle_has_score(dice: Array[int], allow_three_pairs: bool = true) -> bool:
	var counts: Array[int] = face_counts(dice)
	if counts[1] > 0 or counts[5] > 0:
		return true
	for f: int in range(1, 7):
		if counts[f] >= 3:
			return true
	return dice.size() == 6 and bool(farkle_score(dice, allow_three_pairs)["valid"])


## Does a scored set (from farkle_score) meet a tumbler requirement?
## REQ_ANY, REQ_SINGLE, or a combo name; "three_of_a_kind" also accepts four/five/six of a kind.
static func farkle_meets(scored: Dictionary, requirement: StringName) -> bool:
	if not bool(scored.get("valid", false)):
		return false
	var combos: Array = scored.get("combos", []) as Array
	match requirement:
		REQ_ANY:
			return true
		REQ_SINGLE:
			return combos.has(COMBO_SINGLE_ONE) or combos.has(COMBO_SINGLE_FIVE)
		COMBO_THREE:
			return combos.has(COMBO_THREE) or combos.has(COMBO_FOUR) or combos.has(COMBO_FIVE) or combos.has(COMBO_SIX)
	return combos.has(requirement)


## Index of the first uncharged tumbler that the scored set can charge, or -1.
static func farkle_pick_tumbler(scored: Dictionary, requirements: Array[StringName], charged: Array[bool]) -> int:
	for i: int in requirements.size():
		var done: bool = i < charged.size() and charged[i]
		if not done and farkle_meets(scored, requirements[i]):
			return i
	return -1


## Can ANY subset of [param dice] charge one of the uncharged tumblers? (brute force, <= 64 sets)
static func farkle_can_charge(dice: Array[int], requirements: Array[StringName], charged: Array[bool], allow_three_pairs: bool = true) -> bool:
	var n: int = dice.size()
	for mask: int in range(1, 1 << n):
		var subset: Array[int] = []
		for i: int in n:
			if mask & (1 << i):
				subset.append(dice[i])
		var scored: Dictionary = farkle_score(subset, allow_three_pairs)
		if bool(scored["valid"]) and farkle_pick_tumbler(scored, requirements, charged) >= 0:
			return true
	return false


## Human label for a tumbler requirement ("THREE OF A KIND", "SINGLE 1 OR 5", ...).
static func farkle_requirement_label(requirement: StringName) -> String:
	match requirement:
		REQ_ANY:
			return "ANY SCORE"
		REQ_SINGLE:
			return "SINGLE 1 OR 5"
		COMBO_SINGLE_ONE:
			return "A SINGLE 1"
		COMBO_SINGLE_FIVE:
			return "A SINGLE 5"
		COMBO_THREE:
			return "THREE OF A KIND"
		COMBO_STRAIGHT:
			return "STRAIGHT 1-6"
		COMBO_THREE_PAIRS:
			return "THREE PAIRS"
	return String(requirement).replace("_", " ").to_upper()
