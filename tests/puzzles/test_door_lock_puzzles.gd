# res://tests/puzzles/test_door_lock_puzzles.gd
extends GutTest
## DoorLockPuzzle base + subclasses: clue contract, solve flow, persistence, Masoleum hosting.
## Puzzles are added with standalone = false so they never touch the grid / MapManager.


class UnlockTarget:
	extends Node
	var unlocked: int = 0

	func unlock() -> void:
		unlocked += 1


var _touched_ids: Array[String] = []


func after_each() -> void:
	# Leave GameState as we found it.
	var map_id: String = GameState.get_current_map_id()
	if GameState.environment_states.has(map_id):
		var states: Dictionary = GameState.environment_states[map_id] as Dictionary
		for id: String in _touched_ids:
			states.erase(id)
	_touched_ids.clear()


func _hosted(puzzle: DoorLockPuzzle, id: String) -> DoorLockPuzzle:
	puzzle.object_id = id
	puzzle.standalone = false
	puzzle.solve_camera_shake = 0.0
	_touched_ids.append(id)
	add_child_autofree(puzzle)
	return puzzle


func _assert_clue_shape(data: Dictionary, kind: StringName) -> void:
	for key: String in ["puzzle_id", "kind", "solution", "title", "hints", "facts"]:
		assert_true(data.has(key), "clue data has '%s'" % key)
	assert_eq(data["kind"], kind)
	assert_true(data["puzzle_id"] is String)
	assert_true(data["solution"] is String)
	assert_true(data["hints"] is Array)
	assert_gt((data["hints"] as Array).size(), 0)
	assert_true(data["facts"] is Dictionary)


func test_pin_clue_data() -> void:
	var pin := PinLockPuzzle.new()
	pin.code = "4071"
	_hosted(pin, "test_pin_lock")
	assert_true(pin.is_in_group(DoorLockPuzzle.GROUP))
	assert_eq(pin.puzzle_id, "test_pin_lock", "empty puzzle_id falls back to object_id")
	var data: Dictionary = pin.get_clue_data()
	_assert_clue_shape(data, &"pin")
	assert_eq(data["solution"], "4071")
	assert_eq((data["facts"] as Dictionary)["digits"], [4, 0, 7, 1] as Array[int])
	assert_true(pin.check_answer(" 4071 "))
	assert_false(pin.check_answer("1234"))


func test_custom_clue_hints_override_defaults() -> void:
	var pin := PinLockPuzzle.new()
	pin.clue_hints = ["vague", "explicit"] as Array[String]
	_hosted(pin, "test_pin_hints")
	assert_eq(pin.get_clue_data()["hints"], ["vague", "explicit"] as Array[String])


func test_solve_unlocks_saves_and_emits_once() -> void:
	var target := UnlockTarget.new()
	add_child_autofree(target)
	var pin := PinLockPuzzle.new()
	pin.puzzle_id = "pin_solve_id"
	_hosted(pin, "test_pin_solve")
	pin.unlocks = pin.get_path_to(target)
	watch_signals(pin)
	pin.solve()
	pin.solve()
	assert_true(pin.is_solved)
	assert_eq(target.unlocked, 1)
	assert_signal_emit_count(pin, "puzzle_solved", 1)
	assert_signal_emitted_with_parameters(pin, "puzzle_solved", ["pin_solve_id"])
	var state: Dictionary = GameState.get_object_state(GameState.get_current_map_id(), "test_pin_solve")
	assert_eq(state.get("puzzle_solved"), true, "keeps the old 'puzzle_solved' save key")


func test_saved_flag_is_loaded() -> void:
	GameState.set_object_state_flag(GameState.get_current_map_id(), "test_pin_saved", "puzzle_solved", true)
	var pin := PinLockPuzzle.new()
	_hosted(pin, "test_pin_saved")
	assert_true(pin.is_solved)


func test_petals_clue_data_matches_fixed_roll() -> void:
	var petals := PetalsRosePuzzle.new()
	petals.fixed_roll = [3, 5, 2, 1, 6] as Array[int]
	_hosted(petals, "test_petals")
	var data: Dictionary = petals.get_clue_data()
	_assert_clue_shape(data, &"petals_rose")
	assert_eq(data["solution"], "6")
	var facts: Dictionary = data["facts"] as Dictionary
	assert_eq(facts["dice"], [3, 5, 2, 1, 6] as Array[int])
	assert_eq(facts["answer"], 6)


