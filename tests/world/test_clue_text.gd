# res://tests/world/test_clue_text.gd
extends GutTest
## Pure text generators in res://world/clues/ClueText.gd.


func test_assign_positions_covers_every_digit_once() -> void:
	var groups: Array[PackedInt32Array] = ClueText.assign_positions(4, 3, 123)
	assert_eq(groups.size(), 3)
	var seen: Array[int] = []
	for g: PackedInt32Array in groups:
		for p: int in g:
			seen.append(p)
	seen.sort()
	assert_eq(seen, [0, 1, 2, 3])


func test_assign_positions_clamps_parts() -> void:
	assert_eq(ClueText.assign_positions(4, 99, 1).size(), 4)
	assert_eq(ClueText.assign_positions(4, 0, 1).size(), 1)
	assert_eq(ClueText.assign_positions(0, 3, 1).size(), 0)


func test_fragment_pin_one_per_digit_contains_digit_and_ordinal() -> void:
	var digits: Array = [4, 1, 7, 2]
	var frags: Array[String] = ClueText.fragment_pin(digits, 4, 42)
	assert_eq(frags.size(), 4)
	var joined: String = " ".join(frags)
	for word: String in ["first", "second", "third", "fourth"]:
		assert_string_contains(joined, word)
	for d: String in ["4", "1", "7", "2"]:
		assert_string_contains(joined, d)
	for f: String in frags:
		assert_string_contains(f, "rune")


func test_fragment_pin_example_phrasing() -> void:
	# A single-digit fragment must follow "The <ordinal> rune is <digit>" style wording.
	var frags: Array[String] = ClueText.fragment_pin([9, 7], 2, 5)
	var has_seven: bool = false
	for f: String in frags:
		if f.contains("second rune") and f.contains("7"):
			has_seven = true
	assert_true(has_seven, "expected a fragment naming the second rune and 7: %s" % str(frags))


func test_fragment_pin_fewer_parts_groups_digits() -> void:
	var frags: Array[String] = ClueText.fragment_pin([4, 1, 7, 2], 2, 7)
	assert_eq(frags.size(), 2)
	var total_mentions: int = 0
	for f: String in frags:
		for w: String in ["first", "second", "third", "fourth"]:
			if f.contains(w):
				total_mentions += 1
	assert_eq(total_mentions, 4)


func test_fragment_pin_is_deterministic() -> void:
	var a: Array[String] = ClueText.fragment_pin([1, 2, 3, 4], 3, 99)
	var b: Array[String] = ClueText.fragment_pin([1, 2, 3, 4], 3, 99)
	assert_eq(a, b)


func test_seed_for_stable_and_distinct() -> void:
	assert_eq(ClueText.seed_for("door_a"), ClueText.seed_for("door_a"))
	assert_ne(ClueText.seed_for("door_a"), ClueText.seed_for("door_b"))
	assert_ne(ClueText.seed_for("door_a"), ClueText.seed_for("door_a", "salt"))


func test_digits_from_string() -> void:
	assert_eq(ClueText.digits_from_string("4172"), [4, 1, 7, 2])
	assert_eq(ClueText.digits_from_string("4-1x"), [4, 1])


func test_dice_hints_petals_mentions_name() -> void:
	var hints: Array[String] = ClueText.dice_hints(&"petals_rose", {}, [], 1)
	assert_gt(hints.size(), 2)
	assert_true(hints[0].to_lower().contains("name"), hints[0])


func test_dice_hints_polar_bears_mentions_hole() -> void:
	var hints: Array[String] = ClueText.dice_hints(&"polar_bears", {}, [], 1)
	assert_true(hints[0].to_lower().contains("hole"), hints[0])


func test_dice_hints_opposite_sum_mentions_seven_and_dice_count() -> void:
	var hints: Array[String] = ClueText.dice_hints(&"opposite_sum", {"dice": [1, 2, 3]}, [], 1)
	assert_true(hints[0].contains("3 dice"), hints[0])
	assert_true(" ".join(hints).to_lower().contains("seven"))


func test_dice_hints_merges_base_hints_without_duplicates() -> void:
	var hints: Array[String] = ClueText.dice_hints(&"petals_rose", {}, ["Custom hint.", "Custom hint."], 3)
	assert_eq(hints.count("Custom hint."), 1)


func test_dice_hints_count_limit_and_determinism() -> void:
	var a: Array[String] = ClueText.dice_hints(&"opposite_sum", {}, [], 8, 2)
	var b: Array[String] = ClueText.dice_hints(&"opposite_sum", {}, [], 8, 2)
	assert_eq(a.size(), 2)
	assert_eq(a, b)


func test_dice_hints_unknown_kind_returns_base_hints() -> void:
	var hints: Array[String] = ClueText.dice_hints(&"pin", {}, ["Only me."], 1)
	assert_eq(hints, ["Only me."])


func test_journal_roundtrip() -> void:
	var j := ClueJournal.new()
	assert_true(j.record("a", "p1", "Title", "Text A"))
	assert_false(j.record("a", "p1", "Title", "Text A2"))
	j.record("b", "p2", "T", "Text B")
	assert_eq(j.size(), 2)
	assert_eq(j.get_entry("a")["text"], "Text A2")
	assert_eq(j.get_entries_for_puzzle("p2").size(), 1)
	var k := ClueJournal.new()
	k.from_dict(j.to_dict())
	assert_eq(k.get_entries().size(), 2)
	assert_eq(str(k.get_entries()[0]["clue_id"]), "a")
