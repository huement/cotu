extends Node3D
## The dice lock owns the save flag. Its physical slab and grid block open together.
@onready var gate: DoorLockPuzzle = $MarketGate as DoorLockPuzzle

func _ready() -> void:
	gate.puzzle_solved.connect(_open_market)
	if gate.is_solved:
		_open_market(gate.puzzle_id)

func _open_market(_id: String) -> void:
	gate.is_blocking = false
	gate.hide()
	gate.get_node("StaticBody3D/CollisionShape3D").set_deferred("disabled", true)
	for group: StringName in [&"dungeon_interactables", &"interactable", &"searchable"]:
		if gate.is_in_group(group):
			gate.remove_from_group(group)