func test_seeded_roll_is_stable() -> void:
	var a := PetalsRosePuzzle.new()
	a.roll_seed = 77
	a.dice_count = 6
	_hosted(a, "test_petals_seed_a")
	var b := PetalsRosePuzzle.new()
	b.roll_seed = 77
	b.dice_count = 6
	_hosted(b, "test_petals_seed_b")
	assert_eq(a.get_dice(), b.get_dice())
	assert_eq(a.get_dice().size(), 6)
	assert_eq(a.get_solution(), str(DicePuzzleMath.petals_around_rose(a.get_dice())))


func test_polar_bears_answer_modes() -> void:
	var default_mode := PolarBearsPuzzle.new()
	assert_eq(default_mode.answer_mode, PolarBearsPuzzle.AnswerMode.BEARS_ONLY, "bears only is the default")
	default_mode.free()
	var both := PolarBearsPuzzle.new()
	both.fixed_roll = [5, 3, 4, 1, 3] as Array[int]
	both.answer_mode = PolarBearsPuzzle.AnswerMode.HOLES_AND_BEARS
	_hosted(both, "test_polar_both")
	var data: Dictionary = both.get_clue_data()
	_assert_clue_shape(data, &"polar_bears")
	assert_eq(data["solution"], "4,8")
	assert_eq((data["facts"] as Dictionary)["holes"], 4)
	assert_eq((data["facts"] as Dictionary)["bears"], 8)
	assert_eq((data["facts"] as Dictionary)["answer"], 8)
	assert_true(both.check_answer("4, 8"))

	var bears := PolarBearsPuzzle.new()
	bears.fixed_roll = [5, 3, 4, 1, 3] as Array[int]
	bears.answer_mode = PolarBearsPuzzle.AnswerMode.BEARS_ONLY
	_hosted(bears, "test_polar_bears")
	assert_eq(bears.get_solution(), "8")


func test_opposite_sum_variants() -> void:
	var bottom := OppositeSumPuzzle.new()
	bottom.fixed_roll = [1, 6, 3, 4] as Array[int]
	bottom.fixed_fronts = [2, 3, 1, 5] as Array[int]
	_hosted(bottom, "test_opposite_bottom")
	var data: Dictionary = bottom.get_clue_data()
	_assert_clue_shape(data, &"opposite_sum")
	assert_eq(data["solution"], "14")
	assert_eq((data["facts"] as Dictionary)["hidden"], [6, 1, 4, 3] as Array[int])

	var away := OppositeSumPuzzle.new()
	away.fixed_roll = [1, 6, 3, 4] as Array[int]
	away.fixed_fronts = [2, 3, 1, 5] as Array[int]
	away.variant = OppositeSumPuzzle.Variant.AWAY
	_hosted(away, "test_opposite_away")
	assert_eq(away.get_solution(), "17")

	var per_die := OppositeSumPuzzle.new()
	assert_eq(per_die.dice_count, 4, "4 dice by default")
	per_die.fixed_roll = [1, 6, 3, 4] as Array[int]
	per_die.per_die_entry = true
	_hosted(per_die, "test_opposite_per_die")
	assert_eq(per_die.get_solution(), "6,1,4,3")
	assert_eq((per_die.get_clue_data()["facts"] as Dictionary)["answer"], 14)


func test_opposite_invalid_front_is_replaced() -> void:
	var p := OppositeSumPuzzle.new()
	p.fixed_roll = [1, 2] as Array[int]
	p.variant = OppositeSumPuzzle.Variant.AWAY
	p.fixed_fronts = [6, 2] as Array[int] # 6 is opposite 1, 2 equals 2: both invalid
	_hosted(p, "test_opposite_invalid")
	var fronts: Array[int] = p.get_fronts()
	assert_engine_error(2, "one warning per bad front face")
	for i: int in fronts.size():
		assert_true(DicePuzzleMath.are_adjacent_faces(p.get_dice()[i], fronts[i]))


func test_panel_answers_match() -> void:
	assert_true(DicePuzzlePanel.answers_match([4, 8] as Array[int], [4, 8] as Array[int]))
	assert_false(DicePuzzlePanel.answers_match([8] as Array[int], [4, 8] as Array[int]))
	assert_false(DicePuzzlePanel.answers_match([4, 7] as Array[int], [4, 8] as Array[int]))


