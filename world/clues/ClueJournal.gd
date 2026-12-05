# res://world/clues/ClueJournal.gd
class_name ClueJournal
extends RefCounted
## Plain data record of clues the party has discovered. Not an autoload. Clue nodes write to the
## per-session instance returned by ClueJournal.session(); a UI or save system can read / serialise it.

signal clue_recorded(clue_id: String)

static var _session: ClueJournal = null

var _entries: Dictionary = {}
var _order: Array[String] = []


## Shared per-session journal (created lazily; lives until the process ends or reset_session()).
static func session() -> ClueJournal:
	if _session == null:
		_session = ClueJournal.new()
	return _session


static func reset_session() -> void:
	_session = null


## Adds or updates an entry. Returns true when the clue was new.
func record(clue_id: String, puzzle_id: String, title: String, text: String) -> bool:
	if clue_id.is_empty():
		return false
	var is_new: bool = not _entries.has(clue_id)
	_entries[clue_id] = {"clue_id": clue_id, "puzzle_id": puzzle_id, "title": title, "text": text}
	if is_new:
		_order.append(clue_id)
		clue_recorded.emit(clue_id)
	return is_new


func has_clue(clue_id: String) -> bool:
	return _entries.has(clue_id)


func get_entry(clue_id: String) -> Dictionary:
	return (_entries.get(clue_id, {}) as Dictionary).duplicate()


## All entries in discovery order.
func get_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _order:
		out.append((_entries[id] as Dictionary).duplicate())
	return out


func get_entries_for_puzzle(puzzle_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in get_entries():
		if str(e.get("puzzle_id", "")) == puzzle_id:
			out.append(e)
	return out


func size() -> int:
	return _order.size()


func clear() -> void:
	_entries.clear()
	_order.clear()


## Save-friendly form: {"order": [ids], "entries": {id: entry}}.
func to_dict() -> Dictionary:
	return {"order": _order.duplicate(), "entries": _entries.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	clear()
	var entries: Dictionary = data.get("entries", {}) as Dictionary
	for id: Variant in data.get("order", []) as Array:
		var key: String = str(id)
		if entries.has(key):
			_order.append(key)
			_entries[key] = (entries[key] as Dictionary).duplicate()
