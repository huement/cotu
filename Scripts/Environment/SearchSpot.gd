extends Marker3D

@export var map_id: String = "GreenGrove"

@export var item: ItemData
@export var radius: float = 2.0
@export var cave: CryptHole
@export var rubble: Node3D

func _ready() -> void:
	if _found():
		_reveal()
		return
	add_to_group(&"search_spots")
	if cave != null:
		cave.hide()
		cave.process_mode = PROCESS_MODE_DISABLED
		cave.remove_from_group(&"dungeon_interactables")
	SignalBus.party_moved.connect(_nearby)

func _found() -> bool:
	return GameState.get_object_state(map_id, name).get("found", false)

func _reveal() -> void:
	remove_from_group(&"search_spots")
	if cave != null:
		rubble.queue_free()
		cave.show()
		cave.process_mode = PROCESS_MODE_INHERIT
		cave.add_to_group(&"dungeon_interactables")
		SignalBus.map_landmark_revealed.emit()

func _distance(cell: Vector2i) -> float:
	var centre: Vector2i = Vector2i(floori(global_position.x / 2.0), floori(global_position.z / 2.0))
	return centre.distance_to(cell)

func _nearby(cell: Vector3i, _facing: Variant) -> void:
	if _found() or _distance(Vector2i(cell.x, cell.z)) > radius:
		return
	if item != null and not GameState.get_object_state(map_id, "field_training").get("grove-search", false):
		GameState.set_object_state_flag(map_id, "field_training", "grove-search", true)
		SignalBus.nine_speak_requested.emit("grove-search")

func search(cell: Vector2i) -> bool:
	if _found() or _distance(cell) > radius:
		return false
	AudioManager.play_search_sound()
	if cave != null:
		SignalBus.nine_speak_requested.emit("grove-cave")
	elif GameState.inventory.add_item(item):
		SignalBus.show_toast.emit("Found " + item.item_name + "!", false)
	else:
		SignalBus.show_toast.emit("Inventory full. Make room and search again.", true)
		return true
	GameState.set_object_state_flag(map_id, name, "found", true)
	_reveal()
	return true
