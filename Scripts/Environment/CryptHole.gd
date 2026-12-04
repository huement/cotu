class_name CryptHole
extends DungeonInteractable

## File path filter for target map (.tscn files).
## Set the exact path in the Inspector (must start with res://)
@export_file("*.tscn") var target_dungeon_scene: String = ""

## Marker node in the target map where the party appears (faces the marker's -Z).
@export var arrival_point_name: String = "SpawnPoint"

## Custom prompt text for the confirmation window
@export_multiline var prompt_text: String = "You see a massive stone that appears to be movable. Move it and descend into the depths?"

@export_group("Puzzle Lock")
## When true, the crypt stays sealed until unlocked() is called or lock_puzzle_scene is solved.
@export var is_locked: bool = false
## Optional DoorLockPuzzle scene (e.g. res://puzzles/scenes/PetalsRosePuzzle.tscn) hosted directly on this crypt.
@export var lock_puzzle_scene: PackedScene = null
## Shown if is_locked is true and no lock_puzzle_scene is assigned.
@export_multiline var locked_message: String = "A heavy seal locks the crypt shut."
@export var locked_title: String = "Sealed Crypt"
## Optional overrides for the hosted lock_puzzle_scene (empty / negative = use puzzle scene defaults).
@export var puzzle_id: String = ""
@export var puzzle_title: String = ""
@export_multiline var puzzle_hint: String = ""
@export_multiline var puzzle_solved_toast: String = "The seal breaks — the crypt lies open."
@export var puzzle_xp_reward: int = -1
@export var puzzle_practice_rolls: int = -1

var _puzzle: DoorLockPuzzle = null


func _ready() -> void:
	super._ready()
	_load_saved_state()
	if is_locked and lock_puzzle_scene != null:
		_create_hosted_puzzle()


func _load_saved_state() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if not is_instance_valid(gs) or not gs.has_method(&"get_object_state"):
		return
	var map_id: String = _get_current_map_id()
	if map_id.is_empty():
		return
	var state: Dictionary = gs.call(&"get_object_state", map_id, object_id) as Dictionary
	if bool(state.get("unlocked", false)) or bool(state.get(DoorLockPuzzle.SOLVED_FLAG, false)):
		is_locked = false


func _create_hosted_puzzle() -> void:
	var instance: Node = lock_puzzle_scene.instantiate()
	var lock: DoorLockPuzzle = instance as DoorLockPuzzle
	if lock == null:
		push_warning("CryptHole '%s': lock_puzzle_scene is not a DoorLockPuzzle." % name)
		if is_instance_valid(instance):
			instance.queue_free()
		return
	# Hosted locks borrow this crypt's cell and visuals rather than spawning DoorLockPuzzle's slab.
	lock.standalone = false
	for child: Node in lock.get_children():
		lock.remove_child(child)
		child.queue_free()
	lock.object_id = object_id
	lock.puzzle_id = puzzle_id if not puzzle_id.is_empty() else object_id
	lock.unlocks = NodePath("..")
	if not puzzle_title.is_empty():
		lock.title = puzzle_title
	if not puzzle_hint.is_empty():
		lock.hint = puzzle_hint
	if puzzle_xp_reward >= 0:
		lock.xp_reward = puzzle_xp_reward
	if puzzle_practice_rolls >= 0 and "practice_rolls" in lock:
		lock.set("practice_rolls", puzzle_practice_rolls)
	_puzzle = lock
	add_child(lock)
	if lock.is_solved:
		is_locked = false


func get_puzzle() -> DoorLockPuzzle:
	return _puzzle


func interact(_player: Node3D) -> void:
	if is_locked:
		if is_instance_valid(_puzzle) and not _puzzle.is_solved:
			_puzzle.interact(_player)
			return
		_show_locked_message()
		return
	_open_confirmation_ui()


func unlock() -> void:
	if not is_locked:
		return
	is_locked = false
	var gs: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if is_instance_valid(gs) and gs.has_method(&"set_object_state_flag"):
		var map_id: String = _get_current_map_id()
		if not map_id.is_empty():
			gs.call(&"set_object_state_flag", map_id, object_id, "unlocked", true)
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"show_toast") and not puzzle_solved_toast.is_empty():
		SignalBus.show_toast.emit(puzzle_solved_toast, false)
	if is_instance_valid(_puzzle) and _puzzle.is_panel_open() and is_instance_valid(_puzzle._panel):
		_puzzle._panel.connect(&"closed", Callable(self, "_open_confirmation_ui"), CONNECT_ONE_SHOT)


func _show_locked_message() -> void:
	if is_instance_valid(SignalBus):
		SignalBus.popup_requested.emit(&"CONFIRMATION", {
			"title": locked_title,
			"message": locked_message,
			"confirm_text": "OK",
			"hide_cancel": true,
		})


func _open_confirmation_ui() -> void:
	if is_locked:
		return
	if is_instance_valid(SignalBus):
		SignalBus.popup_requested.emit(&"CONFIRMATION", {
			"message": prompt_text,
			"confirm_text": "Yes",
			"cancel_text": "No",
			"on_confirm": Callable(self, "_on_descend_confirmed")
		})


func _on_descend_confirmed() -> void:
	if is_locked:
		return
	# MapTransition swaps the sub-map through MapManager and places the party on
	# `arrival_point_name` in the new map (SpawnPoint by default).
	MapTransition.travel(get_tree(), target_dungeon_scene, arrival_point_name)
