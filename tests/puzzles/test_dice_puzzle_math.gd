# res://tests/puzzles/test_dice_puzzle_math.gd
extends GutTest


func test_center_pip_only_on_odd_faces() -> void:
	for face: int in [1, 3, 5]:
		assert_true(DicePuzzleMath.has_center_pip(face), "face %d" % face)
	for face: int in [2, 4, 6, 0, 7]:
		assert_false(DicePuzzleMath.has_center_pip(face), "face %d" % face)


func test_petals_per_face() -> void:
	var expected: Array[int] = [0, 0, 2, 0, 4, 0]
	for face: int in range(1, 7):
		assert_eq(DicePuzzleMath.petals_for_face(face), expected[face - 1], "face %d" % face)


func test_petals_around_rose_sums() -> void:
	assert_eq(DicePuzzleMath.petals_around_rose([3, 5, 2, 1, 6]), 6)
	assert_eq(DicePuzzleMath.petals_around_rose([5, 5, 5, 5, 5]), 20)
	assert_eq(DicePuzzleMath.petals_around_rose([2, 4, 6, 1, 1]), 0)
	assert_eq(DicePuzzleMath.petals_around_rose([]), 0)


func test_polar_bears_and_holes() -> void:
	var dice: Array[int] = [5, 3, 4, 1, 3]
	assert_eq(DicePuzzleMath.ice_holes(dice), 4)
	assert_eq(DicePuzzleMath.polar_bears(dice), 8)
	assert_eq(DicePuzzleMath.ice_holes([2, 4, 6]), 0)
	assert_eq(DicePuzzleMath.polar_bears([2, 4, 6]), 0)


func test_opposite_faces_make_seven() -> void:
	for face: int in range(1, 7):
		assert_eq(face + DicePuzzleMath.opposite_face(face), 7)
	assert_eq(DicePuzzleMath.opposite_face(0), 0)
	assert_eq(DicePuzzleMath.opposite_sum([1, 6, 3, 4]), 14)
	assert_eq(DicePuzzleMath.opposite_sum([2, 3, 1, 5]), 17)


func test_adjacent_faces() -> void:
	assert_eq(DicePuzzleMath.adjacent_faces(1), [2, 3, 4, 5] as Array[int])
	assert_eq(DicePuzzleMath.adjacent_faces(3), [1, 2, 5, 6] as Array[int])
	assert_false(DicePuzzleMath.are_adjacent_faces(2, 5))
	assert_false(DicePuzzleMath.are_adjacent_faces(4, 4))
	assert_true(DicePuzzleMath.are_adjacent_faces(4, 5))


func test_roll_is_deterministic_and_in_range() -> void:
	var a: Array[int] = DicePuzzleMath.roll(8, 1234)
	var b: Array[int] = DicePuzzleMath.roll(8, 1234)
	assert_eq(a, b)
	assert_eq(a.size(), 8)
	for face: int in a:
		assert_true(DicePuzzleMath.is_valid_face(face))
	assert_eq(DicePuzzleMath.roll(0, 1).size(), 0)


func test_rolled_fronts_touch_their_tops() -> void:
	var tops: Array[int] = DicePuzzleMath.roll(20, 5)
	var fronts: Array[int] = DicePuzzleMath.roll_fronts(tops, 6)
	assert_eq(fronts.size(), tops.size())
	for i: int in tops.size():
		assert_true(DicePuzzleMath.are_adjacent_faces(tops[i], fronts[i]), "top %d front %d" % [tops[i], fronts[i]])
	assert_eq(fronts, DicePuzzleMath.roll_fronts(tops, 6))


func test_sanitize_clamps() -> void:
	assert_eq(DicePuzzleMath.sanitize([0, 7, 3, -2]), [1, 6, 3, 1] as Array[int])


func test_pip_positions_count_and_center() -> void:
	for face: int in range(1, 7):
		var pips: Array[Vector2] = DicePuzzleMath.pip_positions(face)
		assert_eq(pips.size(), face)
		assert_eq(pips.has(Vector2.ZERO), DicePuzzleMath.has_center_pip(face))
	assert_eq(DicePuzzleMath.pip_positions(9).size(), 0)


func test_parse_answer() -> void:
	assert_eq(DicePuzzleMath.parse_answer(" 12 "), 12)
	assert_eq(DicePuzzleMath.parse_answer("x"), -1)
	assert_eq(DicePuzzleMath.parse_answer("-3"), -1)
