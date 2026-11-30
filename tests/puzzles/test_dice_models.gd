# res://tests/puzzles/test_dice_models.gd
extends GutTest
## DiceRoll3D model tables (measured from renders - see res://puzzles/preview/).

const ALL: Array[int] = [DiceRoll3D.DieModel.D6, DiceRoll3D.DieModel.D666, DiceRoll3D.DieModel.ACO]


func test_default_model_is_old_d6() -> void:
	var die := DiceRoll3D.new()
	assert_eq(die.model, DiceRoll3D.DieModel.D6, "level-up / popup keep d6.glb")
	assert_eq(die.die_model, DiceRoll3D.D6_MODEL)
	die.free()
	for v: int in range(1, 7):
		assert_eq(DiceRoll3D.face_normal(DiceRoll3D.DieModel.D6, v), DiceRoll3D.D6_FACE_NORMALS[v])
		assert_eq(DiceRoll3D.face_up(DiceRoll3D.DieModel.D6, v), DiceRoll3D.D6_FACE_UP[v])


func test_tables_cover_six_axes_with_perpendicular_ups() -> void:
	for m: int in ALL:
		var seen: Array[Vector3] = []
		for v: int in range(1, 7):
			var n: Vector3 = DiceRoll3D.face_normal(m, v)
			var u: Vector3 = DiceRoll3D.face_up(m, v)
			assert_false(seen.has(n), "model %d value %d normal unique" % [m, v])
			seen.append(n)
			assert_almost_eq(n.dot(u), 0.0, 0.0001, "model %d value %d up is perpendicular" % [m, v])
			assert_almost_eq(n.length(), 1.0, 0.0001)


func test_puzzle_dice_follow_seven_rule() -> void:
	for m: int in [DiceRoll3D.DieModel.D666, DiceRoll3D.DieModel.ACO]:
		for v: int in range(1, 7):
			var opposite: Vector3 = -DiceRoll3D.face_normal(m, v)
			assert_eq(DiceRoll3D.face_normal(m, 7 - v), opposite, "model %d: %d opposite %d" % [m, v, 7 - v])


func test_puzzles_default_to_d666() -> void:
	var p := PetalsRosePuzzle.new()
	assert_eq(p.dice_model, DiceLockPuzzle.DiceModel.D666)
	p.free()
	var mm := DiceMastermindPuzzle.new()
	assert_eq(mm.dice_model, DiceLockPuzzle.DiceModel.D666)
	mm.free()
	assert_eq(DiceLockPuzzle.roll_model(DiceLockPuzzle.DiceModel.D666), DiceRoll3D.DieModel.D666)
	assert_eq(DiceLockPuzzle.roll_model(DiceLockPuzzle.DiceModel.ACO), DiceRoll3D.DieModel.ACO)
