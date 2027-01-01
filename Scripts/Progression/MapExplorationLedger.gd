# res://Scripts/Progression/MapExplorationLedger.gd
class_name MapExplorationLedger
extends RefCounted
## Pure, save-backed exploration ledger for Fog-of-War visited tiles and discovered door markers.
## Stored under GameState.environment_states["__automap__"] so it persists automatically in SaveGame.

const ROOT_KEY: String = "__automap__"


static func _ensure_map_entry(state_root: Dictionary, map_id: String) -> Dictionary:
	if not state_root.has(ROOT_KEY) or not (state_root[ROOT_KEY] is Dictionary):
		state_root[ROOT_KEY] = {}
	var automap: Dictionary = state_root[ROOT_KEY] as Dictionary
	if not automap.has(map_id) or not (automap[map_id] is Dictionary):
		automap[map_id] = { "visited": {}, "doors": {} }
	var entry: Dictionary = automap[map_id] as Dictionary
	if not entry.has("visited") or not (entry["visited"] is Dictionary):
		entry["visited"] = {}
	if not entry.has("doors") or not (entry["doors"] is Dictionary):
		entry["doors"] = {}
	return entry


static func cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


## Marks all cells within Chebyshev distance `radius` (and rounded corners for radius >= 2) as visited.
## Returns the number of newly revealed cells.
static func reveal_around(state_root: Dictionary, map_id: String, center: Vector2i, radius: int = 2) -> int:
	if map_id.is_empty():
		return 0
	var entry: Dictionary = _ensure_map_entry(state_root, map_id)
	var visited: Dictionary = entry["visited"] as Dictionary
	var r: int = maxi(0, radius)
	var newly_revealed: int = 0
	for dx: int in range(-r, r + 1):
		for dz: int in range(-r, r + 1):
			if r >= 2 and absi(dx) == r and absi(dz) == r:
				continue # Slightly rounded sight cone
			var key: String = cell_key(Vector2i(center.x + dx, center.y + dz))
			if not visited.has(key):
				visited[key] = true
				newly_revealed += 1
	return newly_revealed


static func is_visited(state_root: Dictionary, map_id: String, cell: Vector2i) -> bool:
	if map_id.is_empty() or not state_root.has(ROOT_KEY):
		return false
	var automap: Dictionary = state_root[ROOT_KEY] as Dictionary
	if not automap.has(map_id):
		return false
	var entry: Dictionary = automap[map_id] as Dictionary
	var visited: Dictionary = entry.get("visited", {}) as Dictionary
	return visited.has(cell_key(cell))


static func get_visited_cells(state_root: Dictionary, map_id: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if map_id.is_empty() or not state_root.has(ROOT_KEY):
		return result
	var automap: Dictionary = state_root[ROOT_KEY] as Dictionary
	if not automap.has(map_id):
		return result
	var entry: Dictionary = automap[map_id] as Dictionary
	var visited: Dictionary = entry.get("visited", {}) as Dictionary
	for key_var: Variant in visited.keys():
		var parts: PackedStringArray = str(key_var).split(",")
		if parts.size() == 2:
			result.append(Vector2i(int(parts[0]), int(parts[1])))
	return result


## Locks a discovered door/entrance onto the map. Returns true if it was newly discovered.
static func record_door(state_root: Dictionary, map_id: String, cell: Vector2i, kind: String, label: String = "") -> bool:
	if map_id.is_empty():
		return false
	var entry: Dictionary = _ensure_map_entry(state_root, map_id)
	var doors: Dictionary = entry["doors"] as Dictionary
	var key: String = cell_key(cell)
	var is_new: bool = not doors.has(key)
	doors[key] = {
		"x": cell.x,
		"z": cell.y,
		"kind": kind.to_upper(),
		"label": label if not label.is_empty() else kind.capitalize(),
	}
	return is_new


static func get_doors(state_root: Dictionary, map_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if map_id.is_empty() or not state_root.has(ROOT_KEY):
		return result
	var automap: Dictionary = state_root[ROOT_KEY] as Dictionary
	if not automap.has(map_id):
		return result
	var entry: Dictionary = automap[map_id] as Dictionary
	var doors: Dictionary = entry.get("doors", {}) as Dictionary
	for val: Variant in doors.values():
		if val is Dictionary:
			result.append(val as Dictionary)
	return result


## A single destination per floor, saved alongside exploration. Empty means no pin.
static func waypoint(state: Dictionary, map_id: String) -> Dictionary:
	var maps: Dictionary = state.get(ROOT_KEY, {})
	var entry: Dictionary = maps.get(map_id, {})
	return entry.get("waypoint", {})


static func set_waypoint(state: Dictionary, map_id: String, cell: Vector2i) -> bool:
	if not is_visited(state, map_id, cell):
		return false
	_ensure_map_entry(state, map_id)["waypoint"] = {"x": cell.x, "z": cell.y}
	return true


static func clear_waypoint(state: Dictionary, map_id: String) -> void:
	if not map_id.is_empty():
		_ensure_map_entry(state, map_id).erase("waypoint")
