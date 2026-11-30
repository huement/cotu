# res://puzzles/DoorLockPuzzle.gd
class_name DoorLockPuzzle
extends DungeonInteractable
## Base for every lock puzzle that opens something (a door, a gate, the Windmill...).
##
## Owns everything that is the same for all locks: id / title / hint, the `unlocks` target
## (anything with unlock()), XP, the GameState "puzzle_solved" flag, the solved popup,
## the &"door_lock_puzzles" group, `puzzle_solved` and the clue contract `get_clue_data()`.
##
## A subclass only provides:
##   - get_solution() -> String          the answer, as the clue system should print it
##   - _open_panel() -> Node             open its UI; the node must have `solved` + `closed` signals
##                                       (and optionally `failed`, emitted per wrong answer ->
##                                       apply_failure_penalty(), configured in "Failure Penalty")
##   - _clue_kind() -> StringName        &"pin" | &"petals_rose" | &"polar_bears" | &"opposite_sum"
##   - _clue_facts() -> Dictionary       kind-specific raw data for plaques / notes
##   - _default_clue_hints() -> Array[String]   vague -> explicit (used when clue_hints is empty)
##
## Two ways to use it:
##   * Standalone: place a scene from res://puzzles/scenes/ in a level. It joins the
##     "interactable"/"searchable" groups and the player interacts with it directly.
##   * Hosted: another interactable (e.g. Masoleum) adds one as a child with
##     `standalone = false` and forwards interact() to it. A hosted puzzle stays out of the
##     interactable groups and the grid (its host owns the cell), but keeps the same object_id
##     so the save flag lives on the host's GameState entry.

signal puzzle_solved(puzzle_id: String)

const GROUP: StringName = &"door_lock_puzzles"
## GameState object-state flag. Do not rename: existing saves (Masoleum) use this key.
const SOLVED_FLAG: String = "puzzle_solved"

## Id the clue system looks up (group &"door_lock_puzzles"). Empty = use object_id.
@export var puzzle_id: String = ""
@export var title: String = "ANCIENT LOCK"
## Shown in the lock panel under the title.
@export_multiline var hint: String = ""
## Node unlocked by the right answer (anything with an unlock() method, e.g. the Windmill).
## Relative to this node.
@export var unlocks: NodePath
## Shown when searching again after the puzzle is solved.
@export_multiline var solved_text: String = "The seal hangs open. Somewhere nearby, old gears groan as they turn."
## XP for solving the puzzle (GameState.add_xp, when GameState has it).
@export var xp_reward: int = 60
## Hints a plaque / note can show, ordered vague -> explicit. Empty = the puzzle's defaults.
@export var clue_hints: Array[String] = []
## Mask sound played when the lock panel opens ("none" = silent).
@export_enum("bad", "good", "none") var aura_type: String = "none"
## Camera shake on solve (0 = none).
@export var solve_camera_shake: float = 0.45
## False when another interactable hosts this puzzle and forwards interact() (see above).
@export var standalone: bool = true

@export_group("Failure Penalty")
## Wrong answers hurt the party (see apply_failure_penalty). Off = no consequence.
@export var penalty_enabled: bool = true
## RANDOM_MEMBERS: penalty_targets random living cats. ALL_MEMBERS: every living cat.
@export var penalty_target_mode: LockPenaltyMath.TargetMode = LockPenaltyMath.TargetMode.RANDOM_MEMBERS
@export_range(1, 6) var penalty_targets: int = 1
## Damage = max(1, round(current HP x percent / 100)) per target (then the cat's defence applies).
@export_range(1, 99) var penalty_percent: int = 10
## False: a wrong answer never knocks a cat out (always leaves at least 1 HP).
@export var penalty_can_knock_out: bool = false
## Toast shown with the damage (empty = default text).
@export var penalty_message: String = ""
@export var penalty_camera_shake: float = 0.3

