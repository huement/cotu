# res://tests/world/test_clue_pin_mechanics.gd
extends GutTest
## Ruin counting, searchable stones and the cat-mask riddle.

var _root: Node3D


func before_each() -> void:
	ClueJournal.reset_session()
	_root = Node3D.new()
	add_child_autofree(_root)


func _puzzle(pid: String, solution: String) -> ClueStubPuzzle:
	var p := ClueStubPuzzle.new()
	p.puzzle_id = pid
	p.solution = solution
	_root.add_child(p)
	return p


# ---- pure text ----

func test_ruin_counts_default_order() -> void:
	var counts: Dictionary = ClueText.ruin_counts([4, 2, 7, 1], PackedStringArray(["column", "obelisk", "cube", "ring"]))
	assert_eq(counts[&"column"], 4)
	assert_eq(counts[&"obelisk"], 2)
	assert_eq(counts[&"cube"], 7)
	assert_eq(counts[&"ring"], 1)


func test_ruin_counts_zero_and_alias() -> void:
	var counts: Dictionary = ClueText.ruin_counts([0, 3], PackedStringArray(["block", "ring"]))
	assert_eq(counts[&"cube"], 0)
	assert_eq(counts[&"ring"], 3)
	assert_eq(ClueText.normalize_ruin_kind("nonsense"), &"")


func test_ruin_inscription() -> void:
	var t: String = ClueText.ruin_inscription(PackedStringArray(["column", "obelisk", "cube", "ring"]))
	assert_string_contains(t, "Count what remains in stone.")
	assert_string_contains(t, "columns, obelisks, cubes, rings")


func test_split_contiguous() -> void:
	var chunks: Array[PackedInt32Array] = ClueText.split_contiguous(4, 2)
	assert_eq(chunks[0], PackedInt32Array([0, 1]))
	assert_eq(chunks[1], PackedInt32Array([2, 3]))
	assert_eq(ClueText.split_contiguous(5, 2)[0].size(), 3)
	assert_eq(ClueText.split_contiguous(4, 99).size(), 4)


func test_carved_fragments_first_two_runes() -> void:
	var frags: Array[String] = ClueText.fragment_pin_carved([4, 2, 7, 1], 2, 3)
	assert_eq(frags.size(), 2)
	assert_string_contains(frags[0], "the first two runes: 42")
	assert_string_contains(frags[1], "the third through fourth runes: 71")


func test_carved_single_digit() -> void:
	var frags: Array[String] = ClueText.fragment_pin_carved([4, 2], 2, 3)
	assert_string_contains(frags[1], "the second rune: 2")


func test_digit_riddle_values_are_correct_for_all_digits_and_seeds() -> void:
	for d: int in 10:
		for s: int in 30:
			var r: Dictionary = ClueText.digit_riddle(d, s)
			assert_eq(int(r["value"]), d)
			if r["kind"] == "arithmetic":
				var a: int = int((r["operands"] as Array)[0])
				var b: int = int((r["operands"] as Array)[1])
				var got: int = 0
				match str(r["op"]):
					"+": got = a + b
					"-": got = a - b
					"*": got = a * b
				assert_eq(got, d, "digit %d seed %d: %s" % [d, s, str(r)])
			assert_false(str(r["text"]).is_empty())


func test_pin_riddle_deterministic_and_complete() -> void:
	var a: String = ClueText.pin_riddle([4, 2, 7, 1], 11)
	assert_eq(a, ClueText.pin_riddle([4, 2, 7, 1], 11))
	assert_eq(a.split("\n").size(), 5)
	assert_string_contains(a, "fourth rune")


# ---- ruins ----

func _stone(kind: RuinStone.Kind) -> RuinStone:
	var s := RuinStone.new()
	s.kind = kind
	_root.add_child(s)
	return s


func test_ruin_stone_kind_names_and_group() -> void:
	var s: RuinStone = _stone(RuinStone.Kind.OBELISK)
	assert_eq(s.get_kind_name(), &"obelisk")
	assert_true(s.is_in_group(&"ruin_stones"))
	assert_eq(RuinStone.kind_from_name(&"cube"), RuinStone.Kind.CUBE)
	assert_eq(RuinStone.kind_from_name(&"x"), -1)


