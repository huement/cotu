# res://tests/world/test_clue_director.gd
extends GutTest
## ClueDirector + ClueBase wired against the local stub puzzle (no real puzzles needed).

var _root: Node3D


func before_each() -> void:
	ClueJournal.reset_session()
	_root = Node3D.new()
	add_child_autofree(_root)


func _stub(pid: String, kind: StringName, solution: String) -> ClueStubPuzzle:
	var p := ClueStubPuzzle.new()
	p.puzzle_id = pid
	p.kind = kind
	p.solution = solution
	_root.add_child(p)
	return p


func _plaque(pid: String, oid: String) -> Plaque:
	var pl: Plaque = (load("res://world/clues/Plaque.tscn") as PackedScene).instantiate() as Plaque
	pl.puzzle_id = pid
	pl.object_id = oid
	pl.clue_id = oid
	_root.add_child(pl)
	return pl


func test_director_splits_pin_across_plaques() -> void:
	_stub("t_pin", &"pin", "4172")
	var plaques: Array[Plaque] = []
	for i: int in 4:
		plaques.append(_plaque("t_pin", "t_pin_%d" % i))
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	assert_eq(director.fill(), 4)
	var joined: String = ""
	for pl: Plaque in plaques:
		assert_true(pl.has_resolved_text())
		joined += pl.get_clue_text() + " "
	for d: String in ["4", "1", "7", "2"]:
		assert_string_contains(joined, d)


func test_director_is_deterministic_per_puzzle() -> void:
	_stub("t_det", &"pin", "9081")
	var a: Plaque = _plaque("t_det", "det_a")
	var b: Plaque = _plaque("t_det", "det_b")
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	director.fill()
	var first: Array[String] = [a.get_clue_text(), b.get_clue_text()]
	a.generated_text = ""
	b.generated_text = ""
	director.fill()
	assert_eq([a.get_clue_text(), b.get_clue_text()], first)


func test_override_text_is_untouched() -> void:
	_stub("t_ov", &"pin", "1234")
	var hand: Plaque = _plaque("t_ov", "ov_hand")
	hand.override_text = "Hand written."
	var auto: Plaque = _plaque("t_ov", "ov_auto")
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	director.fill()
	assert_eq(hand.get_clue_text(), "Hand written.")
	assert_true(auto.has_resolved_text())
	# The only generated clue carries the whole PIN.
	for d: String in ["1", "2", "3", "4"]:
		assert_string_contains(auto.get_clue_text(), d)


func test_dice_puzzle_gets_riddles() -> void:
	_stub("t_dice", &"petals_rose", "4")
	var pl: Plaque = _plaque("t_dice", "dice_a")
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	director.fill()
	assert_true(pl.get_clue_text().to_lower().contains("name"), pl.get_clue_text())


func test_missing_puzzle_keeps_fallback() -> void:
	var pl: Plaque = _plaque("nope", "missing_a")
	var director := ClueDirector.new()
	director.auto_fill = false
	_root.add_child(director)
	assert_eq(director.fill(), 0)
	assert_engine_error("no puzzle with puzzle_id 'nope'")
	assert_false(pl.has_resolved_text())
	assert_eq(pl.get_clue_text(), pl.fallback_text)


func test_discover_records_journal_and_emits() -> void:
	var pl: Plaque = _plaque("whatever", "disc_a")
	pl.set_clue_text("Seen it.")
	watch_signals(pl)
	pl.discover()
	pl.discover()
	assert_signal_emit_count(pl, "clue_discovered", 1)
	assert_true(ClueJournal.session().has_clue("disc_a"))
	assert_eq(ClueJournal.session().get_entry("disc_a")["text"], "Seen it.")
	assert_true(ClueBase.reread("disc_a"))
	assert_false(ClueBase.reread("unknown"))


func test_note_pickup_vanishes_once() -> void:
	var note: NotePickup = (load("res://world/clues/NotePickup.tscn") as PackedScene).instantiate() as NotePickup
	note.puzzle_id = "x"
	note.object_id = "note_once"
	note.clue_id = "note_once"
	note.override_text = "A number: 7."
	_root.add_child(note)
	note.interact(null)
	assert_true(note.discovered)
	assert_false(note.is_in_group(&"interactable"))
	assert_eq(ClueJournal.session().get_entry("note_once")["text"], "A number: 7.")
	note.interact(null)
	assert_eq(ClueJournal.session().size(), 1)
