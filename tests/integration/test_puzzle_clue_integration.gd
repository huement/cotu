extends GutTest

func test_real_puzzles_feed_clues() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var scenes: Dictionary = {
		"pin": "res://puzzles/scenes/PinLockPuzzle.tscn",
		"petals": "res://puzzles/scenes/PetalsRosePuzzle.tscn",
		"bears": "res://puzzles/scenes/PolarBearsPuzzle.tscn",
		"opp": "res://puzzles/scenes/OppositeSumPuzzle.tscn",
		"mm": "res://puzzles/scenes/DiceMastermindPuzzle.tscn",
		"fk": "res://puzzles/scenes/FarkleOfferingPuzzle.tscn",
	}
	var clues: Array = []
	for id: String in scenes:
		var p: Node = (load(scenes[id]) as PackedScene).instantiate()
		p.set("puzzle_id", "it_" + id)
		p.set("object_id", "it_" + id)
		root.add_child(p)
		for i: int in 2:
			var c: Node = (load("res://world/clues/Plaque.tscn") as PackedScene).instantiate()
			c.set("puzzle_id", "it_" + id)
			c.set("object_id", "it_%s_c%d" % [id, i])
			root.add_child(c)
			clues.append(c)
	var mask: Node = (load("res://world/clues/MaskRiddleClue.tscn") as PackedScene).instantiate()
	mask.set("puzzle_id", "it_pin")
	root.add_child(mask)
	clues.append(mask)
	var d := ClueDirector.new()
	d.auto_fill = false
	root.add_child(d)
	var n: int = d.fill()
	for c: Node in clues:
	assert_gt(n, 0)
	for c: Node in clues:
		assert_true(c.call("has_resolved_text"), str(c.get("puzzle_id")))
