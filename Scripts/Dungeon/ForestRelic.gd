extends DungeonInteractable

signal inspected(player: Node3D)

func interact(player: Node3D) -> void:
	inspected.emit(player)
