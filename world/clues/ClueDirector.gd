# res://world/clues/ClueDirector.gd
class_name ClueDirector
extends Node
## Drop one into a level. On ready (deferred, so siblings exist) it reads every puzzle in group
## "door_lock_puzzles" through the duck-typed get_clue_data() contract and writes text into the
## ClueBase nodes whose puzzle_id matches:
##   - &"pin": the digits are split across the clue nodes ("The second rune is 7.").
##   - dice kinds: riddle hints (ClueText.dice_hints), one per clue, vague -> explicit.
## Wording is seeded from puzzle_id (+ seed_salt) so it is identical on every run and save.
## Clues with override_text are left alone. Missing puzzles only produce a warning.

signal clues_filled(count: int)

## Only handle these puzzles. Empty = every puzzle found.
@export var puzzle_ids: PackedStringArray = PackedStringArray()
## Node whose subtree is searched for clues. Empty = this node's parent.
@export var clue_root: NodePath = NodePath()
## Change to re-roll wording for a level without renaming puzzles.
@export var seed_salt: String = ""
@export var auto_fill: bool = true
## Word used in PIN fragments ("The second rune is 7").
@export var pin_noun: String = "rune"

var _warned: Dictionary = {}


func _ready() -> void:
	if auto_fill:
		fill.call_deferred()


## Generates and assigns text. Returns how many clue nodes received text.
func fill() -> int:
	var root: Node = get_node_or_null(clue_root) if not clue_root.is_empty() else get_parent()
	if not is_instance_valid(root):
		push_warning("ClueDirector: clue_root not found.")
		return 0
	var clues: Array[ClueBase] = []
	_collect_clues(root, clues)
	var by_puzzle: Dictionary = {}
	for clue: ClueBase in clues:
		if clue.puzzle_id.is_empty() or clue.skip_director or not clue.override_text.strip_edges().is_empty():
			continue
		if not puzzle_ids.is_empty() and not puzzle_ids.has(clue.puzzle_id):
			continue
		if not by_puzzle.has(clue.puzzle_id):
			by_puzzle[clue.puzzle_id] = [] as Array[ClueBase]
		(by_puzzle[clue.puzzle_id] as Array[ClueBase]).append(clue)

	var puzzles: Dictionary = _read_puzzles()
	var filled: int = 0
	for pid: String in by_puzzle:
		var group: Array[ClueBase] = by_puzzle[pid] as Array[ClueBase]
		if not puzzles.has(pid):
			if not _warned.has(pid):
				_warned[pid] = true
				push_warning("ClueDirector: no puzzle with puzzle_id '%s' in group door_lock_puzzles; clues keep fallback text." % pid)
			continue
		filled += _fill_puzzle(group, puzzles[pid] as Dictionary)
	clues_filled.emit(filled)
	return filled


## Pure-ish helper: text for each slot 0..slot_count-1 of one puzzle's clue data.
func generate_slot_texts(data: Dictionary, slot_count: int, style: StringName = &"default") -> Array[String]:
	var pid: String = str(data.get("puzzle_id", ""))
	var kind: StringName = StringName(str(data.get("kind", "")))
	var facts: Dictionary = data.get("facts", {}) as Dictionary
	var seed_value: int = ClueText.seed_for(pid, seed_salt)
	if kind == &"pin":
		var digits: Array = facts.get("digits", []) as Array
		if digits.is_empty():
			digits = ClueText.digits_from_string(str(data.get("solution", "")))
		if style == &"carved":
			return ClueText.fragment_pin_carved(digits, slot_count, seed_value, pin_noun)
		if style == &"riddle":
			return [ClueText.pin_riddle(digits, seed_value, pin_noun)]
		return ClueText.fragment_pin(digits, slot_count, seed_value, pin_noun)
	return ClueText.dice_hints(kind, facts, data.get("hints", []) as Array, seed_value)


## Clues of one puzzle are filled separately per text style, each style slotting independently.
func _fill_puzzle(group: Array[ClueBase], data: Dictionary) -> int:
	var by_style: Dictionary = {}
	for clue: ClueBase in group:
		var style: StringName = clue.get_text_style()
		if not by_style.has(style):
			by_style[style] = [] as Array[ClueBase]
		(by_style[style] as Array[ClueBase]).append(clue)
	var total: int = 0
	for style: StringName in by_style:
		total += _fill_style_group(by_style[style] as Array[ClueBase], data, style)
	return total


func _fill_style_group(group: Array[ClueBase], data: Dictionary, style: StringName) -> int:
	# Slots: explicit slot_index wins; the rest take the lowest free slot in tree order.
	var used: Dictionary = {}
	for clue: ClueBase in group:
		if clue.slot_index >= 0:
			used[clue.slot_index] = true
	var slots: Array[int] = []
	var next_free: int = 0
	var max_slot: int = 0
	for clue: ClueBase in group:
		var slot: int = clue.slot_index
		if slot < 0:
			while used.has(next_free):
				next_free += 1
			slot = next_free
			used[slot] = true
		slots.append(slot)
		max_slot = maxi(max_slot, slot)
	var texts: Array[String] = generate_slot_texts(data, max_slot + 1, style)
	if texts.is_empty():
		return 0
	var count: int = 0
	for i: int in group.size():
		group[i].set_clue_text(texts[slots[i] % texts.size()])
		count += 1
	return count


func _read_puzzles() -> Dictionary:
	var out: Dictionary = {}
	for node: Node in get_tree().get_nodes_in_group(&"door_lock_puzzles"):
		if not node.has_method(&"get_clue_data"):
			continue
		var data: Dictionary = node.call(&"get_clue_data") as Dictionary
		var pid: String = str(data.get("puzzle_id", ""))
		if not pid.is_empty():
			out[pid] = data
	return out


func _collect_clues(node: Node, out: Array[ClueBase]) -> void:
	if node is ClueBase:
		out.append(node as ClueBase)
	for child: Node in node.get_children():
		_collect_clues(child, out)