func test_masoleum_hosts_pin_puzzle() -> void:
	var windmill := UnlockTarget.new()
	windmill.name = "WindMill"
	add_child_autofree(windmill)
	var m := Masoleum.new()
	m.object_id = "test_masoleum_lock"
	m.puzzle_code = "1234"
	m.puzzle_title = "THE MILLER'S TOMB"
	m.unlocks = NodePath("../WindMill")
	_touched_ids.append("test_masoleum_lock")
	add_child_autofree(m)
	var hosted: DoorLockPuzzle = m.get_puzzle()
	assert_not_null(hosted)
	assert_eq(hosted.object_id, "test_masoleum_lock")
	assert_eq(hosted.puzzle_id, "test_masoleum_lock")
	assert_false(hosted.is_in_group(&"interactable"), "the Masoleum owns the interaction")
	assert_false(hosted.is_in_group(&"dungeon_interactables"))
	assert_eq(String(hosted.unlocks), "../../WindMill")
	assert_eq(hosted.get_clue_data()["solution"], "1234")
	hosted.solve()
	assert_true(m.is_solved)
	assert_eq(windmill.unlocked, 1, "Masoleum-relative unlocks path still reaches the WindMill")


func test_lore_only_masoleum_has_no_puzzle() -> void:
	var m := Masoleum.new()
	m.object_id = "test_masoleum_lore"
	_touched_ids.append("test_masoleum_lore")
	add_child_autofree(m)
	assert_null(m.get_puzzle())
	assert_eq(get_tree().get_nodes_in_group(DoorLockPuzzle.GROUP).filter(
		func(n: Node) -> bool: return m.is_ancestor_of(n)).size(), 0)


func test_mastermind_clue_data() -> void:
	var mm := DiceMastermindPuzzle.new()
	mm.fixed_code = [3, 1, 6, 1] as Array[int]
	_hosted(mm, "test_mastermind")
	var data: Dictionary = mm.get_clue_data()
	_assert_clue_shape(data, &"dice_mastermind")
	assert_eq(data["solution"], "3161")
	assert_eq((data["facts"] as Dictionary)["code"], [3, 1, 6, 1] as Array[int])
	assert_true(mm.check_answer("3-1-6-1"))
	var seeded := DiceMastermindPuzzle.new()
	seeded.code_length = 5
	seeded.roll_seed = 12
	_hosted(seeded, "test_mastermind_seeded")
	assert_eq(seeded.get_code(), DicePuzzleMath.roll(5, 12))


func test_farkle_clue_data() -> void:
	var fk := FarkleOfferingPuzzle.new()
	_hosted(fk, "test_farkle")
	var data: Dictionary = fk.get_clue_data()
	_assert_clue_shape(data, &"farkle_offering")
	var facts: Dictionary = data["facts"] as Dictionary
	assert_eq(facts["tumblers"], 3)
	assert_eq(facts["rerolls"], fk.rerolls)
	assert_eq(facts["required_combos"], [&"single", &"single", &"three_of_a_kind"] as Array[StringName])
	assert_eq(data["solution"], "single+single+three_of_a_kind")


func test_failure_penalty_hurts_but_never_knocks_out() -> void:
	var slots: Array = GameState.current_party.slots if GameState.current_party != null else []
	var saved: Array[int] = []
	for entry: Variant in slots:
		var cat: CatCharacter = entry as CatCharacter
		saved.append(cat.current_hp if is_instance_valid(cat) else 0)
	if LockPenaltyMath.living_slots(saved).is_empty():
		pass_test("no living party in this environment")
		return
	var pin := PinLockPuzzle.new()
	pin.penalty_target_mode = LockPenaltyMath.TargetMode.ALL_MEMBERS
	pin.penalty_percent = 99
	pin.penalty_camera_shake = 0.0
	_hosted(pin, "test_pin_penalty")
	watch_signals(pin)
	var plan: Dictionary = pin.apply_failure_penalty()
	assert_signal_emitted(pin, "penalty_applied")
	for i: int in slots.size():
		var cat: CatCharacter = slots[i] as CatCharacter
		if not is_instance_valid(cat) or saved[i] <= 0:
			continue
		assert_gte(cat.current_hp, 1, "slot %d survives" % i)
		if saved[i] > 1:
			assert_true(plan.has(i), "slot %d targeted" % i)
			assert_lt(cat.current_hp, saved[i], "slot %d hurt" % i)
		cat.current_hp = saved[i]
	pin.penalty_enabled = false
	assert_eq(pin.apply_failure_penalty(), {}, "disabled penalty does nothing")
