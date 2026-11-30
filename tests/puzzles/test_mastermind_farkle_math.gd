# res://tests/puzzles/test_mastermind_farkle_math.gd
extends GutTest

const G: int = DicePuzzleMath.MM_GREEN
const A: int = DicePuzzleMath.MM_AMBER
const D: int = DicePuzzleMath.MM_DIM


func _fb(code: Array[int], guess: Array[int]) -> Array[int]:
	return DicePuzzleMath.mastermind_feedback(code, guess)


# ------------------------------------------------------------------------------
# Mastermind
# ------------------------------------------------------------------------------
func test_mastermind_exact_and_absent() -> void:
	assert_eq(_fb([3, 1, 6, 2], [3, 1, 6, 2]), [G, G, G, G] as Array[int])
	assert_eq(_fb([3, 1, 6, 2], [4, 4, 5, 5]), [D, D, D, D] as Array[int])
	assert_true(DicePuzzleMath.mastermind_solved([G, G, G, G] as Array[int]))
	assert_false(DicePuzzleMath.mastermind_solved([G, G, A, G] as Array[int]))


func test_mastermind_wrong_slot_is_amber() -> void:
	assert_eq(_fb([3, 1, 6, 2], [2, 6, 1, 3]), [A, A, A, A] as Array[int])
	assert_eq(_fb([3, 1, 6, 2], [3, 6, 4, 4]), [G, A, D, D] as Array[int])


func test_mastermind_duplicates_in_guess() -> void:
	# Code has one 1: only one guessed 1 may light up.
	assert_eq(_fb([1, 2, 3, 4], [5, 1, 1, 1]), [D, A, D, D] as Array[int])
	# A green 1 uses the only 1, so the other 1s stay dim.
	assert_eq(_fb([1, 2, 3, 4], [1, 1, 1, 1]), [G, D, D, D] as Array[int])


func test_mastermind_duplicates_in_code() -> void:
	assert_eq(_fb([1, 1, 2, 2], [2, 2, 1, 1]), [A, A, A, A] as Array[int])
	assert_eq(_fb([1, 1, 2, 2], [1, 2, 6, 1]), [G, A, D, A] as Array[int])
	assert_eq(_fb([3, 1, 6, 1], [1, 1, 1, 1]), [D, G, D, G] as Array[int])
	var counts: Dictionary = DicePuzzleMath.mastermind_counts([G, A, D, A] as Array[int])
	assert_eq(counts["green"], 1)
	assert_eq(counts["amber"], 2)


# ------------------------------------------------------------------------------
# Farkle
# ------------------------------------------------------------------------------
func _score(dice: Array[int]) -> Dictionary:
	return DicePuzzleMath.farkle_score(dice)


func test_farkle_singles() -> void:
	assert_eq(_score([1])["score"], 100)
	assert_eq(_score([5])["score"], 50)
	assert_eq(_score([1, 5, 1])["score"], 250)
	assert_true(_score([1, 5])["valid"])


func test_farkle_non_scoring_die_invalidates() -> void:
	assert_false(_score([1, 2])["valid"])
	assert_false(_score([4])["valid"])
	assert_false(_score([])["valid"])
	assert_eq(_score([3, 3])["score"], 0)


func test_farkle_of_a_kind() -> void:
	assert_eq(_score([2, 2, 2])["score"], 200)
	assert_eq(_score([1, 1, 1])["score"], 1000)
	assert_eq(_score([4, 4, 4, 4])["score"], 800)
	assert_eq(_score([6, 6, 6, 6, 6])["score"], 2400)
	assert_eq(_score([3, 3, 3, 3, 3, 3])["score"], 2400)
	assert_eq(_score([5, 5, 5, 1])["score"], 600)
	assert_true((_score([4, 4, 4, 4])["combos"] as Array).has(DicePuzzleMath.COMBO_FOUR))


func test_farkle_six_dice_combos() -> void:
	var straight: Dictionary = _score([4, 2, 6, 1, 3, 5])
	assert_eq(straight["score"], 1500)
	assert_eq(straight["combos"], [DicePuzzleMath.COMBO_STRAIGHT] as Array[StringName])
	var pairs: Dictionary = _score([2, 2, 4, 4, 6, 6])
	assert_eq(pairs["score"], 1500)
	assert_false(DicePuzzleMath.farkle_score([2, 2, 4, 4, 6, 6], false)["valid"], "three pairs can be switched off")


func test_farkle_has_score() -> void:
	assert_false(DicePuzzleMath.farkle_has_score([2, 3, 4, 6, 6, 2] as Array[int]))
	assert_true(DicePuzzleMath.farkle_has_score([2, 3, 4, 6, 6, 5] as Array[int]))
	assert_true(DicePuzzleMath.farkle_has_score([2, 2, 2, 3] as Array[int]))
	assert_true(DicePuzzleMath.farkle_has_score([2, 2, 4, 4, 6, 6] as Array[int]))


func test_farkle_requirements() -> void:
	var triple: Dictionary = _score([4, 4, 4, 4])
	assert_true(DicePuzzleMath.farkle_meets(triple, DicePuzzleMath.COMBO_THREE), "four of a kind counts as a triple")
	assert_false(DicePuzzleMath.farkle_meets(triple, DicePuzzleMath.REQ_SINGLE))
	assert_true(DicePuzzleMath.farkle_meets(_score([5]), DicePuzzleMath.REQ_SINGLE))
	assert_true(DicePuzzleMath.farkle_meets(_score([5]), DicePuzzleMath.REQ_ANY))
	assert_false(DicePuzzleMath.farkle_meets(_score([2]), DicePuzzleMath.REQ_ANY))
	var reqs: Array[StringName] = [&"single", &"single", &"three_of_a_kind"]
	assert_eq(DicePuzzleMath.farkle_pick_tumbler(_score([1]), reqs, [true, false, false] as Array[bool]), 1)
	assert_eq(DicePuzzleMath.farkle_pick_tumbler(_score([3, 3, 3]), reqs, [false, false, false] as Array[bool]), 2)
	assert_eq(DicePuzzleMath.farkle_pick_tumbler(_score([3, 3, 3]), reqs, [false, false, true] as Array[bool]), -1)


func test_farkle_can_charge() -> void:
	var reqs: Array[StringName] = [&"three_of_a_kind"]
	assert_true(DicePuzzleMath.farkle_can_charge([2, 6, 2, 3, 2] as Array[int], reqs, [false] as Array[bool]))
	assert_false(DicePuzzleMath.farkle_can_charge([1, 5, 2, 3, 4] as Array[int], reqs, [false] as Array[bool]))
	assert_true(DicePuzzleMath.farkle_can_charge([1, 2, 3] as Array[int], [&"single"] as Array[StringName], [false] as Array[bool]))
