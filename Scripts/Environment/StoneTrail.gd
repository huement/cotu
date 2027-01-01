# res://Scripts/Environment/StoneTrail.gd
class_name StoneTrailLevel
extends Node3D
## Root of the Stone Trail mountain level (built by Scripts/Utilities/GenerateStoneTrail.gd).
##  * Every cell beside the path that has no floor tile is rock or a drop, so it blocks steps.
##  * Owns the hidden shortcut: a passage from the plaza above the cave down to the old camp by the
##    start. Until unlock_shortcut() is called it is solid rock: RockSealed is shown, RockShortcut is
##    hidden, its cells are blocked and it is missing from the automap.
##
## For the puzzle that will open it (not built yet, goes on the "ShortcutPuzzleSpot" marker):
## call unlock_shortcut() on this node when it is solved. The result is saved.

signal shortcut_unlocked

const SAVE_MAP: String = "StoneTrail"
const SAVE_ID: String = "stone_trail_shortcut"

@export var map_type: String = "forest"
@export var bgm_track_name: String = ""
## Floor cells of the hidden passage (x, z).
@export var shortcut_cells: Array[Vector2i] = []


static func is_shortcut_saved_open() -> bool:
	return bool(GameState.get_object_state(SAVE_MAP, SAVE_ID).get("open", false))


func _ready() -> void:
	var manager: MapManager = get_parent() as MapManager
	if manager != null:
		var ground: GridMap = %FloorMap as GridMap
		for cell: Vector3i in ground.get_used_cells():
			for step: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
				if ground.get_cell_item(cell + step) == GridMap.INVALID_CELL_ITEM:
					manager.register_blocked_tile(cell + step)
	_apply_shortcut(is_shortcut_saved_open())
	_free_buried_party()


## A save made on the old version of this map can put the party inside the rock: start at the gate.
func _free_buried_party() -> void:
	for frame: int in 3:
		await get_tree().process_frame
	var player: DungeonPlayer = get_tree().get_first_node_in_group(&"player") as DungeonPlayer
	if player == null or not get_parent() is MapManager:
		return
	var cell: Vector2i = player.current_grid_pos
	if (%FloorMap as GridMap).get_cell_item(Vector3i(cell.x, 0, cell.y)) == GridMap.INVALID_CELL_ITEM:
		player.move_to_marker(%SpawnPoint as Marker3D)


## Opens the rock at both ends of the passage for good.
func unlock_shortcut() -> void:
	if is_shortcut_saved_open():
		return
	GameState.set_object_state_flag(SAVE_MAP, SAVE_ID, "open", true)
	_apply_shortcut(true)
	shortcut_unlocked.emit()


func _apply_shortcut(is_open: bool) -> void:
	var manager: MapManager = get_parent() as MapManager
	if manager != null:
		for cell: Vector2i in shortcut_cells:
			if is_open:
				manager.unregister_blocked_tile(Vector3i(cell.x, 0, cell.y))
			else:
				manager.register_blocked_tile(Vector3i(cell.x, 0, cell.y))
	_show_rock($RockSealed as Node3D, not is_open)
	_show_rock($RockShortcut as Node3D, is_open)


func _show_rock(rock: Node3D, shown: bool) -> void:
	rock.visible = shown
	for shape: Node in rock.find_children("*", "CollisionShape3D", true, false):
		(shape as CollisionShape3D).set_deferred("disabled", not shown)