## Emitted after a wrong-answer penalty was applied ({slot: damage}).
signal penalty_applied(puzzle_id: String, damage_by_slot: Dictionary)

var is_solved: bool = false
var _panel: Node = null
var _penalty_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	if puzzle_id.is_empty():
		puzzle_id = object_id
	_penalty_rng.randomize()
	add_to_group(GROUP)
	if standalone:
		add_to_group(&"interactable")
		add_to_group(&"searchable")
		super._ready()
	_load_saved_state()


# ------------------------------------------------------------------------------
# Subclass hooks
# ------------------------------------------------------------------------------
## The answer as text (what get_clue_data() reports as "solution").
func get_solution() -> String:
	return ""


## Opens the puzzle UI. Return a node with `solved` and `closed` signals (or null on failure).
func _open_panel() -> Node:
	push_error("DoorLockPuzzle '%s': _open_panel() not implemented (use a subclass)." % name)
	return null


func _clue_kind() -> StringName:
	return &""


func _clue_facts() -> Dictionary:
	return {}


func _default_clue_hints() -> Array[String]:
	return []


## Checks a typed answer. Subclasses may override for looser formats.
func check_answer(answer: String) -> bool:
	return answer.strip_edges() == get_solution()


# ------------------------------------------------------------------------------
# Clue contract
# ------------------------------------------------------------------------------
func get_clue_data() -> Dictionary:
	var hints: Array[String] = _default_clue_hints()
	if not clue_hints.is_empty():
		hints = clue_hints.duplicate()
	return {
		"puzzle_id": puzzle_id if not puzzle_id.is_empty() else object_id,
		"kind": _clue_kind(),
		"solution": get_solution(),
		"title": title,
		"hints": hints,
		"facts": _clue_facts(),
	}


# ------------------------------------------------------------------------------
# Interaction
# ------------------------------------------------------------------------------
func interact(_player: Node3D = null) -> void:
	if is_solved:
		_show_lore(title, solved_text)
		return
	if is_panel_open():
		return
	if aura_type != "none" and is_instance_valid(AudioManager) and AudioManager.has_method(&"play_mask_sound"):
		AudioManager.call(&"play_mask_sound", aura_type)
	_panel = _open_panel()
	if not is_instance_valid(_panel):
		return
	if _panel.has_signal(&"solved"):
		_panel.connect(&"solved", _on_panel_solved)
	if _panel.has_signal(&"closed"):
		_panel.connect(&"closed", _on_panel_closed)
	if _panel.has_signal(&"failed"):
		_panel.connect(&"failed", _on_panel_failed)


## Alias for interact to support search calls.
func inspect(player: Node = null) -> void:
	interact(player as Node3D)


func is_panel_open() -> bool:
	return is_instance_valid(_panel) and not _panel.is_queued_for_deletion()


func _on_panel_solved() -> void:
	solve()


func _on_panel_closed() -> void:
	_panel = null


func _on_panel_failed() -> void:
	apply_failure_penalty()


