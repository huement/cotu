# res://Scripts/Environment/SecretWall.gd
class_name SecretWall
extends DungeonInteractable
## Hidden wall that blocks movement until revealed by SEARCH (or Silent Scan).
## - DUNGEON_GATE: solid dungeon wall that turns into an open dungeon gate archway.
## - CAVE_OPENING: solid cave wall that opens into a clear cave passage.

const MapExplorationLedgerScript := preload("res://Scripts/Progression/MapExplorationLedger.gd")
const DUNGEON_WALL_SCENE: String = "res://resources/tile_sets/dungeon/template-wall.glb"
const DUNGEON_GATE_SCENE: String = "res://resources/tile_sets/dungeon/gate.glb"
const CAVE_WALL_SCENE: String = "res://resources/tile_sets/cave/cave-wall.glb"

@export_enum("DUNGEON_GATE", "CAVE_OPENING", "TREE_WALL") var wall_style: String = "DUNGEON_GATE"
## Optional authored facade to match the adjoining walls.
@export var facade: Node3D
@export var is_revealed: bool = false
@export var reveal_message: String = "You discovered a hidden passage!"

var _closed_visual: Node3D = null
var _open_visual: Node3D = null


func _ready() -> void:
	is_blocking = not is_revealed
	super._ready()
	add_to_group(&"secret_walls")
	_build_visuals()
	_load_saved_state()
	# Record restored passages only after the deferred grid alignment.
	call_deferred("_apply_visual_state")


func _build_visuals() -> void:
	var closed_path: String = CAVE_WALL_SCENE if wall_style == "CAVE_OPENING" else DUNGEON_WALL_SCENE
	if wall_style == "TREE_WALL":
		closed_path = "res://Scenes/Environment/forest_wall_chunk.tscn"
	if is_instance_valid(facade):
		_closed_visual = facade
	elif ResourceLoader.exists(closed_path):
		var closed_scene: PackedScene = load(closed_path) as PackedScene
		if closed_scene != null:
			_closed_visual = closed_scene.instantiate() as Node3D
			_closed_visual.name = "ClosedWallVisual"
			add_child(_closed_visual)

	if wall_style == "DUNGEON_GATE" and ResourceLoader.exists(DUNGEON_GATE_SCENE):
		var gate_scene: PackedScene = load(DUNGEON_GATE_SCENE) as PackedScene
		if gate_scene != null:
			_open_visual = gate_scene.instantiate() as Node3D
			_open_visual.name = "OpenGateVisual"
			add_child(_open_visual)
			# Gate archway is passable once revealed — disable any imported solid colliders
			_set_colliders_enabled(_open_visual, false)


func _load_saved_state() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if not is_instance_valid(gs) or not gs.has_method("get_object_state"):
		return
	var map_id: String = _get_current_map_id()
	var state: Dictionary = gs.get_object_state(map_id, object_id) as Dictionary
	if state.has("is_revealed"):
		is_revealed = bool(state["is_revealed"])


## Reveals the secret wall, turning it into a passable gate or cave opening.
func reveal() -> bool:
	if is_revealed:
		return false
	is_revealed = true
	var map_id: String = _get_current_map_id()
	if is_inside_tree():
		var gs: Node = get_tree().root.get_node_or_null("GameState")
		if is_instance_valid(gs) and gs.has_method("set_object_state_flag"):
			gs.set_object_state_flag(map_id, object_id, "is_revealed", true)
	_apply_visual_state()
	if is_instance_valid(SignalBus):
		SignalBus.map_landmark_revealed.emit()
		SignalBus.edge_flash_requested.emit(Color(0.75, 0.45, 1.0, 0.85), 0.55)
		SignalBus.show_toast.emit(reveal_message, false)
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_sound("button-confirm")
	return true


func interact(_player: Node3D) -> void:
	if not is_revealed:
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("This wall looks slightly out of place... try using SEARCH.", false)
	else:
		if is_instance_valid(SignalBus):
			SignalBus.show_toast.emit("The secret passage is open.", false)


func _apply_visual_state() -> void:
	is_blocking = not is_revealed
	if is_instance_valid(_closed_visual):
		_closed_visual.visible = not is_revealed
		_set_colliders_enabled(_closed_visual, not is_revealed)
	if is_instance_valid(_open_visual):
		_open_visual.visible = is_revealed
		_set_colliders_enabled(_open_visual, false)

	if is_revealed:
		if wall_style != "TREE_WALL":
			_clear_wall_map_cell()
		if is_inside_tree() and is_instance_valid(GameState):
			var map_id: String = _get_current_map_id()
			MapExplorationLedgerScript.record_door(GameState.environment_states, map_id, get_grid_pos(), "SECRET", "Secret Passage")


func _clear_wall_map_cell() -> void:
	if not is_inside_tree():
		return
	var map_mgr: Node = get_tree().root.find_child("MapManager", true, false)
	if not is_instance_valid(map_mgr):
		return
	var wall_grid: GridMap = map_mgr.get("dungeon_grid") as GridMap
	if not is_instance_valid(wall_grid):
		return
	var nav_cell := Vector3i(get_grid_pos().x, 0, get_grid_pos().y)
	if map_mgr.has_method("nav_cell_to_grid_cell"):
		var w_cell: Vector3i = map_mgr.call("nav_cell_to_grid_cell", wall_grid, nav_cell) as Vector3i
		if wall_grid.get_cell_item(w_cell) != GridMap.INVALID_CELL_ITEM:
			wall_grid.set_cell_item(w_cell, GridMap.INVALID_CELL_ITEM)


func _set_colliders_enabled(root: Node, enabled: bool) -> void:
	if not is_instance_valid(root):
		return
	for child: Node in root.find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).disabled = not enabled


func _get_current_map_id() -> String:
	if not is_inside_tree():
		return ""
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if is_instance_valid(gs) and gs.has_method("get_current_map_id"):
		return str(gs.call("get_current_map_id"))
	return "default_map"
