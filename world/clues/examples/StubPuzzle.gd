# res://world/clues/examples/StubPuzzle.gd
class_name ClueStubPuzzle
extends Node
## Minimal stand-in that implements the Puzzle <-> Clue contract so ClueDemo works without the real
## puzzles. Not used by the game.

signal puzzle_solved(puzzle_id: String)

@export var puzzle_id: String = "demo_pin"
@export var kind: StringName = &"pin"
@export var solution: String = "4172"
@export var title: String = "Demo Lock"
@export var stub_hints: Array[String] = []
@export var dice: Array[int] = [2, 3, 5]
@export var answer: int = 4


func _ready() -> void:
	add_to_group(&"door_lock_puzzles")


func get_clue_data() -> Dictionary:
	var facts: Dictionary = {}
	if kind == &"pin":
		facts = {"digits": ClueText.digits_from_string(solution)}
	else:
		facts = {"dice": dice.duplicate(), "answer": answer}
	var hint_list: Array[String] = stub_hints.duplicate()
	return {
		"puzzle_id": puzzle_id,
		"kind": kind,
		"solution": solution,
		"title": title,
		"hints": hint_list,
		"facts": facts,
	}