## Wrong-answer consequence. Runs immediately, while the lock panel still pauses the tree:
## HP changes + SignalBus emits are synchronous, so the party HUD updates at once; toast /
## slash / shake listeners that animate with pausable nodes play when the panel closes.
## Returns {slot_index: damage requested} (empty when disabled or nobody could be hurt).
func apply_failure_penalty() -> Dictionary:
	if not penalty_enabled or penalty_percent <= 0:
		return {}
	var gs: Node = _game_state()
	if not is_instance_valid(gs) or not ("current_party" in gs) or gs.get("current_party") == null:
		return {}
	var slots: Array = gs.get("current_party").get("slots") as Array
	var hps: Array[int] = []
	for entry: Variant in slots:
		var cat: CatCharacter = entry as CatCharacter
		hps.append(cat.current_hp if is_instance_valid(cat) else 0)
	var plan: Dictionary = LockPenaltyMath.plan(hps, penalty_target_mode, penalty_targets, penalty_percent, penalty_can_knock_out, _penalty_rng)
	if plan.is_empty():
		return plan
	var names: PackedStringArray = PackedStringArray()
	for slot: int in plan.keys():
		var cat: CatCharacter = slots[slot] as CatCharacter
		var before: int = cat.current_hp
		var damage: int = int(plan[slot])
		cat.take_damage(damage)
		if not penalty_can_knock_out and cat.current_hp <= 0:
			cat.current_hp = 1 # defence-min-1 rule in CatStats can't break the no-KO promise
		var dealt: int = before - cat.current_hp
		names.append("%s -%d" % [cat.name, dealt])
		if is_instance_valid(SignalBus):
			SignalBus.character_health_changed.emit(slot, cat.current_hp)
			if cat.current_hp <= 0:
				SignalBus.show_toast.emit("%s HAS FALLEN!" % cat.name.to_upper(), true)
	var text: String = penalty_message if not penalty_message.is_empty() else "The lock bites back!"
	var msg: String = "%s %s" % [text, ", ".join(names)]
	if is_instance_valid(GameLogger):
		GameLogger.combat(msg)
	if is_instance_valid(SignalBus):
		SignalBus.show_toast.emit(msg, true)
		SignalBus.hazard_slash_requested.emit()
		if penalty_camera_shake > 0.0:
			SignalBus.camera_shake_requested.emit(penalty_camera_shake)
	penalty_applied.emit(puzzle_id, plan)
	return plan


## Marks the puzzle solved: saves the flag, grants XP, unlocks the target, emits puzzle_solved.
## Safe to call more than once (only the first call does anything).
func solve() -> void:
	if is_solved:
		return
	is_solved = true
	var gs: Node = _game_state()
	if is_instance_valid(gs):
		if gs.has_method(&"set_object_state_flag"):
			gs.call(&"set_object_state_flag", _get_current_map_id(), object_id, SOLVED_FLAG, true)
		if xp_reward > 0 and gs.has_method(&"add_xp"):
			gs.call(&"add_xp", xp_reward)
	var target: Node = get_node_or_null(unlocks) if not unlocks.is_empty() else null
	if is_instance_valid(target) and target.has_method(&"unlock"):
		target.call(&"unlock")
	elif not unlocks.is_empty():
		push_warning("DoorLockPuzzle '%s': '%s' has no unlock() method (check the 'unlocks' path)." % [puzzle_id, unlocks])
	if solve_camera_shake > 0.0 and is_instance_valid(SignalBus):
		SignalBus.camera_shake_requested.emit(solve_camera_shake)
	puzzle_solved.emit(puzzle_id)


## Debug / demo helper: forgets the solve (and clears the saved flag).
func reset_puzzle() -> void:
	is_solved = false
	var gs: Node = _game_state()
	if is_instance_valid(gs) and gs.has_method(&"set_object_state_flag"):
		gs.call(&"set_object_state_flag", _get_current_map_id(), object_id, SOLVED_FLAG, false)


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------
func _load_saved_state() -> void:
	var gs: Node = _game_state()
	if not is_instance_valid(gs) or not gs.has_method(&"get_object_state"):
		return
	var map_id: String = _get_current_map_id()
	if map_id.is_empty():
		return
	var state: Dictionary = gs.call(&"get_object_state", map_id, object_id) as Dictionary
	if state.has(SOLVED_FLAG):
		is_solved = bool(state[SOLVED_FLAG])


func _game_state() -> Node:
	return get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null


func _show_lore(popup_title: String, body: String) -> void:
	if is_instance_valid(SignalBus) and SignalBus.has_signal(&"popup_requested"):
		SignalBus.popup_requested.emit(&"LORE_POPUP", {
			"title": popup_title,
			"body": body,
			"object_id": object_id,
			"aura_type": "none"
		})