func test_validator_matches_and_warns_on_mismatch() -> void:
	_puzzle("r1", "2010")
	for i: int in 2:
		_stone(RuinStone.Kind.COLUMN)
	_stone(RuinStone.Kind.CUBE)
	var clue := RuinCountClue.new()
	clue.puzzle_id = "r1"
	clue.validate_on_ready = false
	_root.add_child(clue)
	var report: Dictionary = clue.validate()
	assert_true(bool(report["ok"]), str(report))
	_stone(RuinStone.Kind.RING)
	report = clue.validate()
	assert_false(bool(report["ok"]))
	assert_engine_error("ruin counts do not match")


func test_spawner_places_4271_counts_on_grid_cells() -> void:
	_puzzle("r2", "4271")
	var clue := RuinCountClue.new()
	clue.puzzle_id = "r2"
	clue.validate_on_ready = false
	var cells: Array[Vector2i] = []
	for i: int in 14:
		cells.append(Vector2i(i, 0))
	clue.grid_cells = cells
	_root.add_child(clue)
	assert_eq(clue.spawn_missing(), 14)
	var found: Dictionary = clue.count_stones()
	assert_eq(found[&"column"], 4)
	assert_eq(found[&"obelisk"], 2)
	assert_eq(found[&"cube"], 7)
	assert_eq(found[&"ring"], 1)
	assert_true(bool(clue.validate()["ok"]))
	assert_eq(clue.spawn_missing(), 0)


func test_spawner_warns_when_out_of_slots() -> void:
	_puzzle("r3", "2000")
	var clue := RuinCountClue.new()
	clue.puzzle_id = "r3"
	clue.validate_on_ready = false
	clue.grid_cells = [Vector2i(0, 0)] as Array[Vector2i]
	_root.add_child(clue)
	assert_eq(clue.spawn_missing(), 1)
	assert_engine_error("out of spawn slots")


func test_plaque_gets_inscription() -> void:
	_puzzle("r4", "1111")
	var pl: Plaque = (load("res://world/clues/Plaque.tscn") as PackedScene).instantiate() as Plaque
	pl.skip_director = true
	pl.puzzle_id = "r4"
	_root.add_child(pl)
	var clue := RuinCountClue.new()
	clue.puzzle_id = "r4"
	_root.add_child(clue)
	clue.plaque = clue.get_path_to(pl)
	clue.apply_plaque()
	assert_string_contains(pl.get_clue_text(), "Count what remains in stone.")


# ---- director styles ----

func test_director_fills_stones_and_mask() -> void:
	_puzzle("m1", "4271")
	var stones: Array[SearchableStone] = []
	for i: int in 2:
		var st: SearchableStone = (load("res://world/clues/SearchableStone.tscn") as PackedScene).instantiate() as SearchableStone
		st.puzzle_id = "m1"
		st.object_id = "stone_%d" % i
		_root.add_child(st)
		stones.append(st)
	var mask: MaskRiddleClue = (load("res://world/clues/MaskRiddleClue.tscn") as PackedScene).instantiate() as MaskRiddleClue
	mask.puzzle_id = "m1"
	mask.object_id = "mask_m1"
	_root.add_child(mask)
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	assert_eq(director.fill(), 3)
	assert_string_contains(stones[0].get_clue_text(), "first two runes: 42")
	assert_string_contains(stones[1].get_clue_text(), "71")
	assert_string_contains(mask.get_clue_text(), "fourth rune")
	assert_string_contains(stones[0].get_popup_body(), "42")


func test_mask_discovery_records_riddle() -> void:
	var mask: MaskRiddleClue = (load("res://world/clues/MaskRiddleClue.tscn") as PackedScene).instantiate() as MaskRiddleClue
	mask.object_id = "mask_m2"
	mask.override_text = "Riddle text."
	_root.add_child(mask)
	mask.discover()
	assert_eq(ClueJournal.session().get_entry("mask_m2")["text"], "Riddle text.")
