# res://Scripts/Environment/Masoleum.gd
class_name Masoleum
extends DungeonInteractable
## Crypt / tomb. Searching it shows a lore popup (XP on first inspection) - or, when
## `puzzle_code` is set, opens a combination lock.
##
## The lock is composed, not inherited: the Masoleum builds a hosted PinLockPuzzle child
## (res://puzzles/PinLockPuzzle.gd, a DoorLockPuzzle) from its Puzzle exports and forwards
## interact() to it. The puzzle shares this object_id, so the GameState "puzzle_solved" flag
## stays exactly where older saves expect it.

## Display header for the lore popup modal
@export var lore_title: String = "CRYPT INSCRIPTION"

## Multiline narrative log or terminal archive text
@export_multiline var lore_text: String = "The stone is cold and damp. An inscription reads: 'Here lies the fallen, their spirits bound to the stone.'"

## Exploration XP awarded upon first inspection
@export var xp_reward: int = 35

@export_enum("bad", "good", "none") var aura_type: String = "bad"

@export_group("Puzzle")
## When set, searching opens a combination lock (CodeLockPanel) instead of the lore popup.
## Its length is the number of dials. Empty = plain lore object (old behaviour).
@export var puzzle_code: String = ""
@export var puzzle_title: String = "ANCIENT LOCK"
@export_multiline var puzzle_hint: String = ""
## Node unlocked by the right code (anything with an unlock() method, e.g. the Windmill).
## Relative to this Masoleum.
@export var unlocks: NodePath
## Shown when searching again after the puzzle is solved.
@export_multiline var solved_text: String = "The stone seal hangs open. Somewhere nearby, old gears groan as they turn."
## XP for solving the puzzle.
@export var puzzle_xp_reward: int = 60
## Id clue plaques / notes use to find this lock (group &"door_lock_puzzles"). Empty = object_id.
@export var puzzle_id: String = ""
## Optional clue hints (vague -> explicit). Empty = PinLockPuzzle defaults.
@export var puzzle_clue_hints: Array[String] = []

@export_group("Puzzle Failure Penalty")
## Passed to the hosted lock (see DoorLockPuzzle "Failure Penalty").
@export var penalty_enabled: bool = true
@export var penalty_target_mode: LockPenaltyMath.TargetMode = LockPenaltyMath.TargetMode.RANDOM_MEMBERS
@export_range(1, 6) var penalty_targets: int = 1
@export_range(1, 99) var penalty_percent: int = 10
@export var penalty_can_knock_out: bool = false

var is_inspected: bool = false
var is_solved: bool = false
## The hosted lock (null for lore-only Masoleums).
var puzzle: PinLockPuzzle = null


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"searchable")
	snap_to_floor_center = false # Preserves wall height & transform offset from 3D Editor
	is_blocking = true          # Masoleum blocks movement.
	super._ready()
	_load_saved_state()
	if not puzzle_code.is_empty():
		_create_puzzle()


func _load_saved_state() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not gs.has_method("get_object_state"):
		return

	var map_id: String = _get_map_id()
	if map_id.is_empty():
		return

	var state: Dictionary = gs.get_object_state(map_id, object_id) as Dictionary
	if state.has("is_inspected"):
		is_inspected = bool(state["is_inspected"])
	if state.has(DoorLockPuzzle.SOLVED_FLAG):
		is_solved = bool(state[DoorLockPuzzle.SOLVED_FLAG])


## Builds the hosted lock from this Masoleum's exports.
func _create_puzzle() -> void:
	puzzle = PinLockPuzzle.new()
	puzzle.name = "PinLockPuzzle"
	puzzle.standalone = false
	puzzle.object_id = object_id
	puzzle.puzzle_id = puzzle_id if not puzzle_id.is_empty() else object_id
	puzzle.code = puzzle_code
	puzzle.title = puzzle_title
	puzzle.hint = puzzle_hint if not puzzle_hint.is_empty() else lore_text
	puzzle.solved_text = solved_text
	puzzle.xp_reward = puzzle_xp_reward
	puzzle.aura_type = aura_type
	puzzle.clue_hints = puzzle_clue_hints.duplicate()
	puzzle.penalty_enabled = penalty_enabled
	puzzle.penalty_target_mode = penalty_target_mode
	puzzle.penalty_targets = penalty_targets
	puzzle.penalty_percent = penalty_percent
	puzzle.penalty_can_knock_out = penalty_can_knock_out
	# `unlocks` is relative to the Masoleum; the puzzle sits one level deeper.
	if not unlocks.is_empty():
		puzzle.unlocks = unlocks if unlocks.is_absolute() else NodePath("../" + str(unlocks))
	add_child(puzzle)
	puzzle.is_solved = puzzle.is_solved or is_solved
	puzzle.puzzle_solved.connect(_on_puzzle_solved)


func interact(_player: Node3D = null) -> void:
	if is_instance_valid(puzzle):
		puzzle.interact(_player)
		return
	# 1. Safely play audio only if the method exists
	if is_instance_valid(AudioManager) and AudioManager.has_method(&"play_mask_sound"):
		AudioManager.call(&"play_mask_sound", aura_type)

	# 2. Award XP and save state on first inspection
	if not is_inspected:
		is_inspected = true
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs):
			var map_id: String = _get_map_id()
			if not map_id.is_empty() and gs.has_method("set_object_state_flag"):
				gs.set_object_state_flag(map_id, object_id, "is_inspected", true)
			if xp_reward > 0 and gs.has_method("add_xp"):
				gs.add_xp(xp_reward)

	# 3. Emit popup request for UI modal
	var sb: Node = SignalBus if is_instance_valid(SignalBus) else get_tree().root.get_node_or_null("SignalBus")
	if is_instance_valid(sb) and sb.has_signal(&"popup_requested"):
		sb.popup_requested.emit(&"LORE_POPUP", {
			"title": lore_title,
			"body": lore_text,
			"object_id": object_id,
			"aura_type": aura_type
		})


func _on_puzzle_solved(_puzzle_id: String) -> void:
	is_solved = true


## Hosted lock as a DoorLockPuzzle (null when lore-only).
func get_puzzle() -> DoorLockPuzzle:
	return puzzle


## Alias for interact to support search calls
func inspect(player: Node = null) -> void:
	interact(player as Node3D)


## Helper to resolve map ID safely across base class variations
func _get_map_id() -> String:
	if has_method(&"_get_current_map_id"):
		return call(&"_get_current_map_id") as String
	return GameState.get_current_map_id()
