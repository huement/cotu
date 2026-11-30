# res://world/clues/RuinCountClue.gd
class_name RuinCountClue
extends Node
## "Count what remains in stone." Turns a PIN into numbers of RuinStones: digit i of the PIN is how many
## stones of kind_order[i] the level holds (digit 0 = none of that kind). Example: PIN 4271 with the default
## order (column, obelisk, cube, ring) means 4 columns, 2 obelisks, 7 cubes, 1 ring.
##
## - validate(): counts RuinStones under `search_root` and push_warnings on any mismatch.
## - spawn_missing(): optionally places the missing stones on Marker3D slots / grid cells.
## - Writes the inscription ("Count what remains in stone." + the order) into the plaque at `plaque`.
## Duck-typed against the puzzle contract (group "door_lock_puzzles", get_clue_data()).

signal validated(ok: bool, report: Dictionary)

@export var puzzle_id: String = ""
## Kind per digit position. Accepts column, obelisk, cube (alias block), ring.
@export var kind_order: PackedStringArray = PackedStringArray(["column", "obelisk", "cube", "ring"])
## ClueBase (usually a Plaque) that gets the inscription. Optional; set its skip_director = true.
@export var plaque: NodePath = NodePath()
## Node whose subtree is searched for RuinStones. Empty = this node's parent.
@export var search_root: NodePath = NodePath()
## Node whose Marker3D children are candidate spawn slots.
@export var slots_root: NodePath = NodePath()
## Extra spawn slots as grid cells (2 m cells, same convention as DungeonInteractable).
@export var grid_cells: Array[Vector2i] = []
@export var spawn_on_ready: bool = false
@export var validate_on_ready: bool = true
@export var seed_salt: String = ""


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var digits: Array = get_digits()
	apply_plaque()
	if spawn_on_ready and not digits.is_empty():
		spawn_missing()
	if validate_on_ready:
		validate()


## PIN digits from the puzzle (facts.digits, else solution string). Empty when the puzzle is missing.
func get_digits() -> Array:
	for node: Node in get_tree().get_nodes_in_group(&"door_lock_puzzles"):
		if not node.has_method(&"get_clue_data"):
			continue
		var data: Dictionary = node.call(&"get_clue_data") as Dictionary
		if str(data.get("puzzle_id", "")) != puzzle_id:
			continue
		var digits: Array = (data.get("facts", {}) as Dictionary).get("digits", []) as Array
		if digits.is_empty():
			digits = ClueText.digits_from_string(str(data.get("solution", "")))
		return digits
	push_warning("RuinCountClue: no puzzle with puzzle_id '%s' in group door_lock_puzzles." % puzzle_id)
	return []


func get_expected() -> Dictionary:
	return ClueText.ruin_counts(get_digits(), kind_order)


## Counts RuinStones per kind name under the search root.
func count_stones() -> Dictionary:
	var counts: Dictionary = {&"column": 0, &"obelisk": 0, &"cube": 0, &"ring": 0}
	var root: Node = _search_root()
	for node: Node in get_tree().get_nodes_in_group(&"ruin_stones"):
		if node is RuinStone and (root == null or root.is_ancestor_of(node)):
			var name_key: StringName = (node as RuinStone).get_kind_name()
			counts[name_key] = int(counts.get(name_key, 0)) + 1
	return counts


## Compares stones in the level to the PIN. Returns {"ok", "expected", "found", "mismatches"}.
func validate() -> Dictionary:
	var expected: Dictionary = get_expected()
	var found: Dictionary = count_stones()
	var mismatches: Array[String] = []
	for kind: StringName in expected:
		var want: int = int(expected[kind])
		var have: int = int(found.get(kind, 0))
		if want != have:
			mismatches.append("%s: expected %d, found %d" % [kind, want, have])
	var ok: bool = mismatches.is_empty() and not expected.is_empty()
	if not mismatches.is_empty():
		push_warning("RuinCountClue '%s': ruin counts do not match the PIN (%s)." % [puzzle_id, "; ".join(mismatches)])
	var report: Dictionary = {"ok": ok, "expected": expected, "found": found, "mismatches": mismatches}
	validated.emit(ok, report)
	return report


## Places the stones still missing (expected - found, per kind) on free slots. Deterministic per puzzle.
## Returns how many were spawned; warns when slots run out.
func spawn_missing() -> int:
	var expected: Dictionary = get_expected()
	var found: Dictionary = count_stones()
	var positions: Array[Vector3] = _free_slot_positions()
	var rng := RandomNumberGenerator.new()
	rng.seed = ClueText.seed_for(puzzle_id, seed_salt)
	for i: int in range(positions.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector3 = positions[i]
		positions[i] = positions[j]
		positions[j] = tmp
	var parent: Node = _slots_node() if _slots_node() != null else (_search_root() if _search_root() != null else get_parent())
	var spawned: int = 0
	for kind: StringName in expected:
		var missing: int = int(expected[kind]) - int(found.get(kind, 0))
		for n: int in maxi(missing, 0):
			if positions.is_empty():
				push_warning("RuinCountClue '%s': out of spawn slots; %d stone(s) could not be placed." % [puzzle_id, missing - n])
				return spawned
			var stone := RuinStone.new()
			stone.kind = RuinStone.kind_from_name(kind) as RuinStone.Kind
			parent.add_child(stone)
			stone.global_position = positions.pop_back() as Vector3
			spawned += 1
	return spawned


func apply_plaque() -> void:
	var target: ClueBase = get_node_or_null(plaque) as ClueBase if not plaque.is_empty() else null
	if target != null:
		target.set_clue_text(ClueText.ruin_inscription(kind_order))


func _search_root() -> Node:
	if not search_root.is_empty():
		return get_node_or_null(search_root)
	return get_parent()


func _slots_node() -> Node:
	return get_node_or_null(slots_root) if not slots_root.is_empty() else null


func _free_slot_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var occupied: Array[Vector3] = []
	for node: Node in get_tree().get_nodes_in_group(&"ruin_stones"):
		if node is Node3D:
			occupied.append((node as Node3D).global_position)
	var slots: Node = _slots_node()
	if slots != null:
		for child: Node in slots.get_children():
			if child is Marker3D:
				out.append((child as Marker3D).global_position)
	for cell: Vector2i in grid_cells:
		out.append(Vector3(cell.x * 2.0 + 1.0, 0.0, cell.y * 2.0 + 1.0))
	var free: Array[Vector3] = []
	for p: Vector3 in out:
		var taken: bool = false
		for o: Vector3 in occupied:
			if o.distance_to(p) < 0.5:
				taken = true
				break
		if not taken:
			free.append(p)
	return free
